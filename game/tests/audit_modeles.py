"""Contrôle géométrique de tous les modèles .glb, nœud par nœud, à leur étirement usuel.

Usage : python audit_modeles.py <dossier de sortie> [motif de nom]
Écrit modeles.json et modeles.md. Les pièces étirables sont contrôlées à trois tailles (0,6 ; 1 ; 2,2 fois
l'usage courant) : un défaut qui n'apparaît qu'à une taille est signalé avec elle.
"""
from __future__ import annotations

import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

import audit_geo as geo

MATIERES = ["fixe", "teinte A", "teinte B", "vitre", "neige", "lampe", "façade", "pierre", "madriers", "bardage", "tôle", "lauze",
            "galva", "gomme", "bois x", "bois y", "bois z", "peint", "toile", "acier"]


def controler(p: dict, famille: str, t: np.ndarray, detail: bool) -> dict:
    etirable = famille in ("bati", "remontees", "objets", "faune")
    if etirable:
        v = p["v"] * t + np.c_[p["uv"], p["uv2"][:, 0]]
        mat = np.rint(p["uv2"][:, 1]).astype(int)
    else:
        v = p["v"] @ p["matrice"][:3, :3].T + p["matrice"][:3, 3]
        mat = np.zeros(len(v), int)
    f = p["f"]
    tri = v[f]
    croix = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    aire = np.linalg.norm(croix, axis=1) / 2
    r = {"triangles": len(f), "bas": v[:, 1].min(), "taille": np.ptp(v, axis=0).round(3).tolist(), "aire": aire.sum()}
    r["non_finis"] = int((~np.isfinite(v)).sum())
    r["degeneres"] = int((aire < 1e-8).sum())
    r["normales_nulles"] = int((np.linalg.norm(p["n"], axis=1) < 0.5).sum())
    if etirable and p["uv2"][:, 1].max() > 0:
        r["matiere_inconnue"] = int(((mat < 0) | (mat >= len(MATIERES))).sum())
    lab = geo.morceaux(v, f)
    r["morceaux"] = int(lab.max() + 1)

    # Sens des faces : normale enregistrée contre orientation du triangle, et volume des morceaux fermés.
    ok = aire > 1e-7
    accord = (croix * p["n"][f].mean(1)).sum(1)
    r["contre_normale"] = float(aire[ok & (accord < 0)].sum() / max(aire.sum(), 1e-9))
    _, w = np.unique(np.rint(v / 1e-3).astype(np.int64), axis=0, return_inverse=True)
    w = w.ravel()[f]
    ar = np.concatenate([w[:, [0, 1]], w[:, [1, 2]], w[:, [2, 0]]])
    ar_lab = np.tile(lab, 3)
    libre = ar[:, 0] != ar[:, 1]
    cle, inv, nb = np.unique(np.sort(ar, 1), axis=0, return_inverse=True, return_counts=True)
    seule = (nb[inv.ravel()] == 1) & libre
    ouvert = np.bincount(ar_lab[seule], minlength=r["morceaux"])
    sens = np.where(ar[:, 0] < ar[:, 1], 1, -1)
    faux = np.abs(np.bincount(inv.ravel(), sens)) > 1.5   # arête parcourue deux fois dans le même sens : une face retournée
    r["aretes_retournees"] = int((faux & (nb == 2)).sum())
    ferme = ouvert == 0
    vol = np.zeros(r["morceaux"])
    np.add.at(vol, lab, (tri[:, 0] * np.cross(tri[:, 1], tri[:, 2])).sum(1) / 6)
    r["morceaux_ouverts"] = int((~ferme).sum())
    r["morceaux_retournes"] = int((ferme & (vol < -1e-6)).sum())
    r["morceaux_fermes"] = int((ferme & (np.abs(vol) > 1e-6)).sum())

    # Morceaux détachés : 3 cm de jour au moins avec tout le reste.
    pas = max(0.02, min(0.05, float(np.sqrt(aire.sum() / 60000))))
    pts, qui = geo.semer(tri, pas)
    g = geo.grappes(pts, lab[qui], r["morceaux"], pas)
    gr = g[lab[qui]]
    ids, nb = np.unique(gr, return_counts=True)
    r["detaches"] = []
    if len(ids) > 1:
        gros = ids[np.argmax(nb)]
        r["grappes"] = len(ids)
        for i in ids[np.argsort(-nb)][1:25]:   # au-delà, c'est du feuillage : seul le nombre compte
            ici = pts[gr == i]
            jour = cKDTree(pts[gr != i]).query(ici)[0].min()
            if jour > 0.025:
                m = np.isin(lab, np.flatnonzero(g == i))
                r["detaches"].append({"jour": round(float(jour), 3), "taille": np.ptp(ici, axis=0).round(2).tolist(),
                                      "centre": ici.mean(0).round(2).tolist(), "triangles": int(m.sum()),
                                      "matiere": MATIERES[int(np.bincount(mat[f[m]].ravel()).argmax())]})
    if detail:   # faces superposées : même plan, même sens, couleurs ou matières différentes
        ca = p["col"][f].mean(1)
        ma = mat[f][:, 0]
        paires = [(i, j, s) for i, j, s in geo.plans_confondus(tri) if np.abs(ca[i] - ca[j]).max() > 0.02 or ma[i] != ma[j]]
        r["scintille"] = round(float(sum(s for *_, s in paires)), 4)
        if paires:
            i, j, _ = max(paires, key=lambda q: q[2])
            r["scintille_ou"] = {"centre": tri[i].mean(0).round(2).tolist(), "matieres": [MATIERES[ma[i] % len(MATIERES)], MATIERES[ma[j] % len(MATIERES)]]}
    return r


