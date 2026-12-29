"""Fichier d'essai de l'eau, au format du chapitre 8 de DIRECTION.md, tiré d'OpenStreetMap.

Usage : python -m outils.eau_essai <osm.json> <station>
Sert seulement tant que pipeline/ n'a pas écrit water.json ; n'invente rien.
"""
import gzip
import json
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import MultiLineString, Polygon
from shapely.ops import polygonize, unary_union

from pipeline.config import OUTPUT, load_station, sample


def main() -> None:
    src, sid = Path(sys.argv[1]), sys.argv[2]
    st = load_station(sid)
    raw = gzip.decompress((OUTPUT / sid / "height.bin").read_bytes())
    h = np.frombuffer(raw, "<f4").reshape(st.rows, st.cols)
    ground = lambda x, z: float(sample(h, st, x, z))
    lakes, streams, falls = [], [], []

    def xz(geom):
        return [tuple(float(v) for v in st.to_xz(g["lon"], g["lat"])) for g in geom if g]

    for e in json.loads(src.read_text(encoding="utf-8")):
        t = e["tags"]
        if t.get("natural") == "water":
            if t.get("water") in ("river", "stream", "basin"):
                continue
            if e["type"] == "relation":
                parts = [MultiLineString([xz(m["geometry"]) for m in e["members"] if m.get("role") == r and m.get("geometry")]) for r in ("outer", "inner")]
                outer, inner = (unary_union(list(polygonize(unary_union(p)))) if not p.is_empty else Polygon() for p in parts)
                poly = outer.difference(inner)
            else:
                pts = xz(e["geometry"])
                poly = Polygon(pts).buffer(0) if len(pts) > 3 else Polygon()
            for p in getattr(poly, "geoms", [poly]):
                if p.is_empty or p.area < 60 or not st.inside(p.centroid.x, p.centroid.y, 60):
                    continue
                q = p.representative_point()
                kind = {"reservoir": "reservoir", "pond": "pond"}.get(t.get("water"), "lake" if p.area > 4000 else "pond")
                lakes.append({"name": t.get("name", ""), "kind": kind, "level": round(ground(q.x, q.y), 2),
                              "rings": [[[round(x, 1), round(z, 1)] for x, z in r.coords[:-1]] for r in (p.exterior, *p.interiors)]})
        elif t.get("waterway") in ("river", "stream") and e["type"] == "way" and not t.get("tunnel"):
            pts = [p for p in xz(e["geometry"]) if st.inside(*p, 30)]
            if len(pts) > 1:
                streams.append({"name": t.get("name", ""), "kind": t["waterway"], "width": 7.0 if t["waterway"] == "river" else 2.2,
                                "line": [[round(x, 1), round(ground(x, z), 2), round(z, 1)] for x, z in pts],
                                "intermittent": t.get("intermittent") == "yes"})
    for e in json.loads(src.read_text(encoding="utf-8")):
        if e["tags"].get("waterway") != "waterfall" or e["type"] != "node":
            continue
        x, z = (float(v) for v in st.to_xz(e["lon"], e["lat"]))
        if not st.inside(x, z, 60) or not streams:
            continue
        # Sommet et pied lus sur le vrai ruisseau, 14 m de part et d'autre du point.
        def near(s):
            a = np.array(s["line"])
            return float(np.hypot(a[:, 0] - x, a[:, 2] - z).min())
        s = min(streams, key=near)
        if near(s) > 40:
            continue
        a = np.array(s["line"])
        d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(a[:, [0, 2]], axis=0).T))])
        k = d[np.argmin(np.hypot(a[:, 0] - x, a[:, 2] - z))]
        ends = []
        for o in (-14, 14):
            px, pz = float(np.interp(k + o, d, a[:, 0])), float(np.interp(k + o, d, a[:, 2]))
            ends.append([round(px, 1), round(ground(px, pz), 2), round(pz, 1)])
        if ends[0][1] - ends[1][1] > 3:
            falls.append({"name": e["tags"].get("name", ""), "top": ends[0], "bottom": ends[1], "width": max(4.0, s["width"] * 1.6)})
    (OUTPUT / sid / "water.json").write_text(json.dumps({"lakes": lakes, "streams": streams, "falls": falls}, ensure_ascii=False), encoding="utf-8")
    print(sid, len(lakes), "lacs", len(streams), "ruisseaux", falls)


main()