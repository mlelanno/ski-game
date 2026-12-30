"""Choisit les points à photographier avec audit_vues.tscn.

python audit_points.py defauts <dossier de l'export> <sortie.json> [n] [famille ou famille:nom ...]
    n exemples les plus nets de chaque couple famille + nom ; sans filtre, tout ce qui se voit.
python audit_points.py assemblages <dossier de l'export> <sortie.json>
    un échantillon de bâtiments entiers (par usage et par taille), de gares, de pylônes, de véhicules, de panneaux et d'eau.
"""
from __future__ import annotations

import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np

GROS = ("bât", "gare", "cabane", "deck", "depart", "tram", "roc", "siege", "cabine", "treillis", "clocher")


def defauts(dossier: Path, n: int, veut: list[str]) -> list[dict]:
    r = []
    for fam, l in json.loads((dossier / "defauts.json").read_text(encoding="utf-8"))["defauts"].items():
        g = defaultdict(list)
        for q in l:
            g[q["nom"]].append(q)
        for nom, x in sorted(g.items(), key=lambda t: -len(t[1])):
            if (veut and fam not in veut and f"{fam}:{nom}" not in veut) or (not veut and fam in ("traverse", "piste", "texte", "foret")):
                continue
            pris: list[dict] = []
            for q in sorted(x, key=lambda q: -abs(q["mesure"])):
                if all(abs(q["x"] - p["x"]) + abs(q["z"] - p["z"]) > 15 for p in pris):
                    pris.append(q)
                if len(pris) == n:
                    break
            r += [{"nom": f"{fam} {nom} {q['mesure']}", "x": q["x"], "y": q["y"], "z": q["z"], "r": 16 if any(k in nom for k in GROS) else 7} for q in pris]
    return r


def assemblages(dossier: Path) -> list[dict]:
    doc = json.loads((dossier / "monde.json").read_text(encoding="utf-8"))
    P = np.memmap(dossier / "exemplaires.bin", np.float32, "r").reshape(-1, 16)
    sol = {}
    par = defaultdict(list)
    for lot in doc["lots"]:
        if lot["systeme"] in ("remontees", "decor", "village", "activites") and lot["visible"]:
            nom = doc["maillages"][lot["maillage"]]["nom"]
            par[nom] += [tuple(map(float, P[k, [3, 7, 11]])) for k in range(lot["debut"], min(lot["debut"] + lot["nombre"], lot["debut"] + 40))]
            if lot["systeme"] == "village":
                for k in range(lot["debut"], lot["debut"] + lot["nombre"]):
                    sol[round(float(P[k, 12])), round(float(P[k, 13]))] = float(P[k, 7])
    r = []
    usages = defaultdict(list)
    for b in doc["batiments"]:
        usages[int(b[6])].append(b)
    cles = np.array(list(sol) or [(0, 0)], float)
    for usage, l in sorted(usages.items()):
        l.sort(key=lambda b: b[2] * b[3])
        for j in sorted({int(q * (len(l) - 1)) for q in (0.02, 0.3, 0.6, 0.85, 0.99)}):
            b = l[j]
            i = int(np.hypot(*(cles - b[:2]).T).argmin())
            r.append({"nom": f"bâtiment {usage}, {b[2]:.0f} x {b[3]:.0f} x {b[5]:.0f} m", "x": b[0], "y": sol.get(tuple(map(round, cles[i])), 0) + b[5] * 0.4, "z": b[1], "r": max(b[2], b[3]) * 0.9 + b[5] + 5})
    for nom, l in sorted(par.items()):
        if nom.startswith(("gare_", "fut_", "tete_", "portail", "pile", "panneau", "plan_pistes", "depart", "croix", "abri", "deck", "poteau_lieu", "clocher", "loco", "wagon", "voie", "retour", "tapis", "pont", "podium")):
            for k in {0, len(l) // 2}:
                x, y, z = l[k]
                r.append({"nom": nom, "x": x, "y": y + (4 if nom.startswith("gare_") else 1), "z": z, "r": 24 if nom.startswith(("gare_", "fut_", "portail", "pile", "clocher")) else 9})
    vus = set()
    for l in doc["lignes"]:
        if l["type"] in vus or l["nombre"] == 0:
            continue
        vus.add(l["type"])
        for f in (0.02, 0.45):
            x, y, z = map(float, P[l["debut"] + int(f * l["nombre"]), [3, 7, 11]])
            r.append({"nom": f"véhicule {l['type']}", "x": x, "y": y, "z": z, "r": 14})
    return r


if __name__ == "__main__":
    mode, dossier, sortie, *reste = sys.argv[1:]
    r = assemblages(Path(dossier)) if mode == "assemblages" else defauts(Path(dossier), int(reste[0]) if reste else 2, reste[1:])
    Path(sortie).write_text(json.dumps(r, ensure_ascii=False), encoding="utf-8")
    print(len(r), "points")