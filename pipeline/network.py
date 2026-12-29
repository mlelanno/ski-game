"""Pistes et remontées : nettoyage, fusion par nom, orientation, pylônes."""
from __future__ import annotations

import math
import re
import unicodedata
from typing import Any, Iterable

import numpy as np
from scipy.ndimage import gaussian_filter1d
from shapely.geometry import LineString, MultiLineString, Polygon
from shapely.ops import linemerge

from .config import Station, sample

DIFFICULTY = {"novice": "verte", "easy": "bleue", "intermediate": "rouge", "advanced": "noire",
              "expert": "noire", "extreme": "noire", "freeride": "itineraire"}
# Conventions nord-américaine et japonaise : seulement trois niveaux + experts.
DIFFICULTY_NA = {**DIFFICULTY, "easy": "verte", "intermediate": "bleue"}
HALF_WIDTH = {"verte": 15.0, "bleue": 16.0, "rouge": 17.0, "noire": 15.0, "itineraire": 13.0, "liaison": 6.0}
OPEN = {"operating", None}

# type OpenSkiMap -> (famille du jeu, portée max m, hauteur pylône m, garde au sol m, vitesse m/s)
LIFT = {
    "chair_lift": ("telesiege", 130, 10, 4.5, 6.0),
    "gondola": ("telecabine", 230, 14, 6.0, 8.0),
    "mixed_lift": ("telecabine", 200, 13, 5.5, 7.0),
    "cable_car": ("telepherique", 2500, 26, 9.0, 12.0),
    "funicular": ("funiculaire", 1e9, 0, 0, 12.0),
    "railway": ("funiculaire", 1e9, 0, 0, 12.0),
    "platter": ("teleski", 90, 7, 3.2, 4.0),
    "t-bar": ("teleski", 90, 7, 3.2, 4.0),
    "j-bar": ("teleski", 90, 7, 3.2, 4.0),
    "drag_lift": ("teleski", 90, 7, 3.2, 4.0),
    "rope_tow": ("tapis", 1e9, 0, 0, 2.5),
    "magic_carpet": ("tapis", 1e9, 0, 0, 2.5),
}


def is_latin(text: str) -> bool:
    return all("LATIN" in unicodedata.name(c, "") for c in text if c.isalpha())


def split_names(raw: str | None) -> list[str]:
    """« せんの木コース, Sennoki » -> ['Sennoki'] ; « A, B » -> ['A', 'B'] (tronc commun)."""
    if not raw:
        return []
    parts = [p.strip(" \"'") for p in re.split(r"[,;/]", raw) if p.strip()]
    latin = [p for p in parts if is_latin(p)]
    clean = [re.sub(r"\s*\((piste|pista|run)[^)]*\)", "", p, flags=re.I) for p in latin]
    seen: dict[str, None] = {}
    for p in clean:
        if len(p) > 1 and not p.lower().startswith("skitour"):
            seen.setdefault(p[0].upper() + p[1:])
    return list(seen)


def to_line(st: Station, coords: Iterable) -> LineString | None:
    pts = [st.to_xz(c[0], c[1]) for c in coords]
    pts = [p for p in pts if st.inside(*p, margin=30)]
    if len(pts) < 2:
        return None
    line = LineString(pts)
    return line if line.length > 15 else None


def densify(line: LineString, step: float) -> np.ndarray:
    n = max(2, int(math.ceil(line.length / step)) + 1)
    return np.array([line.interpolate(d).coords[0] for d in np.linspace(0, line.length, n)])


def orient_down(st: Station, height: np.ndarray, line: LineString) -> LineString:
    a, b = line.coords[0], line.coords[-1]
    ha, hb = sample(height, st, [a[0], b[0]], [a[1], b[1]])
    return line if ha >= hb else LineString(list(line.coords)[::-1])