def main() -> None:
    sortie = Path(sys.argv[1])
    sortie.mkdir(parents=True, exist_ok=True)
    motif = sys.argv[2] if len(sys.argv) > 2 else ""
    fichiers = sorted((geo.JEU / "assets" / "models").rglob("*.glb"))
    tout = {}
    for chemin in fichiers:
        famille = chemin.parent.name
        for p in geo.lire_glb(chemin):
            nom = f"{famille}/{p['nom'] if chemin.stem == 'modules' else chemin.stem + ':' + p['nom']}"
            if motif not in nom:
                continue
            t = geo.taille(p["nom"])
            r = controler(p, famille, t, True)
            if (t != 1).any():
                for k in (0.6, 2.2):
                    a = controler(p, famille, np.where(t != 1, t * k, 1.0), False)
                    if len(a["detaches"]) > len(r["detaches"]):
                        r["detaches"] = [d | {"etirement": k} for d in a["detaches"]]
            tout[nom] = r
    (sortie / "modeles.json").write_text(json.dumps(tout, ensure_ascii=False, indent=1), encoding="utf-8")

    fam = defaultdict(list)
    for n, r in tout.items():
        fam[n.split("/")[0]].append((n, r))
    l = [f"# Modèles : {len(tout)} contrôlés sur {len(tout)}, {len(fichiers)} fichiers", ""]
    titres = [("detaches", "morceaux détachés"), ("morceaux_retournes", "morceaux fermés retournés"), ("aretes_retournees", "faces voisines de sens opposé"),
              ("scintille", "faces superposées (m²)"), ("degeneres", "triangles dégénérés"), ("normales_nulles", "normales nulles"),
              ("contre_normale", "part de faces contre leur normale"), ("non_finis", "valeurs non finies"), ("matiere_inconnue", "matière inconnue")]
    seuil = {"scintille": 0.002, "contre_normale": 0.01}
    for nom, liste in fam.items():
        l += [f"## {nom} : {len(liste)}", ""]
        for cle, titre in titres:
            q = [(n, r[cle]) for n, r in liste if (len(r[cle]) if isinstance(r.get(cle), list) else r.get(cle, 0)) > seuil.get(cle, 0)]
            if q:
                l.append(f"- {titre} : {len(q)} modèles. " + ", ".join(
                    f"{n.split('/')[1]} ({len(x) if isinstance(x, list) else (round(x, 3))})" for n, x in q[:60]))
        l.append("")
    (sortie / "modeles.md").write_text("\n".join(l), encoding="utf-8")
    print("\n".join(l))


if __name__ == "__main__":
    main()
