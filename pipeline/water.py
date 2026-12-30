"""Eau réelle : lacs, cours d'eau et cascades d'OpenStreetMap posés sur le relief -> water.json.

Contrat : docs/DIRECTION.md, chapitre 8. Champs ajoutés en complément : `intermittent` (lacs),
`waterway`, `width_estimated`, `crossings`.
"""
from __future__ import annotations

import math
from collections import defaultdict

import numpy as np
from rasterio.features import rasterize
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree

from .config import Station, sample

WIDTH = {"river": 8.0, "canal": 2.5, "stream": 2.0, "ditch": 1.0, "drain": 1.0}  # quand OSM ne dit rien
SHORE = 0.8         # au-dessus du niveau, le relief mesuré est une berge
BANK = 1.5          # au-dessus du niveau, à l'intérieur du tracé : une rive, pas une île d'eau
LAKE_DEPTH = 0.5   # le sol sous la surface d'un lac : fond inconnu, on le met juste dessous
MIN_LAKE_M2 = 60.0
STEP = 6.0


def number(text: str | None) -> float | None:
    try:
        return float(str(text).replace("m", "").replace(",", ".").strip())
    except ValueError:
        return None


def polygons(st: Station, e: dict) -> list[Polygon]:
    """Surface OSM (way fermé ou relation multipolygone) en mètres de jeu."""
    if e["type"] == "way":
        pts = [st.to_xz(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
        geom = Polygon(pts).buffer(0) if len(pts) >= 4 else Polygon()
    else:
        rings: dict[str, list[LineString]] = {"outer": [], "inner": []}
        for m in e.get("members", []):
            pts = [st.to_xz(g["lon"], g["lat"]) for g in m.get("geometry") or [] if g]
            if len(pts) >= 2 and m["type"] == "way":
                rings["inner" if m.get("role") == "inner" else "outer"].append(LineString(pts))
        outer = unary_union(list(polygonize(unary_union(rings["outer"])))) if rings["outer"] else Polygon()
        inner = unary_union(list(polygonize(unary_union(rings["inner"])))) if rings["inner"] else Polygon()
        geom = outer.difference(inner).buffer(0)
    geom = geom.intersection(frame(st))
    parts = geom.geoms if isinstance(geom, MultiPolygon) or geom.geom_type == "GeometryCollection" else [geom]
    return [p for p in parts if p.geom_type == "Polygon" and not p.is_empty]


def frame(st: Station, margin: float = 0.0):
    return box(-st.size_x / 2 + margin, -st.size_z / 2 + margin, st.size_x / 2 - margin, st.size_z / 2 - margin)


def raster(st: Station, polys: list[Polygon], touched: bool = False) -> np.ndarray:
    flip = [Polygon([(x, -z) for x, z in p.exterior.coords], [[(x, -z) for x, z in r.coords] for r in p.interiors]) for p in polys]
    return rasterize([(p, 1) for p in flip], (st.rows, st.cols), transform=st.transform, dtype=np.uint8, all_touched=touched).astype(bool)


# --- lacs --------------------------------------------------------------------

def is_river(t: dict) -> bool:
    return t.get("water") in ("river", "stream", "canal") or t.get("waterway") == "riverbank"


def lake_level(st: Station, relief: np.ndarray, poly: Polygon) -> float:
    """Médiane du relief sur l'eau (loin des berges quand la taille le permet), jamais au-dessus des berges."""
    inner = poly.buffer(-1.5 * st.cell)
    zone = inner if inner.area > 9 * st.cell ** 2 else poly
    x0, z0, x1, z1 = zone.bounds
    step = max(min(st.cell, (x1 - x0) / 6, (z1 - z0) / 6), 1.0)
    grid = [(x, z) for x in np.arange(x0, x1 + step, step) for z in np.arange(z0, z1 + step, step) if zone.contains(Point(x, z))]
    pts = np.array(grid or [poly.representative_point().coords[0]])
    level = float(np.median(sample(relief, st, pts[:, 0], pts[:, 1])))
    ring = np.array([poly.exterior.interpolate(d).coords[0] for d in np.arange(0, poly.exterior.length, max(st.cell, 3.0))])
    return min(level, float(np.percentile(sample(relief, st, ring[:, 0], ring[:, 1]), 40)))


def off_the_bank(st: Station, relief: np.ndarray, poly: Polygon, level: float) -> Polygon:
    """Retire du lac les bouts de rive haute que le tracé d'OSM recouvre de quelques mètres."""
    inside = raster(st, [poly])
    rows, cols = np.nonzero(inside & (relief > level + BANK))
    if not len(rows) or len(rows) > 0.02 * inside.sum():   # beaucoup : un lac en eaux basses, le jeu s'en charge
        return poly
    x, z = (cols - (st.cols - 1) / 2) * st.cell, (rows - (st.rows - 1) / 2) * st.cell
    left = poly.difference(unary_union([Point(a, b).buffer(1.5 * st.cell, quad_segs=2) for a, b in zip(x, z)]))
    return max(left.geoms, key=lambda p: p.area) if left.geom_type == "MultiPolygon" else left


def build_lakes(st: Station, raw: list[dict], relief: np.ndarray, base: float) -> list[dict]:
    out = []
    for e in raw:
        t = e["tags"]
        if not (t.get("natural") == "water" or t.get("landuse") == "reservoir") or is_river(t):
            continue
        if t.get("covered") == "yes" or t.get("location") == "underground" or t.get("water") == "wastewater":
            continue
        for poly in polygons(st, e):
            if poly.area < MIN_LAKE_M2:
                continue
            if any(o["poly"].intersection(poly).area > 0.5 * poly.area for o in out):
                continue  # même plan d'eau dessiné deux fois
            if t.get("water") in ("reservoir", "basin") or t.get("landuse") == "reservoir":
                kind = "reservoir"
            elif t.get("water") in ("lake", "pond"):
                kind = t["water"]
            else:
                kind = "lake" if poly.area > 5000 else "pond"
            level = lake_level(st, relief, poly)
            if kind != "reservoir":
                poly = off_the_bank(st, relief, poly, level)
            shape = poly.simplify(0.4)
            shape = shape if shape.geom_type == "Polygon" and not shape.is_empty else poly
            lake = {"name": t.get("name", ""), "kind": kind, "level": round(level - base, 2),
                    "rings": [[[round(x, 1), round(z, 1)] for x, z in r.coords[:-1]] for r in (shape.exterior, *shape.interiors)],
                    "osm": f"{e['type']}/{e['id']}", "poly": poly}
            if t.get("intermittent") == "yes" or t.get("seasonal") == "yes":
                lake["intermittent"] = True
            out.append(lake)
    return sorted(out, key=lambda l: -l["poly"].area)


def carve_lakes(st: Station, game: np.ndarray, lakes: list[dict]) -> np.ndarray:
    """Le sol passe juste sous la surface, là où l'eau est vraiment : un barrage en eaux basses garde ses berges à nu."""
    game = game.copy()
    for l in lakes:
        mask = raster(st, [l["poly"]]) & (game < l["level"] + SHORE)
        game[mask] = np.minimum(game[mask], l["level"] - LAKE_DEPTH)
    return game


# --- cours d'eau -------------------------------------------------------------

def falling(y: np.ndarray) -> np.ndarray:
    """Profil qui descend toujours, au plus près du relief (régression isotone)."""
    blocks: list[list[float]] = []
    for v in y:
        blocks.append([float(v), 1])
        while len(blocks) > 1 and blocks[-2][0] < blocks[-1][0]:
            b, n = blocks.pop()
            a, m = blocks.pop()
            blocks.append([(a * m + b * n) / (m + n), m + n])
    return np.concatenate([np.full(int(n), v) for v, n in blocks])


def _chains(ways: list[dict]) -> list[dict]:
    """Recolle les tronçons qui se suivent (même nom, même type), dans le sens de l'eau."""
    starts, ends = defaultdict(list), defaultdict(list)
    for i, w in enumerate(ways):
        starts[(w["pts"][0], w["key"])].append(i)
        ends[(w["pts"][-1], w["key"])].append(i)

    def next_of(i: int) -> int | None:
        k = (ways[i]["pts"][-1], ways[i]["key"])
        return starts[k][0] if len(starts[k]) == 1 and len(ends[k]) == 1 and starts[k][0] != i else None

    follow = {i: next_of(i) for i in range(len(ways))}
    heads = [i for i in follow if i not in set(follow.values())]
    out, done = [], set()
    for i in heads + list(follow):
        if i in done:
            continue
        pts, ids = list(ways[i]["pts"]), [ways[i]["id"]]
        done.add(i)
        while follow[i] is not None and follow[i] not in done:
            i = follow[i]
            done.add(i)
            pts += ways[i]["pts"][1:]
            ids.append(ways[i]["id"])
        out.append({**ways[i], "pts": pts, "ids": ids})
    return out


def build_streams(st: Station, raw: list[dict], relief: np.ndarray, base: float, lakes: list[dict]) -> list[dict]:
    banks = [p for e in raw if is_river(e["tags"]) for p in polygons(st, e)]
    ways = []
    for e in raw:
        t = e["tags"]
        kind = t.get("waterway")
        if e["type"] != "way" or kind not in WIDTH or t.get("tunnel") not in (None, "no") or t.get("location") == "underground" \
                or t.get("covered") == "yes" or t.get("man_made") == "pipeline":
            continue
        pts = [tuple(np.round(st.to_xz(g["lon"], g["lat"]), 2)) for g in e["geometry"] if g]
        width = number(t.get("width"))
        name = t.get("name", "")
        dry = t.get("intermittent") == "yes" or t.get("seasonal") == "yes"
        if len(pts) >= 2:
            ways.append({"id": e["id"], "pts": pts, "kind": kind, "name": name, "width": width, "dry": dry, "key": (name, kind, width, dry)})
    water = unary_union([l["poly"] for l in lakes]) if lakes else Polygon()
    area = frame(st, 1.0)
    out = []
    for w in _chains(ways):
        geom = LineString(w["pts"]).intersection(area).difference(water)
        parts = [g for g in getattr(geom, "geoms", [geom]) if g.geom_type == "LineString" and g.length > 4]
        # Une ligne qui touche le bord ou un lac est découpée ; on recolle les morceaux contigus.
        for g in parts:
            line = np.array(g.coords)
            n = max(2, int(math.ceil(g.length / STEP)) + 1)
            keep = sorted({*np.linspace(0, g.length, n), *np.cumsum([0, *np.hypot(*np.diff(line, axis=0).T)])[1:-1]})
            p = np.array([g.interpolate(d).coords[0] for d in keep])
            y = sample(relief, st, p[:, 0], p[:, 1]) - base
            if y[-1] > y[0] + 2.0:  # tracé dessiné à l'envers : l'eau descend, le relief fait foi
                p, y = p[::-1], y[::-1]
            width, guess = w["width"], False
            if width is None:
                mid = g.interpolate(0.5, normalized=True)
                near = next((b for b in banks if b.distance(mid) < 1), None)
                if near is not None and w["kind"] in ("stream", "ditch", "drain") and 2 * near.area / near.length > 12:
                    near = None  # ruisseau qui se jette dans un fleuve : cette surface n'est pas la sienne
                width = 2 * near.area / near.length if near is not None else WIDTH[w["kind"]]
                guess = near is None
            out.append({"name": w["name"], "kind": "river" if w["kind"] == "river" else "stream", "width": round(max(width, 0.5), 1),
                        "xz": p, "y": falling(y), "intermittent": w["dry"], "waterway": w["kind"], "width_estimated": guess, "osm": w["ids"]})
    _meet(out, lakes)
    return out


def _meet(streams: list[dict], lakes: list[dict]) -> None:
    """Raccorde les altitudes : affluent -> cours d'eau, cours d'eau -> lac, lac -> émissaire."""
    where: dict[tuple, list[tuple[int, int]]] = defaultdict(list)
    for i, s in enumerate(streams):
        for k, (x, z) in enumerate(s["xz"]):
            where[(round(x, 1), round(z, 1))].append((i, k))
    tree = STRtree([l["poly"] for l in lakes]) if lakes else None

    def lake_at(p: np.ndarray) -> float | None:
        if tree is None:
            return None
        k = tree.query(Point(p).buffer(0.5), predicate="intersects")
        return lakes[int(k[0])]["level"] if len(k) else None

    for _ in range(6):
        for i, s in enumerate(streams):
            y = s["y"]
            goal = lake_at(s["xz"][-1])
            if goal is not None and abs(goal - y[-1]) > 3:
                continue  # lac en eaux basses : le ruisseau s'arrête sur la berge réelle
            if goal is None:
                others = [streams[j]["y"][k] for j, k in where[tuple(np.round(s["xz"][-1], 1))] if j != i]
                goal = min(others) if others else None
            if goal is not None:
                y = np.maximum(y, goal)
                y[-1] = goal
            top = lake_at(s["xz"][0])
            if top is not None and abs(top - y[0]) <= 3:
                y = np.minimum(y, top)
                y[0] = top if y[0] <= top else y[0]
            s["y"] = falling(y)


# --- cascades et croisements -------------------------------------------------

def build_falls(st: Station, raw: list[dict], streams: list[dict], relief: np.ndarray, base: float) -> list[dict]:
    """La cascade est un point dans OSM : haut et bas sont lus sur le ruisseau, à la plus forte chute autour du point."""
    lines = [LineString(s["xz"]) for s in streams]
    out = []
    for e in raw:
        t = e["tags"]
        if t.get("waterway") != "waterfall":
            continue
        g = e if "lat" in e else (e.get("geometry") or [e.get("center") or {}])[0]
        if "lat" not in g:
            continue
        p = Point(*st.to_xz(g["lon"], g["lat"]))
        if not frame(st, 20).contains(p) or not lines:
            continue
        k = min(range(len(lines)), key=lambda i: lines[i].distance(p))
        if lines[k].distance(p) > 40:
            continue
        line, at = lines[k], lines[k].project(p)
        tall = number(t.get("height"))
        reach = max(30.0, tall or 0)
        d = np.arange(max(at - reach, 0), min(at + reach, line.length) + 0.1, 2.0)
        q = np.array([line.interpolate(v).coords[0] for v in d])
        y = np.minimum.accumulate(sample(relief, st, q[:, 0], q[:, 1]) - base)
        drop = -np.diff(y)
        if len(drop) < 2 or y[0] - y[-1] < 1:
            continue
        keep = np.nonzero(drop >= 0.4 * drop.max())[0]  # partie raide continue autour du maximum
        a = b = int(drop.argmax())
        while a - 1 in keep:
            a -= 1
        while b + 1 in keep:
            b += 1
        top, low = (q[a], y[a]), (q[b + 1], y[b + 1])
        fall = {"name": t.get("name", ""), "top": [round(top[0][0], 1), round(float(top[1]), 2), round(top[0][1], 1)],
                "bottom": [round(low[0][0], 1), round(float(low[1]), 2), round(low[0][1], 1)],
                "width": number(t.get("width")) or streams[k]["width"], "stream": k, "osm": f"{e['type']}/{e['id']}"}
        if tall:
            fall["height_osm"] = tall
        out.append(fall)
    return out


def crossings(lakes: list[dict], streams: list[dict], runs: list[dict]) -> list[dict]:
    """Croisements piste / eau à l'air libre. Les passages busés sont déjà retirés des cours d'eau."""
    out = []
    lines = [LineString(s["xz"]) for s in streams]
    tree = STRtree(lines) if lines else None
    ponds = STRtree([l["poly"] for l in lakes]) if lakes else None
    for i, r in enumerate(runs):
        for l in r["lines"]:
            for k in tree.query(l, predicate="intersects") if tree else []:
                hit = l.intersection(lines[int(k)])
                for p in getattr(hit, "geoms", [hit]):
                    c = p.representative_point()
                    out.append({"water": "stream", "index": int(k), "piste": i, "name": r["name"], "x": round(c.x, 1), "z": round(c.y, 1)})
            for k in ponds.query(l, predicate="intersects") if ponds else []:
                part = l.intersection(lakes[int(k)]["poly"])
                c = part.representative_point()
                out.append({"water": "lake", "index": int(k), "piste": i, "name": r["name"], "x": round(c.x, 1), "z": round(c.y, 1),
                            "length_m": round(part.length, 1)})
    return out


def build_water(st: Station, raw: list[dict], relief: np.ndarray, base: float, runs: list[dict]) -> tuple[dict, list[dict]]:
    """Renvoie le document water.json et les lacs avec leur polygone (pour le relief et la carte)."""
    lakes = build_lakes(st, raw, relief, base)
    streams = build_streams(st, raw, relief, base, lakes)
    falls = build_falls(st, raw, streams, relief, base)
    doc = {
        "source": "OpenStreetMap (ODbL)",
        "lakes": [{k: v for k, v in l.items() if k != "poly"} for l in lakes],
        "streams": [{**{k: v for k, v in s.items() if k not in ("xz", "y")},
                     "line": [[round(float(x), 1), round(float(y), 2), round(float(z), 1)] for (x, z), y in zip(s["xz"], s["y"])]}
                    for s in streams],
        "falls": falls,
        "crossings": crossings(lakes, streams, runs),
    }
    return doc, lakes