def stats(st: Station, height: np.ndarray, line: LineString) -> dict[str, float]:
    """Longueur 3D, dénivelé et pente max (moyennée sur 50 m) sur le relief réel."""
    p = densify(line, 10.0)
    h = gaussian_filter1d(sample(height, st, p[:, 0], p[:, 1]), 1.0)
    d = np.hypot(*np.diff(p, axis=0).T)
    dh = np.diff(h)
    k = min(5, len(dh))
    run = np.convolve(d, np.ones(k), "valid")
    drop = np.convolve(-dh, np.ones(k), "valid")
    return {"length_m": round(float(np.hypot(d, dh).sum())), "vertical_m": round(float(h.max() - h.min())),
            "max_slope_pct": round(float((drop / np.maximum(run, 1)).max() * 100))}


def _difficulty(props: dict[str, Any]) -> str:
    if "downhill" not in props["uses"] and "connection" in props["uses"]:
        return "liaison"
    if props.get("grooming") == "backcountry":
        return "itineraire"
    table = DIFFICULTY if props.get("difficultyConvention") == "europe" else DIFFICULTY_NA
    return table.get(props.get("difficulty"), "bleue")


def build_runs(st: Station, feats: list[dict], height: np.ndarray) -> tuple[list[dict], list[Polygon]]:
    """Renvoie les pistes (lignes orientées vers le bas) et les surfaces damées."""
    groups: dict[tuple[str, str], list[LineString]] = {}
    unnamed: list[tuple[str, LineString]] = []
    areas: list[Polygon] = []
    for f in feats:
        p = f["properties"]
        if p.get("status") not in OPEN or not {"downhill", "connection", "snow_park"} & set(p["uses"]):
            continue
        g = f["geometry"]
        if g["type"] == "Polygon":
            pts = [st.to_xz(c[0], c[1]) for c in g["coordinates"][0]]
            poly = Polygon(pts).buffer(0)
            if not poly.is_empty and _difficulty(p) != "itineraire":
                areas.append(poly)
            continue
        if g["type"] != "LineString":
            continue
        line = to_line(st, g["coordinates"])
        if line is None:
            continue
        diff, names = _difficulty(p), split_names(p.get("name"))
        if not names or diff == "liaison":
            unnamed.append((diff, line))
        for n in names if diff != "liaison" else []:
            groups.setdefault((n, diff), []).append(line)

    # Un même nom avec plusieurs couleurs : on garde la couleur la plus longue.
    by_name: dict[str, list[tuple[str, LineString]]] = {}
    for (name, diff), lines in groups.items():
        by_name.setdefault(name, []).extend((diff, l) for l in lines)

    runs: list[dict] = []
    for name, parts in by_name.items():
        merged = linemerge([l for _, l in parts]) if len(parts) > 1 else parts[0][1]
        lines = list(merged.geoms) if isinstance(merged, MultiLineString) else [merged]
        # Homonymes éloignés = pistes différentes.
        clusters: list[list[LineString]] = []
        for l in sorted(lines, key=lambda x: -x.length):
            home = next((c for c in clusters if any(l.distance(o) < 150 for o in c)), None)
            (home.append(l) if home is not None else clusters.append([l]))
        for lines in clusters:
            weight: dict[str, float] = {}
            for diff, l in parts:
                if any(l.distance(o) < 1 for o in lines):
                    weight[diff] = weight.get(diff, 0) + l.length
            diff = max(weight, key=weight.get)
            lines = [orient_down(st, height, l) for l in lines]
            main = lines[0]
            s = stats(st, height, main)
            tracked = s["length_m"] >= 150 and s["vertical_m"] >= 12
            runs.append({"name": name, "difficulty": diff, "main": main, "lines": lines, "tracked": tracked, **s})
    for diff, l in unnamed:
        l = orient_down(st, height, l)
        runs.append({"name": "", "difficulty": diff, "main": l, "lines": [l], "tracked": False, **stats(st, height, l)})
    runs.sort(key=lambda r: (not r["tracked"], r["name"], -r["length_m"]))
    return runs, areas


