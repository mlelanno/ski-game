"""Pistes et remontées d'OpenStreetMap : lecture des balises, regroupement par nom, pylônes réels."""
from __future__ import annotations

import math
import re
import unicodedata
from collections import defaultdict

import numpy as np
from scipy.ndimage import gaussian_filter1d
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import linemerge, unary_union
from shapely.strtree import STRtree

from .config import Station, sample
from .water import frame, number, polygons

# Couleur des panneaux selon le pays : la balise OSM donne un niveau, pas une couleur.
_ALPS = {"novice": "verte", "easy": "bleue", "intermediate": "rouge", "advanced": "noire", "expert": "noire", "extreme": "noire"}
COLORS = {
    "europe": _ALPS,
    "europe_sans_verte": {**_ALPS, "novice": "bleue"},
    "amerique": {**_ALPS, "easy": "verte", "intermediate": "bleue"},
    "japon": {**_ALPS, "easy": "verte"},
}
# Demi-largeur (m) quand OSM ne donne ni surface ni largeur : estimation, signalée dans les données.
HALF_WIDTH = {"verte": 15.0, "bleue": 16.0, "rouge": 17.0, "noire": 15.0, "itineraire": 13.0, "liaison": 6.0}
ROAD_WIDTH = 8.0  # piste tracée sur une route ou un chemin : estimation aussi
ROADS = ("track", "service", "unclassified", "residential", "tertiary", "secondary", "road")
# Hors service ou pas encore construit : balise OSM, ou mention écrite dans le nom.
GONE = ("disused", "abandoned", "razed", "removed", "demolished", "dismantled", "proposed", "planned", "construction")
GONE_NAME = re.compile(r"stillgelegt|disused|abandoned|razed|désaffect|démont|dismess|dezafectat|廃止", re.I)
TRACKED_LENGTH, TRACKED_VERTICAL = 150, 12

# type OSM -> (famille du jeu, portée max m, hauteur pylône m, garde au sol m, vitesse m/s par défaut)
LIFT = {
    "chair_lift": ("telesiege", 130, 10, 4.5, 6.0),
    "gondola": ("telecabine", 230, 14, 6.0, 8.0),
    "mixed_lift": ("telecabine", 200, 13, 5.5, 7.0),
    "cable_car": ("telepherique", 2500, 26, 9.0, 12.0),
    "funicular": ("funiculaire", 1e9, 0, 0, 12.0),
    "railway": ("funiculaire", 1e9, 0, 0, 8.0),
    "platter": ("teleski", 90, 7, 3.2, 4.0),
    "t-bar": ("teleski", 90, 7, 3.2, 4.0),
    "j-bar": ("teleski", 90, 7, 3.2, 4.0),
    "drag_lift": ("teleski", 90, 7, 3.2, 4.0),
    "rope_tow": ("tapis", 1e9, 0, 0, 2.5),
    "magic_carpet": ("tapis", 1e9, 0, 0, 2.5),
}


# --- lecture des balises -----------------------------------------------------

def is_latin(text: str) -> bool:
    return all("LATIN" in unicodedata.name(c, "") for c in text if c.isalpha())


def clean_name(raw: str | None) -> str:
    """Nom affichable : première partie en lettres latines, sans précision « (piste …) »."""
    for part in re.split(r"[;/]", raw or ""):
        part = re.sub(r"\s*\((piste|pista|run)[^)]*\)", "", part.strip(" \"'"), flags=re.I)
        if len(part) > 1 and any(c.isalpha() for c in part) and is_latin(part):
            return part[0].upper() + part[1:]
    return ""


def tidy_ref(raw: str | None) -> str:
    """« 6.0 » -> « 6 »."""
    return re.sub(r"\.0+$", "", (raw or "").strip())


def gone_reason(t: dict) -> str:
    """Pourquoi l'élément n'est pas en service ; vide s'il l'est."""
    tags = [f"{k}={t[k]}" for g in GONE for k in (g, f"piste:{g}") if t.get(k, "no") != "no"]
    names = [f"nom « {v} »" for k, v in t.items() if k.split(":")[0] == "name" or k == "piste:name" if GONE_NAME.search(v)]
    return ", ".join(tags or names)


