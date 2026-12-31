"""Compare chaque station générée à OSM, au relief source et aux chiffres publiés -> docs/VALIDATION.md.

`python -m pipeline.validate` relit le cache des sources ; `--reference` refait aussi les témoins de tests/reference.
"""
from __future__ import annotations

import gzip
import json
import sys

import numpy as np
from scipy.ndimage import map_coordinates
from shapely.geometry import LineString, MultiLineString, Point, box
from shapely.ops import unary_union

from . import osm, relief
from .config import OUTPUT, ROOT, Station, all_ids, load_station, sample
from .formats import lire
from .network import LIFT, clean_name, gone_reason

REFERENCE = ROOT / "tests" / "reference"
PUBLISHED = json.loads((ROOT / "pipeline" / "references.json").read_text(encoding="utf-8"))
LIMITS = {"vertical_m": 0.05, "top_m": 0.015, "bottom_m": 0.03, "pistes": 0.35, "lifts": 0.25}
LABEL = {"vertical_m": "Dénivelé (m)", "top_m": "Point haut (m)", "bottom_m": "Point bas (m)",
         "pistes": "Pistes nommées", "lifts": "Remontées"}
MAX_SLOPE = 120  # au-delà, le tracé ou le relief est à regarder


# --- chiffres officiels ------------------------------------------------------

def measure(doc: dict) -> dict[str, float]:
    """Extrêmes des remontées du domaine, nombre de pistes et d'appareils."""
    lifts = [l for l in doc["lifts"] if l["name"] not in doc["official"].get("outside", [])]
    top, bottom = max(l["top_m"] for l in lifts), min(l["bottom_m"] for l in lifts)
    return {"top_m": top, "bottom_m": bottom, "vertical_m": top - bottom,
            "pistes": sum(p["tracked"] for p in doc["pistes"]), "lifts": len(lifts)}


def gap(value: float, official: float) -> float:
    return (value - official) / official


def check(doc: dict) -> list[dict]:
    m = measure(doc)
    rows = []
    for key, limit in LIMITS.items():
        ref = doc["official"].get(key)
        if ref:
            e = gap(m[key], ref)
            rows.append({"key": key, "value": m[key], "official": ref, "gap": e, "alert": abs(e) > limit})
    return rows


def load(station_id: str) -> dict:
    return json.loads((OUTPUT / station_id / "station.json").read_text(encoding="utf-8"))


def heights(doc: dict) -> np.ndarray:
    raw = lire(OUTPUT / doc["id"] / "height.bin")
    return np.frombuffer(raw, "<f4").reshape(doc["rows"], doc["cols"]) + doc["base_alt"]


# --- OSM brut, relu sans passer par network.py --------------------------------