def supports(dist: np.ndarray, ground: np.ndarray, max_span: float, tower: float, clear: float) -> list[tuple[float, float]]:
    """Pylônes d'un câble : (distance, hauteur du câble). Découpe récursive des portées."""
    end = 4.5 if tower < 20 else 7.0
    fixed = [(0, ground[0] + end), (len(dist) - 1, ground[-1] + end)]

    def cut(a: tuple[int, float], b: tuple[int, float], depth: int) -> list[tuple[int, float]]:
        i, j = a[0], b[0]
        span = dist[j] - dist[i]
        if depth > 9 or j - i < 6 or span < 30:
            return []
        t = (dist[i:j + 1] - dist[i]) / span
        cable = a[1] + (b[1] - a[1]) * t - sag(span) * 4 * t * (1 - t)
        margin = cable - ground[i:j + 1]
        inner = slice(2, -2)
        worst = int(np.argmin(margin[inner])) + 2
        # Garde au sol réduite près des gares.
        need = clear if min(dist[i + worst], dist[-1] - dist[i + worst]) > 40 else 2.0
        if margin[worst] >= need and span <= max_span:
            return []
        if margin[worst] < need:
            k = i + min(max(worst, 3), j - i - 3)
        else:  # portée trop longue : point haut dans le tiers central
            lo, hi = i + (j - i) // 3, i + 2 * (j - i) // 3 + 1
            k = lo + int(np.argmax(margin[lo - i:hi - i] * -1)) if max_span > 300 else (i + j) // 2
        mid = (k, ground[k] + tower)
        return cut(a, mid, depth + 1) + [mid] + cut(mid, b, depth + 1)

    pts = [fixed[0]] + cut(fixed[0], fixed[1], 0) + [fixed[1]]
    return [(float(dist[k]), float(h)) for k, h in pts]


def sag(span: float) -> float:
    return min(span * 0.018, 28.0)


def build_lifts(st: Station, feats: list[dict], real: np.ndarray, game: np.ndarray) -> list[dict]:
    """`real` sert aux statistiques, `game` (relief exagéré) au calcul des pylônes."""
    lifts = []
    for f in feats:
        p = f["properties"]
        if p.get("status") not in OPEN or p["liftType"] not in LIFT or f["geometry"]["type"] != "LineString":
            continue
        line = to_line(st, f["geometry"]["coordinates"])
        if line is None or line.length < 40:
            continue
        kind, span, tower, clear, speed = LIFT[p["liftType"]]
        line = LineString(list(orient_down(st, real, line).coords)[::-1])  # bas -> haut
        pts = densify(line, 6.0)
        ground = sample(game, st, pts[:, 0], pts[:, 1])
        h = sample(real, st, pts[:, 0], pts[:, 1])
        dist = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(pts, axis=0).T))])
        if tower:
            sup = supports(dist, ground, span, tower, clear)
        else:
            sup = [(float(d), float(g) + 0.3) for d, g in zip(dist[::2], ground[::2])]
        out = []
        for d, y in sup:
            q = line.interpolate(d)
            out.append([round(q.x, 1), round(y, 2), round(q.y, 1)])
        names = split_names(p.get("name"))
        lifts.append({"name": names[0] if names else "", "kind": kind, "speed": speed, "points": out, "line": line,
                      "length_m": round(line.length), "vertical_m": round(float(h[-1] - h[0])),
                      "bottom_m": round(float(h[0])), "top_m": round(float(h[-1])), "seats": p.get("occupancy") or 0})
    # Doublons OSM (deux câbles parallèles du même appareil)
    unique: list[dict] = []
    for l in sorted(lifts, key=lambda x: -x["length_m"]):
        twin = any(u["name"] == l["name"] and l["name"] and u["kind"] == l["kind"]
                   and u["line"].hausdorff_distance(l["line"]) < 40 for u in unique)
        if not twin:
            unique.append(l)
    return unique
