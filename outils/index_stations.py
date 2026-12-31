"""Résumé des stations pour le menu et la carte du monde : game/data/monde/stations.json et apercu_<id>.bin.

Lire trente fiches de 400 Ko au lancement prendrait une seconde ; ce résumé tient en quelques dizaines de Ko.
Chaque entrée retient la taille de la fiche : si elle a changé depuis, le jeu relit la fiche elle-même.
Relancer après toute station ajoutée ou refaite : python outils/index_stations.py
"""
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from pipeline.formats import lire  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "game" / "data"
OUT = DATA / "monde"
SKYLINE = 72                       # comme PlanData.SKYLINE
APERCU = (560, 320)
COULEURS = {"verte": "#2c9a5b", "bleue": "#1f63c6", "rouge": "#d8322a", "noire": "#1a1c26", "itineraire": "#e08a1e"}
GARDE = ("id", "name", "short_name", "country", "region", "tagline", "order", "lat", "lon", "continent", "official",
         "relief_source", "relief_sources", "credits")


def chiffres(d):
    f = {"named": 0, "km": 0.0, "lifts": len(d["lifts"]), "top": 0.0, "low": 1e9, "colors": {}}
    for p in d["pistes"]:
        niveau = "inconnue" if p.get("difficulty_unknown") else p["difficulty"]
        if niveau != "liaison":
            f["km"] += p["length_m"] / 1000
        if p["tracked"]:
            f["named"] += 1
            f["colors"][niveau] = f["colors"].get(niveau, 0) + 1
    for l in d["lifts"]:
        f["top"], f["low"] = max(f["top"], l["top_m"]), min(f["low"], l["bottom_m"])
    f["km"] = round(f["km"], 1)
    return f


def silhouette(d, dossier):
    h = np.frombuffer(lire(dossier / "height.bin"), np.float32).reshape(int(d["rows"]), int(d["cols"]))
    c = h.shape[1]
    return [round(float(h[::10, k * c // SKYLINE:(k + 1) * c // SKYLINE:4].max()), 1) for k in range(SKYLINE)]


def apercu(d, dossier):
    """Le plan peint de la station avec ses vraies pistes, cadré sur les remontées."""
    im = Image.open(dossier / "map.jpg").convert("RGB")
    w, h = d["size"]
    kx, ky = im.width / w, im.height / h
    lignes = [([(q[0], q[-1]) for q in l], p) for p in d["pistes"] for l in p["lines"] if len(l) > 1]
    pts = np.array([q for l, _ in lignes for q in l] + [(q[0], q[-1]) for l in d["lifts"] for q in l["points"]], float)
    lo, hi = pts.min(0), pts.max(0)
    c, t = (lo + hi) / 2, (hi - lo) * 1.12
    r = APERCU[0] / APERCU[1]
    t = np.array([max(t[0], t[1] * r), max(t[1], t[0] / r)])
    t *= min(1.0, w / t[0], h / t[1])                     # reste dans la carte
    c = np.clip(c, -np.array([w, h]) / 2 + t / 2, np.array([w, h]) / 2 - t / 2)
    a = ((c[0] - t[0] / 2 + w / 2) * kx, (c[1] - t[1] / 2 + h / 2) * ky)
    im = im.crop((int(a[0]), int(a[1]), int(a[0] + t[0] * kx), int(a[1] + t[1] * ky))).resize((APERCU[0] * 2, APERCU[1] * 2), Image.LANCZOS)
    dr = ImageDraw.Draw(im)
    k = im.width / t[0]
    pose = lambda q: ((q[0] - c[0] + t[0] / 2) * k, (q[1] - c[1] + t[1] / 2) * k)
    for l in d["lifts"]:
        dr.line([pose((q[0], q[-1])) for q in l["points"]], fill="#1c2547", width=2)
    for l, p in lignes:
        if p["difficulty"] in COULEURS and not p.get("difficulty_unknown"):
            dr.line([pose(q) for q in l], fill=COULEURS[p["difficulty"]], width=5, joint="curve")
    b = io.BytesIO()
    im.resize(APERCU, Image.LANCZOS).save(b, "WEBP", quality=76, method=6)
    return b.getvalue()


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    index = {}
    for dossier in sorted((DATA / "stations").iterdir()):
        fiche = dossier / "station.json"
        if not fiche.exists() or not (dossier / "height.bin").exists():
            continue
        d = json.loads(fiche.read_text(encoding="utf-8"))
        r = {k: d[k] for k in GARDE if k in d}
        source = ROOT / "stations" / (d["id"] + ".json")
        if "continent" not in r and source.exists():
            r.update({k: v for k, v in json.loads(source.read_text(encoding="utf-8")).items() if k == "continent"})
        r["taille"] = fiche.stat().st_size
        r["facts"] = chiffres(d)
        r["skyline"] = silhouette(d, dossier)
        if (dossier / "map.jpg").exists():
            (OUT / ("apercu_%s.bin" % d["id"])).write_bytes(apercu(d, dossier))
        index[d["id"]] = r
    (OUT / "stations.json").write_text(json.dumps(index, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print("%d stations, %.0f Ko, aperçus %.0f Ko" % (len(index), (OUT / "stations.json").stat().st_size / 1e3,
          sum(f.stat().st_size for f in OUT.glob("apercu_*.bin")) / 1e3))
