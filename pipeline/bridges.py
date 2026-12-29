"""Ponts skiables indiqués par OSM -> game/data/stations/<id>/bridges.json.

python -m pipeline.bridges

Seules les voies `piste:type` de descente ou de liaison portant `bridge` sont gardées.
OSM ne donne ni la hauteur ni la forme : le tablier relie les deux rives du relief réel.
"""
from __future__ import annotations

import json

from .config import CACHE, OUTPUT, STATIONS, Station

PAR_DEFAUT = 6.0  # m, largeur estimée quand aucune piste nommée ne la donne
MAXI = 9.0


def ponts(st: Station) -> list[dict]:
    brut = json.loads((CACHE / st.id / "osm_brut.json").read_text(encoding="utf-8"))
    doc = json.loads((OUTPUT / st.id / "station.json").read_text(encoding="utf-8"))
    largeur = {o: p["width_m"] for p in doc["pistes"] for o in p.get("osm", []) if p.get("width_m")}
    vus, sortie = set(), []
    for e in brut:
        t = e.get("tags", {})
        if e["type"] != "way" or e["id"] in vus or t.get("bridge") in (None, "no"):
            continue
        if not {"downhill", "connection"} & set(t.get("piste:type", "").split(";")):
            continue
        vus.add(e["id"])
        pts = [st.to_xz(g["lon"], g["lat"]) for g in e["geometry"] if g]
        if not all(st.inside(x, z, 20) for x, z in pts):
            continue
        sortie.append({"osm": e["id"], "name": t.get("piste:name", t.get("name", "")),
                       "width_m": round(min(largeur.get(e["id"], PAR_DEFAUT), MAXI), 1),
                       "line": [[round(float(x), 1), round(float(z), 1)] for x, z in pts]})
    return sortie


def main() -> None:
    for f in sorted(STATIONS.glob("*.json")):
        st = Station(json.loads(f.read_text(encoding="utf-8")))
        liste = ponts(st)
        if liste:
            texte = json.dumps({"source": "OpenStreetMap (ODbL)", "bridges": liste}, ensure_ascii=False, indent=1)
            (OUTPUT / st.id / "bridges.json").write_text(texte + "\n", encoding="utf-8", newline="\n")
        print(st.id, len(liste))


if __name__ == "__main__":
    main()