def kinds_of(t: dict) -> set[str]:
    kinds = set(re.split(r"[;|,]", t.get("piste:type", "")))
    return {"downhill" if k.startswith("downhill") else k for k in kinds}  # « downhillsurface=gravel » : balise mal saisie (Åre)


def flag(value: str | None) -> bool | None:
    return {"yes": True, "no": False}.get(value or "")


def minutes(text: str | None) -> float | None:
    """« 5.5 », « 5,5 » ou « 00:05:30 » -> minutes."""
    try:
        v = [float(p) for p in str(text or "").replace(",", ".").split(":")]
    except ValueError:
        return None
    return v[0] if len(v) == 1 else v[0] * 60 + v[1] + (v[2] / 60 if len(v) > 2 else 0)


def difficulty(st: Station, t: dict) -> str | None:
    """Couleur, ou None si OSM ne donne pas le niveau."""
    if "downhill" not in kinds_of(t):
        return "liaison"
    if t.get("piste:difficulty") == "freeride":
        return "itineraire"
    return COLORS[st.raw["colors"]].get(t.get("piste:difficulty", ""))


def is_groomed(t: dict) -> bool | None:
    """Damée ? None quand OSM ne le dit pas."""
    g = t.get("piste:grooming", "")
    if g in ("backcountry", "mogul", "no") or t.get("piste:difficulty") == "freeride":
        return False
    return True if g else None


def run_names(t: dict) -> tuple[str, str]:
    """(nom affiché, numéro). Sur une route, `name` est celui de la rue : le nom de piste passe devant."""
    ref = tidy_ref(t.get("piste:ref") or t.get("ref"))
    name = next((n for k in ("piste:name", "name:en", "name", "name:ja-Latn") if (n := clean_name(t.get(k)))), "")
    return name or (f"Piste {ref}" if ref else ""), ref


# --- géométrie ---------------------------------------------------------------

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


def _parts(geom) -> list:
    return list(getattr(geom, "geoms", [geom]))


def _merge(lines: list[LineString]) -> list[LineString]:
    geom = unary_union(lines)
    return _parts(linemerge(geom) if geom.geom_type == "MultiLineString" else geom)


def _node(p: tuple) -> tuple:
    return round(p[0], 1), round(p[1], 1)


# --- pistes ------------------------------------------------------------------