def raw_lines(st: Station, raw: list[dict], gone: bool = False) -> tuple[dict[int, LineString], dict[int, LineString]]:
    """Pistes de descente et remontées d'OSM en service (ou, avec `gone`, écartées), découpées à la zone."""
    hx, hz = st.size_x / 2 - 2, st.size_z / 2 - 2  # le jeu garde 2 m de marge au bord
    zone = box(-hx, -hz, hx, hz)
    runs, lifts = {}, {}
    for e in raw:
        t = e.get("tags", {})
        if e["type"] != "way" or bool(gone_reason(t)) != gone:
            continue
        run = "downhill" in t.get("piste:type", "") and t.get("area") != "yes"
        lift = t.get("aerialway") in LIFT or t.get("railway") == "funicular"
        pts = [st.to_xz(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
        if not (run or lift) or len(pts) < 2:
            continue
        line = LineString(pts).intersection(zone)
        if line.length > 1:
            (runs if run else lifts)[e["id"]] = line
    return runs, lifts


def removed(st: Station, raw: list[dict]) -> list[str]:
    """Ce qui est dans OSM mais fermé pour de bon ou pas encore construit, donc absent du jeu."""
    tags = {e["id"]: e["tags"] for e in raw if e["type"] == "way"}
    return [f"- {what} {clean_name(tags[i].get('name')) or 'sans nom'}, {line.length:.0f} m ([OSM {i}](https://www.openstreetmap.org/way/{i})) : {gone_reason(tags[i])}"
            for what, lines in zip(("Piste", "Remontée"), raw_lines(st, raw, gone=True)) for i, line in lines.items()]


def vertices(line) -> np.ndarray:
    return np.vstack([np.array(g.coords) for g in getattr(line, "geoms", [line])])


def match(raw: dict[int, LineString], items: list[dict], ids: str, shape) -> dict:
    """Complétude et écart horizontal, dans les deux sens, entre OSM et le jeu."""
    owner = {i: k for k, item in enumerate(items) for i in item[ids]}
    shapes = [shape(item) for item in items]
    far, missing = [], []
    for i, line in raw.items():
        if i not in owner:
            missing.append(i)
            continue
        far += [shapes[owner[i]].distance(Point(p)) for p in vertices(line)]
    source = unary_union(list(raw.values()))
    back = [source.distance(Point(p)) for k, item in enumerate(items) if any(i in raw for i in item[ids]) for p in vertices(shapes[k])]
    return {"count": len(raw), "found": len(raw) - len(missing), "missing": missing, "km": sum(l.length for l in raw.values()) / 1000,
            "max_m": max(far + back), "p95_m": float(np.percentile(far + back, 95))}


def piste_shape(p: dict) -> MultiLineString:
    return MultiLineString([l for l in p["lines"] if len(l) > 1])


def lift_shape(l: dict) -> LineString:
    return LineString([(x, z) for x, _, z in l["points"]])


# --- relief -------------------------------------------------------------------

def smooth_ground(game: np.ndarray, st: Station, x: np.ndarray, z: np.ndarray) -> np.ndarray:
    """Sol tel que le jeu le lit : B-spline cubique sur la grille."""
    c, r = st.grid_index(x, z)
    return map_coordinates(game, [r, c], order=3, prefilter=False, mode="nearest")


def on_runs(doc: dict, step: float = 10.0) -> np.ndarray:
    pts = []
    for p in doc["pistes"]:
        for l in p["lines"]:
            if p["difficulty"] != "liaison" and len(l) > 1:
                g = LineString(l)
                pts += [g.interpolate(d).coords[0] for d in np.arange(0, g.length, step)]
    return np.array(pts)


def relief_gaps(st: Station, doc: dict, real: np.ndarray, places: list[dict]) -> dict:
    game = heights(doc)
    p = on_runs(doc)
    base = sample(real, st, p[:, 0], p[:, 1])
    grid = np.abs(sample(game, st, p[:, 0], p[:, 1]) - base)
    felt = np.abs(smooth_ground(game, st, p[:, 0], p[:, 1]) - base)
    peaks = []
    for e in places:
        t = e.get("tags", {})
        try:
            ele = float(t.get("ele", ""))
        except ValueError:
            continue
        x, z = st.to_xz(e["lon"], e["lat"]) if "lat" in e else (1e9, 1e9)
        if t.get("natural") != "peak" or not st.inside(x, z, 40):
            continue
        c, r = (int(round(float(v))) for v in st.grid_index(x, z))
        k = int(30 / st.cell)  # le point OSM n'est pas toujours posé sur la cime
        peaks.append(float(real[r - k:r + k + 1, c - k:c + k + 1].max()) - ele)
    return {"grid_p95": float(np.percentile(grid, 95)), "grid_max": float(grid.max()),
            "felt_median": float(np.median(felt)), "felt_p95": float(np.percentile(felt, 95)), "felt_max": float(felt.max()),
            "all_max": float(np.abs(game - real).max()), "peaks": len(peaks),
            "peak_median": float(np.median(peaks)) if peaks else 0.0, "peak_abs": float(np.median(np.abs(peaks))) if peaks else 0.0}


# --- chiffres publiés ----------------------------------------------------------

def compare(doc: dict) -> list[dict]:
    rows = []
    game = heights(doc)
    st = load_station(doc["id"])
    for ref in PUBLISHED.get(doc["id"], []):
        items = doc["pistes"] if ref["kind"] == "piste" else doc["lifts"]
        same = [i for i in items if i["name"] == ref["name"]]
        if not same:
            raise ValueError(f"{doc['id']} : {ref['name']} absent des données")
        best = max(same, key=lambda i: i["length_m"])
        if ref["kind"] == "piste":
            l = np.array(best["lines"][0])
            h = sample(game, st, l[:, 0], l[:, 1])
            row = {"length_m": best["length_m"], "total_m": sum(LineString(k).length for i in same for k in i["lines"]), "top_m": h.max(), "bottom_m": h.min()}
        else:  # longueur dans la pente, comme les fiches des appareils
            row = {"length_m": np.hypot(best["length_m"], best["vertical_m"]), "top_m": best["top_m"], "bottom_m": best["bottom_m"]}
        rows.append({**ref, "game": {**row, "vertical_m": row["top_m"] - row["bottom_m"]}})
    return rows


# --- rapport -------------------------------------------------------------------

def audit(station_id: str) -> dict:
    st, doc = load_station(station_id), load(station_id)
    raw = osm.fetch(st, "osm_brut")
    runs, lifts = raw_lines(st, raw)
    down = [p for p in doc["pistes"] if p["difficulty"] != "liaison"]
    named = [p for p in down if p["name"]]
    return {"doc": doc, "st": st, "removed": removed(st, raw), "runs": match(runs, doc["pistes"], "osm", piste_shape), "lifts": match(lifts, doc["lifts"], "osm_ids", lift_shape),
            "relief": relief_gaps(st, doc, relief.fetch_relief(st), osm.fetch(st, "lieux")), "rows": check(doc), "published": compare(doc),
            "unnamed": len(down) - len(named), "local_only": sum(1 for p in down if not p["name"] and p.get("name_local")),
            "no_level": sum(bool(p.get("difficulty_unknown")) for p in down), "no_groom": sum(p.get("groomed") is None for p in down),
            "width": {k: sum(p["width_source"] == k for p in down) for k in ("osm_surface", "osm_balise", "estimee")},
            "pylons": {k: sum(l["pylons"] == k for l in doc["lifts"]) for k in ("osm", "partiels", "estimes")},
            "cut": sum(l.get("cut_m", 0) > 0 for l in doc["lifts"]), "total": len(down)}


def _num(v: float | None) -> str:
    return "–" if v is None else f"{v:.0f}"


def write_report() -> str:
    audits = [audit(i) for i in all_ids() if (OUTPUT / i / "station.json").exists()]
    out = ["# Validation des données", "",
           "Fichier généré par `python -m pipeline.validate`. Rien n'est étiré : exagération 1,0 partout.",
           "Une alerte signale un écart au-delà du seuil ; elle est expliquée, pas masquée.", "",
           "## Écarts mesurés", "",
           "« Sol joué » : surface lissée que le jeu calcule entre les points de la grille, comparée au relief source sur l'axe des pistes.", "",
           "Remontées : les écarts de 3 à 6 m sont la seconde voie des funiculaires et télécabines à double voie, dont le jeu garde une seule.", "",
           "| Station | Tronçons de piste OSM repris | Km | Écart horizontal max | Remontées OSM reprises | Écart horizontal max | Grille : écart p95 / max | Sol joué : médiane / p95 / max | Sommets OSM : écart médian (nombre) |",
           "|---|---|---|---|---|---|---|---|---|"]
    for a in audits:
        r, l, h = a["runs"], a["lifts"], a["relief"]
        out.append(f"| {a['doc']['short_name']} | {r['found']}/{r['count']} | {r['km']:.1f} | {r['max_m']:.2f} m | {l['found']}/{l['count']} | {l['max_m']:.2f} m "
                   f"| {h['grid_p95']:.2f} / {h['grid_max']:.2f} m | {h['felt_median']:.2f} / {h['felt_p95']:.2f} / {h['felt_max']:.2f} m "
                   f"| {h['peak_median']:+.1f} m ({h['peaks']}) |")
    out += ["", "## Ce qu'OSM ne dit pas", "",
            "| Station | Pistes | Sans nom | dont nom local seul | Sans difficulté | Damage inconnu | Largeur : surface / balise / estimée | Pylônes : relevés / partiels / estimés | Remontées coupées au bord |",
            "|---|---|---|---|---|---|---|---|---|"]
    for a in audits:
        w, p = a["width"], a["pylons"]
        out.append(f"| {a['doc']['short_name']} | {a['total']} | {a['unnamed']} | {a['local_only']} | {a['no_level']} | {a['no_groom']} "
                   f"| {w['osm_surface']} / {w['osm_balise']} / {w['estimee']} | {p['osm']} / {p['partiels']} / {p['estimes']} | {a['cut']} |")
    out += ["", "## Pistes et remontées écartées", "",
            "Fermées définitivement, démontées ou pas encore construites selon les balises ou le nom dans OSM. Longueur à plat dans la zone.",
            "Une fermeture qu'OSM n'indique pas ne peut pas être vue ici."]
    for a in audits:
        out += ["", f"### {a['doc']['short_name']}", "", *(a["removed"] or ["Aucune."])]
    for a in audits:
        doc = a["doc"]
        used = ", ".join(f"[{relief.SOURCES[k][1]}]({relief.SOURCES[k][3]}) {v:.2%}" for k, v in doc["relief_sources"].items())
        links = ", ".join(f"[{u.split('/')[2]}]({u})" for u in doc["official"]["sources"])
        out += ["", f"## {doc['name']}", "", f"Relief : {used}. Maille {doc['cell']:g} m. Chiffres de référence : {links}.", "",
                "| Mesure | Jeu | Publié | Écart | État |", "|---|---|---|---|---|"]
        out += [f"| {LABEL[r['key']]} | {r['value']} | {r['official']} | {r['gap']:+.1%} | {'ALERTE' if r['alert'] else 'OK'} |" for r in a["rows"]]
        if doc["official"].get("note"):
            out += ["", doc["official"]["note"]]
        steep = [f"{p['name'] or 'sans nom'} ({p['max_slope_pct']} %)" for p in doc["pistes"] if p["max_slope_pct"] > MAX_SLOPE]
        out += ["", f"Pente de plus de {MAX_SLOPE} % sur 50 m : {', '.join(steep) or 'aucune piste'}.", "",
                "| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |", "|---|---|---|---|---|---|---|"]
        for r in a["published"]:
            g = r["game"]
            told = {**r, "vertical_m": r.get("vertical_m") or (r["top_m"] - r["bottom_m"] if "top_m" in r else None)}
            size, *cells = [f"{_num(g[k])} / {_num(told.get(k))}" for k in ("length_m", "top_m", "bottom_m", "vertical_m")]
            out.append(f"| {r['name']} ({'piste' if r['kind'] == 'piste' else 'remontée'}) | {size} | {_num(g.get('total_m'))} | {' | '.join(cells)} | [{r['source'].split('/')[2]}]({r['source']}) |")
        out += [""] + [f"- {r['name']} : {r['note']}" for r in a["published"] if r.get("note")]
    text = "\n".join(out).rstrip() + "\n"
    (ROOT / "docs" / "VALIDATION.md").write_text(text, encoding="utf-8", newline="\n")
    return text


def write_reference(station_id: str) -> None:
    """Témoin léger pour les tests : tracés OSM et altitudes sources, sans avoir besoin du cache."""
    st, doc = load_station(station_id), load(station_id)
    runs, lifts = raw_lines(st, osm.fetch(st, "osm_brut"))
    real = relief.fetch_relief(st)
    p = on_runs(doc, 60.0)
    rng = np.random.default_rng(1)
    free = rng.uniform(-0.49, 0.49, (3000, 2)) * [st.size_x, st.size_z]

    def heights_at(q: np.ndarray) -> list[list[float]]:
        return [[round(float(x), 1), round(float(z), 1), round(float(h), 2)] for (x, z), h in zip(q, sample(real, st, q[:, 0], q[:, 1]))]

    def pack(lines: dict) -> dict:
        return {str(i): [[round(float(x), 1), round(float(z), 1)] for x, z in vertices(l)] for i, l in lines.items()}

    data = {"pistes": pack(runs), "remontees": pack(lifts), "sur_piste": heights_at(p), "partout": heights_at(free)}
    REFERENCE.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, separators=(",", ":")).encode()
    (REFERENCE / f"{station_id}.json.gz").write_bytes(gzip.compress(text, 9, mtime=0))


if __name__ == "__main__":
    if "--reference" in sys.argv:
        for i in all_ids():
            write_reference(i)
    print(write_report())