def read_osm(st: Station, raw: list[dict]) -> tuple[list[dict], list[dict]]:
    """Trie les éléments OSM : lignes de descente ou de liaison, et surfaces (pistes, snowparks)."""
    parent = {}  # une relation « route » donne son nom et son numéro à ses tronçons
    for e in raw:
        if e["type"] == "relation" and e["tags"].get("type") == "route" and "downhill" in kinds_of(e["tags"]):
            parent.update({m["ref"]: {k: v for k, v in e["tags"].items() if k in ("name", "ref", "piste:difficulty")} for m in e["members"]})
    ways, areas = [], []
    for e in raw:
        t = e.get("tags", {})
        k = kinds_of(t)
        if not k & {"downhill", "connection", "snow_park"} or gone_reason(t):
            continue
        t = {**parent.get(e["id"], {}), **t}
        name, ref = run_names(t)
        item = {"tags": t, "name": name, "ref": ref, "diff": difficulty(st, t), "groomed": is_groomed(t), "id": e["id"],
                "type": e["type"], "park": "snow_park" in k}
        if t.get("area") == "yes" or e["type"] == "relation" and t.get("type") == "multipolygon":
            areas += [{**item, "poly": p} for p in polygons(st, e) if p.area > 50]
        elif e["type"] == "way":
            pts = [st.to_xz(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
            if len(pts) < 2:
                continue
            full = LineString(pts)
            # Découpe exacte au bord de la zone ; la longueur perdue est mesurée dans la validation.
            lines = [g for g in _parts(full.intersection(frame(st, 2.0))) if g.geom_type == "LineString"]
            if len(lines) > 1:
                lines = _parts(linemerge(lines))
            lines = [g for g in lines if g.length > 1]
            if lines:
                ways.append({**item, "full_m": full.length, "lines": lines})
    return ways, areas


def longest_descent(st: Station, height: np.ndarray, lines: list[LineString]) -> list[LineString]:
    """Tracé principal = plus longue descente continue du groupe, puis les variantes. Aucun point n'est inventé."""
    edges = [orient_down(st, height, g) for g in _merge(lines)]
    if len(edges) == 1:
        return edges
    leaving = defaultdict(list)
    alt = {}
    for i, e in enumerate(edges):
        leaving[_node(e.coords[0])].append(i)
        for p in (e.coords[0], e.coords[-1]):
            alt[_node(p)] = float(sample(height, st, p[0], p[1]))
    best: dict[tuple, tuple[float, int | None]] = {}
    for node in sorted(alt, key=alt.get):  # du bas vers le haut
        best[node] = (0.0, None)
        for i in leaving[node]:
            end = _node(edges[i].coords[-1])
            total = edges[i].length + (best[end][0] if end != node and end in best else 0.0)
            if total > best[node][0]:
                best[node] = (total, i)
    node = max(best, key=lambda n: best[n][0])
    path, used = [], set()
    while (i := best[node][1]) is not None and i not in used:
        used.add(i)
        path += list(edges[i].coords)[1 if path else 0:]
        node = _node(edges[i].coords[-1])
    rest = [e for i, e in enumerate(edges) if i not in used]
    rest = _merge(rest) if rest else []
    return [LineString(path)] + sorted((orient_down(st, height, r) for r in rest), key=lambda l: -l.length)


def width_of(lines: list[LineString], areas: list[Polygon], tags: dict, diff: str) -> tuple[float, str]:
    """Largeur (m) et origine : balise, surface dessinée dans OSM, ou estimation."""
    told = number(tags.get("piste:width") or tags.get("width"))
    if told:
        return told, "osm_balise"
    found, total = [], 0
    for l in lines:
        for d in np.arange(min(5, l.length / 2), l.length, 25):
            total += 1
            p, q = l.interpolate(d), l.interpolate(min(d + 2, l.length))
            u = np.array([q.x - p.x, q.y - p.y])
            home = next((a for a in areas if a.contains(p)), None)
            if home is None or not u.any():
                continue
            side = np.array([-u[1], u[0]]) / np.hypot(*u) * 150
            cut = LineString([(p.x - side[0], p.y - side[1]), (p.x + side[0], p.y + side[1])]).intersection(home)
            found += [g.length for g in _parts(cut) if g.distance(p) < 0.5][:1]
    if total and len(found) >= 0.5 * total:
        return float(np.median(found)), "osm_surface"
    return ROAD_WIDTH if tags.get("highway") in ROADS else 2 * HALF_WIDTH[diff], "estimee"


def _clusters(members: list[dict]) -> list[list[dict]]:
    """Homonymes éloignés de plus de 150 m = pistes différentes."""
    out: list[list[dict]] = []
    for w in members:
        near = [c for c in out if any(a.distance(b) < 150 for o in c for a in o["lines"] for b in w["lines"])]
        out = [c for c in out if c not in near] + [sum(near, []) + [w]]
    return out


def build_runs(st: Station, raw: list[dict], height: np.ndarray) -> tuple[list[dict], list[dict]]:
    """Pistes orientées vers le bas et surfaces OSM. Un nom porté par deux couleurs donne deux entrées."""
    ways, areas = read_osm(st, raw)
    colors: dict[str, dict[str, float]] = defaultdict(lambda: defaultdict(float))
    for w in ways:
        if w["name"] and w["diff"] not in (None, "liaison"):
            colors[w["name"]][w["diff"]] += w["full_m"]
    groups: dict[tuple, list[dict]] = defaultdict(list)
    for w in ways:
        w["guess"] = w["diff"] is None
        if w["guess"]:  # niveau absent d'OSM : celui du reste de la piste, sinon bleue par défaut et signalée
            known = colors.get(w["name"])
            w["diff"] = max(known, key=known.get) if known else "bleue"
        solo = not w["name"] or w["diff"] == "liaison"
        groups[(w["id"],) if solo else (w["name"], w["diff"])].append(w)

    polys = [a["poly"] for a in areas]
    runs: list[dict] = []
    for members in groups.values():
        for part in _clusters(members):
            diff = part[0]["diff"]
            lines = longest_descent(st, height, [l for w in part for l in w["lines"]])
            s = stats(st, height, lines[0])
            name = "" if diff == "liaison" else part[0]["name"]
            tags = max(part, key=lambda w: w["full_m"])["tags"]
            grooms = {w["groomed"] for w in part}
            width, origin = width_of(lines, polys, tags, diff)
            local = next((w["tags"]["name"] for w in part if not is_latin(w["tags"].get("name", ""))), "")
            extra = {"ref": ", ".join(sorted({w["ref"] for w in part if w["ref"]})), "name_local": local,
                     "difficulty_osm": tags.get("piste:difficulty"),
                     "difficulty_unknown": True if diff != "liaison" and all(w["guess"] for w in part) else None,
                     "groomed": next(iter(grooms)) if len(grooms) == 1 else None,
                     "grooming_osm": tags.get("piste:grooming"), "lit": flag(tags.get("piste:lit")), "gladed": flag(tags.get("gladed"))}
            runs.append({"name": name, "difficulty": diff, "main": lines[0], "lines": lines,
                         "tracked": bool(name) and s["length_m"] >= TRACKED_LENGTH and s["vertical_m"] >= TRACKED_VERTICAL, **s,
                         "width_m": round(width, 1), "width_source": origin, "osm": sorted(w["id"] for w in part),
                         **{k: v for k, v in extra.items() if v not in (None, "")}})
    runs.sort(key=lambda r: (not r["tracked"], r["name"], -r["length_m"]))
    return runs, areas


# --- câbles et pylônes -------------------------------------------------------

def sag(span: float) -> float:
    return min(span * 0.018, 28.0)


def supports(dist: np.ndarray, ground: np.ndarray, max_span: float, tower: float, clear: float,
             ends: tuple[float, float] | None = None) -> list[tuple[float, float]]:
    """Pylônes estimés, là où OSM n'en a aucun : (distance, hauteur du câble). Découpe récursive des portées."""
    end = 4.5 if tower < 20 else 7.0
    first, last = ends or (ground[0] + end, ground[-1] + end)
    fixed = [(0, first), (len(dist) - 1, last)]

    def cut(a: tuple[int, float], b: tuple[int, float], depth: int) -> list[tuple[int, float]]:
        i, j = a[0], b[0]
        span = dist[j] - dist[i]
        if depth > 9 or j - i < 6 or span < 30:
            return []
        t = (dist[i:j + 1] - dist[i]) / span
        cable = a[1] + (b[1] - a[1]) * t - sag(span) * 4 * t * (1 - t)
        margin = cable - ground[i:j + 1]
        worst = int(np.argmin(margin[2:-2])) + 2
        # Garde au sol réduite près des gares.
        need = clear if min(dist[i + worst], dist[-1] - dist[i + worst]) > 40 else 2.0
        if margin[worst] >= need and span <= max_span:
            return []
        if margin[worst] < need:
            k = i + min(max(worst, 3), j - i - 3)
        else:  # portée trop longue : point haut dans le tiers central
            lo, hi = i + (j - i) // 3, i + 2 * (j - i) // 3 + 1
            k = lo + int(np.argmin(margin[lo - i:hi - i])) if max_span > 300 else (i + j) // 2
        mid = (k, ground[k] + tower)
        return cut(a, mid, depth + 1) + [mid] + cut(mid, b, depth + 1)

    pts = [fixed[0]] + cut(fixed[0], fixed[1], 0) + [fixed[1]]
    return [(float(dist[k]), float(h)) for k, h in pts]


def real_supports(dist: np.ndarray, ground: np.ndarray, at: list[float], max_span: float, tower: float, clear: float) -> list[tuple[float, float]]:
    """Câble posé sur les pylônes relevés dans OSM. Leur hauteur n'y est pas : on prend la plus basse qui dégage le câble."""
    end = 4.5 if tower < 20 else 7.0
    idx = np.array([0, *sorted({int(np.abs(dist - d).argmin()) for d in at}), len(dist) - 1])
    y, top = ground[idx] + tower, ground[idx] + tower * 2.5
    y[0], y[-1] = ground[0] + end, ground[-1] + end
    for _ in range(12):
        moved = False
        for a in range(len(idx) - 1):
            i, j = idx[a], idx[a + 1]
            span = dist[j] - dist[i]
            t = (dist[i:j + 1] - dist[i]) / span
            gap = y[a] + (y[a + 1] - y[a]) * t - sag(span) * 4 * t * (1 - t) - ground[i:j + 1]
            close = np.minimum(dist[i:j + 1], dist[-1] - dist[i:j + 1]) <= 40
            lack = float((np.where(close, 2.0, clear) - gap)[1:-1].max(initial=-1.0))
            for b in (a, a + 1):
                if lack > 0.05 and 0 < b < len(idx) - 1 and y[b] < top[b]:
                    y[b] = min(y[b] + lack, top[b])
                    moved = True
        if not moved:
            break
    out = [(float(dist[0]), float(y[0]))]
    for a in range(len(idx) - 1):
        i, j = idx[a], idx[a + 1]
        span = dist[j] - dist[i]
        t = (dist[i:j + 1] - dist[i]) / span
        gap = y[a] + (y[a + 1] - y[a]) * t - sag(span) * 4 * t * (1 - t) - ground[i:j + 1]
        if gap.min() < -0.5 and j - i > 6:  # câble sous terre : il manque des pylônes dans OSM
            out += supports(dist[i:j + 1], ground[i:j + 1], max_span, tower, clear, (y[a], y[a + 1]))[1:-1]
        out.append((float(dist[j]), float(y[a + 1])))
    return out


def turns(line: LineString, at: list[float], limit: float = 1.5) -> list[float]:
    """Sommets d'OSM que la ligne droite entre supports couperait : un câble ne tourne que sur un support."""
    corners = np.cumsum(np.hypot(*np.diff(np.array(line.coords), axis=0).T))[:-1]
    kept, added = [0.0, *at, line.length], []
    while len(corners):
        rope = LineString([line.interpolate(d) for d in sorted(kept)])
        off = [rope.distance(line.interpolate(d)) for d in corners]
        k = int(np.argmax(off))
        if off[k] <= limit:
            break
        kept.append(float(corners[k]))
        added.append(float(corners[k]))
    return added


# --- remontées ---------------------------------------------------------------

def longest_track(lines: list[LineString]) -> LineString:
    """Plus long des plus courts chemins entre deux bouts de voie : ignore doubles voies et évitements."""
    edges = _merge(lines)
    links = defaultdict(list)
    for i, e in enumerate(edges):
        a, b = _node(e.coords[0]), _node(e.coords[-1])
        links[a].append((b, i, False))
        links[b].append((a, i, True))

    def reach(start: tuple) -> dict:
        far, todo = {start: (0.0, [])}, [start]
        while todo:
            n = min(todo, key=lambda q: far[q][0])
            todo.remove(n)
            for m, i, back in links[n]:
                d = far[n][0] + edges[i].length
                if m not in far or d < far[m][0] - 1e-6:
                    far[m] = (d, far[n][1] + [(i, back)])
                    todo.append(m)
        return far

    ends = [n for n, l in links.items() if len(l) == 1] or list(links)[:1]
    _, path = max((max(reach(n).values(), key=lambda v: v[0]) for n in ends), key=lambda v: v[0])
    pts: list[tuple] = []
    for i, back in path:
        c = list(edges[i].coords)
        pts += (c[::-1] if back else c)[1 if pts else 0:]
    return LineString(pts)


def lift_ways(st: Station, raw: list[dict]) -> list[dict]:
    """Remontées en service. Les tronçons d'une même voie ferrée (funiculaire, crémaillère) sont recollés."""
    out: list[dict] = []
    rails: dict[tuple[str, str], list[tuple[dict, LineString]]] = defaultdict(list)
    trains = {t["operator"]: t["name"] for t in st.raw.get("trains", [])}
    for e in raw:
        t = e.get("tags", {})
        if e["type"] != "way" or gone_reason(t):
            continue
        rail = t.get("railway")
        kind = rail or t.get("aerialway")
        name = clean_name(t.get("name:en")) or clean_name(t.get("name")) or tidy_ref(t.get("ref"))
        if rail and rail != "funicular":
            if t.get("operator") not in trains or t.get("service"):
                continue
            name, kind = trains[t["operator"]], "railway"
        pts = [st.to_xz(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
        if kind not in LIFT or len(pts) < 2:
            continue
        item = {"tags": t, "type": kind, "name": name, "line": LineString(pts), "osm_ids": [e["id"]]}
        if rail:
            rails[(kind, name or str(e["id"]))].append(item)
        else:
            out.append(item)
    for parts in rails.values():
        for group in _clusters([{**p, "lines": [p["line"]]} for p in parts]):
            line = longest_track([p["line"] for p in group])
            under = sum(p["line"].intersection(line.buffer(0.5)).length for p in group if p["tags"].get("tunnel") == "yes")
            out.append({**max(group, key=lambda p: p["line"].length), "line": line, "tunnel_m": round(min(under, line.length)),
                        "osm_ids": sorted(p["osm_ids"][0] for p in group)})
    return out


def build_lifts(st: Station, raw: list[dict], nodes: list[dict], real: np.ndarray, game: np.ndarray) -> list[dict]:
    """`real` donne les altitudes publiées, `game` (altitude moins la base) la pose des câbles."""
    pylons = [Point(*st.to_xz(n["lon"], n["lat"])) for n in nodes if n["tags"].get("aerialway") == "pylon"]
    tree = STRtree(pylons) if pylons else None
    lifts = []
    for w in lift_ways(st, raw):
        part = max(_parts(w["line"].intersection(frame(st, 2.0))), key=lambda g: g.length)
        if part.geom_type != "LineString" or part.length < 20:
            continue
        kind, span, tower, clear, speed = LIFT[w["type"]]
        line = LineString(list(orient_down(st, real, part).coords)[::-1])  # bas -> haut
        near = [line.project(pylons[int(i)]) for i in tree.query(line.buffer(3), predicate="intersects")] if tree and tower else []
        at = sorted({round(d, 1) for d in near if 6 < d < line.length - 6})
        # Les sommets du tracé comptent autant que les pylônes : une voie ferrée tourne.
        bends = np.cumsum(np.hypot(*np.diff(np.array(line.coords), axis=0).T))[:-1]
        dist = np.unique(np.round([*np.linspace(0, line.length, max(2, int(line.length / 5) + 2)), *at, *bends], 1))
        pts = np.array([line.interpolate(d).coords[0] for d in dist])
        ground, h = sample(game, st, pts[:, 0], pts[:, 1]), sample(real, st, pts[:, 0], pts[:, 1])
        if not tower:
            sup = [(float(d), float(g) + 0.3) for d, g in zip(dist, ground)]
        elif at:
            sup = real_supports(dist, ground, at, span, tower, clear)
        else:
            sup = supports(dist, ground, span, tower, clear)
        count = len(sup)
        if tower:
            inner = [d for d, _ in sup[1:-1]]
            bent = turns(line, inner)
            if bent:
                sup = real_supports(dist, ground, sorted({*inner, *bent}), span, tower, clear)
        points = [[round(q.x, 1), round(y, 2), round(q.y, 1)] for d, y in sup for q in [line.interpolate(d)]]
        t = w["tags"]
        took = minutes(t.get("aerialway:duration"))
        told = float(np.hypot(np.diff(dist), np.diff(h)).sum()) / (took * 60) if took else 0.0
        lost = round(w["line"].length - part.length)
        extra = {"detachable": flag(t.get("aerialway:detachable")), "bubble": flag(t.get("aerialway:bubble")),
                 "heating": flag(t.get("aerialway:heating")), "capacity_h": number(t.get("aerialway:capacity")), "duration_min": took,
                 "tunnel_m": w.get("tunnel_m") or None, "summer_only": True if t.get("seasonal:winter") == "no" else None,
                 "cut_m": lost if lost > 5 else None}
        lifts.append({"name": w["name"], "kind": kind, "speed": round(told, 1) if 0.8 <= told <= 14 else speed, "points": points,
                      "line": line, "length_m": round(line.length), "vertical_m": round(float(h[-1] - h[0])),
                      "bottom_m": round(float(h[0])), "top_m": round(float(h[-1])), "seats": int(number(t.get("aerialway:occupancy")) or 0),
                      "osm": w["type"], "osm_ids": w["osm_ids"], "pylons": "aucun" if not tower else "estimes" if not at else "osm" if count <= len(at) + 2 else "partiels",
                      **{k: v for k, v in extra.items() if v is not None}})
    return sorted(lifts, key=lambda x: -x["length_m"])
