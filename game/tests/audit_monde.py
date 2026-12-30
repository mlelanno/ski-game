"""Contrôle de tous les exemplaires d'une station, d'après l'export de audit_export.gd.

Usage : python audit_monde.py <dossier de l'export> [dossier de l'export ...]
Écrit defauts.json dans chaque dossier et un résumé à l'écran. Familles :
  volant      groupe de morceaux qui ne touche ni le sol ni rien de relié au sol
  deborde     volet, fenêtre ou balcon dont un bord n'a pas de mur derrière lui
  pied        objet posé dont une partie du pied reste en l'air (mètres de jour)
  enfoui      objet posé dont presque rien ne dépasse ; porte ou fenêtre sous la neige
  terrain     le sol entre dans l'objet, au-dessus de son plancher
  croise      deux objets distincts dont les surfaces se coupent
  piste       objet à hauteur de skieur à plus d'un mètre dans une piste
  traverse    surface visible à hauteur de skieur qu'aucun volume n'arrête
  invisible   volume qui arrête le skieur sans rien de visible
  vehicule    siège, cabine ou wagon qui passe dans le sol ou dans un objet
  cable       extrémité de câble libre, câble dans le sol
  texte       inscription détachée de son support
  foret       arbre ou rocher dans un bâtiment, sur une piste, dans un autre
"""
from __future__ import annotations

import gc
import json
import sys
import time
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from numba import njit
from scipy.spatial import cKDTree

import audit_geo as geo

GRAIN = 0.06, 0.10          # maille (m) ; la seconde pour les stations de plus de 1,5 km² de surfaces
AIRE_MAX = 4000.0           # m² de surface traités d'un coup
BAS, HAUT = 0.35, 1.6      # hauteur de skieur au-dessus du sol
FENTES = ("fen", "baie", "porte", "hall", "vitrine")
PORTES = ("fen", "baie", "porte", "balcon", "loggia", "vitrine", "hall")   # pièces plaquées sur un mur
MURS = ("corps", "socle", "grange", "raccard", "pignon", "pointe", "madrier")
SUSPENDUS = ("corde", "poignee", "voie", "tete_")
SUPPORTS = ("deck", "podium")      # on pose normalement des choses dessus


@njit(cache=True)
def _dans(p, v, cases, debut, marge, taille, ox, oz, nx, nz):
    """Vrai pour chaque point (x, y, z) pris dans un volume élargi de `marge`."""
    r = np.zeros(len(p), np.bool_)
    for i in range(len(p)):
        a, b = int((p[i, 0] - ox) / taille), int((p[i, 2] - oz) / taille)
        if a < 0 or b < 0 or a >= nx or b >= nz:
            continue
        for k in range(debut[a * nz + b], debut[a * nz + b + 1]):
            s = v[cases[k]]
            if s[6] < p[i, 1] - 0.3 or s[5] > p[i, 1] + 0.3:
                continue
            dx, dz = p[i, 0] - s[0], p[i, 2] - s[1]
            if s[3] == 0:
                if dx * dx + dz * dz < (s[2] / 2 + marge) ** 2:
                    r[i] = True
                    break
            else:
                c, w = np.cos(s[4]), np.sin(s[4])
                if abs(dx * c + dz * w) < s[2] / 2 + marge and abs(-dx * w + dz * c) < s[3] / 2 + marge:
                    r[i] = True
                    break
    return r


class Volumes:
    TAILLE = 16.0

    def __init__(self, v: np.ndarray, demi: np.ndarray) -> None:
        self.v, self.o = v, -demi - 50
        self.nx, self.nz = (int(2 * (d + 50) / self.TAILLE) + 2 for d in demi)
        par = defaultdict(list)
        for i, s in enumerate(v):
            r = (np.hypot(s[2], s[3]) / 2 if s[3] else s[2] / 2) + 0.6
            for a in range(int((s[0] - r - self.o[0]) // self.TAILLE), int((s[0] + r - self.o[0]) // self.TAILLE) + 1):
                for b in range(int((s[1] - r - self.o[1]) // self.TAILLE), int((s[1] + r - self.o[1]) // self.TAILLE) + 1):
                    par[a * self.nz + b].append(i)
        n = np.zeros(self.nx * self.nz + 1, np.int64)
        for k, x in par.items():
            if 0 <= k < len(n) - 1:
                n[k + 1] = len(x)
        self.debut = np.cumsum(n)
        self.cases = np.array([i for k in sorted(par) if 0 <= k < len(n) - 1 for i in par[k]] or [0], np.int64)

    def dans(self, p: np.ndarray, marge: float) -> np.ndarray:
        if len(self.v) == 0:
            return np.zeros(len(p), bool)
        return _dans(p, self.v, self.cases, self.debut, marge, self.TAILLE, self.o[0], self.o[1], self.nx, self.nz)


class Station:
    def __init__(self, dossier: Path) -> None:
        self.dossier = dossier
        self.doc = json.loads((dossier / "monde.json").read_text(encoding="utf-8"))
        self.nom = self.doc["station"]
        self.t = geo.Terrain(self.nom)
        self.poses = np.memmap(dossier / "exemplaires.bin", np.float32, "r").reshape(-1, 16)   # lu à la demande
        self.brut = np.memmap(dossier / "maillages.bin", np.uint8, "r")
        self.formes: dict[int, tuple] = {}
        self.defauts: dict[str, list] = defaultdict(list)
        self.compte = Counter()
        self.cibles: dict[str, list] = defaultdict(list)   # pour audit_skieur.gd

    def forme(self, i: int) -> tuple:
        """Ancres, écarts, matières, triangles, morceau de chaque triangle."""
        if i not in self.formes:
            m = self.doc["maillages"][i]
            d = m["debut"]
            s = np.frombuffer(self.brut, np.float32, m["sommets"] * 7, d).reshape(-1, 7).astype(float)
            f = np.frombuffer(self.brut, np.int32, m["indices"], d + m["sommets"] * 28).reshape(-1, 3).astype(int)
            v = s[:, :3]
            etire = v * geo.taille(m["nom"]) + s[:, 3:6]
            self.formes[i] = (v, s[:, 3:6], np.rint(s[:, 6]).astype(int), f, geo.morceaux(etire, f) if len(f) else np.zeros(0, int))
        return self.formes[i]

    def nom_de(self, i: int) -> str:
        return self.doc["maillages"][i]["nom"]

    def monde(self, i: int, p: np.ndarray, shader: str) -> np.ndarray:
        """Sommets dans le monde, avec le même calcul que le shader."""
        v, e, *_ = self.forme(i)
        b, o = p[:12].reshape(3, 4)[:, :3], p[[3, 7, 11]]
        w = v @ b.T + o
        if shader in ("bati", "vehicules"):
            w = w + e @ (b / np.maximum(np.linalg.norm(b, axis=0), 1e-9)).T
        return w

    def signale(self, famille: str, nom: str, ou, mesure: float, note: str = "") -> None:
        self.defauts[famille].append({"nom": nom, "x": round(float(ou[0]), 1), "y": round(float(ou[1]), 1), "z": round(float(ou[2]), 1),
                                      "mesure": round(float(mesure), 2), **({"note": note} if note else {})})

    # -------------------------------------------------------------- objets posés

    def pieces(self) -> list[dict]:
        r = []
        for lot in self.doc["lots"]:
            if lot["systeme"].startswith("foret") or lot["systeme"] == "eau" or lot["shader"] == "cable" or not lot["visible"]:
                continue
            m = lot["maillage"]
            if len(self.forme(m)[3]) == 0 or self.nom_de(m).startswith("QuadMesh"):   # fumées
                continue
            for k in range(lot["debut"], lot["debut"] + lot["nombre"]):
                p = self.poses[k].astype(float)
                w = self.monde(m, p, lot["shader"]).astype(np.float32)
                if np.ptp(w, axis=0).max() < 1e-3 or np.ptp(w, axis=0).max() > 3000:
                    continue
                cle = ("v", round(p[12], 1), round(p[13], 1)) if lot["systeme"] == "village" and lot["shader"] == "bati" else ("o", k)
                r.append({"nom": self.nom_de(m), "m": m, "k": k, "lot": lot, "bas": w.min(0), "haut": w.max(0), "objet": cle,
                          "aire": self.aire(m, w), "systeme": lot["systeme"]})
        return r

    def pose(self, i: int) -> np.ndarray:
        return self.poses[self.pcs[i]["k"]].astype(float)

    def sommets(self, p: dict) -> np.ndarray:
        return self.monde(p["m"], self.poses[p["k"]].astype(float), p["lot"]["shader"])

    def prepare(self) -> None:
        """Pièces posées et tuiles à contrôler, dans un ordre identique d'un processus à l'autre."""
        pcs = self.pieces()
        self.pcs = pcs
        self.compte["pièces posées"] = len(pcs)
        par = defaultdict(list)
        for i, p in enumerate(pcs):
            par[p["objet"]].append(i)
        self.compte["objets posés"] = len(par)
        liste = list(par.values())
        bas = np.array([np.min([pcs[i]["bas"] for i in q], 0) for q in liste]) - 0.1
        haut = np.array([np.max([pcs[i]["haut"] for i in q], 0) for q in liste]) + 0.1
        # Objets dont les boîtes se touchent : traités ensemble.
        p = np.arange(len(liste))

        def racine(i):
            while p[i] != i:
                p[i] = p[p[i]]
                i = p[i]
            return i
        grille = defaultdict(list)
        for i in range(len(liste)):
            for a in range(int(bas[i, 0] // 32), int(haut[i, 0] // 32) + 1):
                for b in range(int(bas[i, 2] // 32), int(haut[i, 2] // 32) + 1):
                    for j in grille[a, b]:
                        if (bas[i] < haut[j]).all() and (bas[j] < haut[i]).all():
                            x, y = racine(i), racine(j)
                            if x != y:
                                p[x] = y
                    grille[a, b].append(i)
        # Cases de 8 m à moins de 16 m d'un câble ou d'une inscription : seules utiles à lignes() et textes().
        self.utile = np.zeros((2 * self.t.demi // 8 + 1).astype(int), bool)
        for x in [np.array(l["cable"], float)[:, [0, 2]] for l in self.doc["lignes"]] + [np.array([[t["pose"][3], t["pose"][11]]]) for t in self.doc["textes"]]:
            n = max(1, int(np.hypot(*np.diff(x, axis=0).T).max() // 4)) if len(x) > 1 else 1
            u = np.linspace(0, len(x) - 1, (len(x) - 1) * n + 1)
            c = ((np.stack([np.interp(u, range(len(x)), x[:, k]) for k in (0, 1)], 1) + self.t.demi) // 8).astype(int)
            for i in range(-2, 3):
                for j in range(-2, 3):
                    self.utile[tuple((c + (i, j)).clip(0, np.array(self.utile.shape) - 1).T)] = True
        aire = np.array([p["aire"] for p in pcs])
        self.maille = GRAIN[int(aire.sum() > 1.5e6)]
        lots = defaultdict(list)
        for i in range(len(liste)):
            lots[racine(i)].append(i)
        self.tuile = []
        centre, aires = (bas + haut) / 2, np.array([aire[q].sum() for q in liste])
        for l in lots.values():
            for coeur in self.tuiles(l, centre, aires):
                autour = []
                if len(coeur) < len(l):
                    b, h, dedans = bas[coeur].min(0), haut[coeur].max(0), set(coeur)
                    for o in l:
                        if o not in dedans and (bas[o] < h).all() and (haut[o] > b).all() and ((bas[o] < haut[coeur]).all(1) & (haut[o] > bas[coeur]).all(1)).any():
                            autour += liste[o]
                self.tuile.append(([i for o in coeur for i in liste[o]], autour, len(coeur)))

    def travaille(self, k: int) -> tuple:
        """Contrôle une tuile ; rend ses défauts et ses points à hauteur de skieur."""
        q, autour, n = self.tuile[k]
        for essai in range(20):   # la mémoire est partagée avec les autres : on attend qu'elle se libère
            self.defauts = defaultdict(list)
            try:
                self.groupe(q + autour, set(q))
                return n, dict(self.defauts), self.reste
            except MemoryError:
                gc.collect()
                time.sleep(15)
        raise MemoryError

    def objets(self) -> None:
        self.prepare()
        murs, gros, faits, vu, defauts = [], [], 0, time.time(), defaultdict(list)
        for k in range(len(self.tuile)):
            n, d, reste = self.travaille(k)
            for f, l in d.items():
                defauts[f] += l
            for genre, x in reste:
                (murs if genre == "m" else gros).append(x)
            faits += n
            if time.time() - vu > 60:
                vu = time.time()
                print(f"  {faits} objets sur {self.compte['objets posés']}", flush=True)
        self.defauts = defauts
        self.murs = np.concatenate(murs) if murs else np.zeros((0, 4))
        self.solide = np.concatenate(gros) if gros else np.zeros((0, 4))

    def aire(self, m: int, w: np.ndarray) -> float:
        t = w[self.forme(m)[3]]
        a, b = (t[:, 1] - t[:, 0]).T, (t[:, 2] - t[:, 0]).T
        return float(np.sqrt((a[1] * b[2] - a[2] * b[1]) ** 2 + (a[2] * b[0] - a[0] * b[2]) ** 2 + (a[0] * b[1] - a[1] * b[0]) ** 2).sum() / 2)

    def tuiles(self, l: list[int], c: np.ndarray, aire: np.ndarray) -> list[list[int]]:
        """Coupe un amas trop grand en deux, autant de fois qu'il faut."""
        if len(l) < 2 or aire[l].sum() < AIRE_MAX:
            return [l]
        k = 0 if np.ptp(c[l, 0]) > np.ptp(c[l, 2]) else 2
        l = sorted(l, key=lambda o: c[o, k])
        return self.tuiles(l[:len(l) // 2], c, aire) + self.tuiles(l[len(l) // 2:], c, aire)

    def groupe(self, q: list[int], coeur: set[int]) -> None:
        """Contrôle les pièces de `coeur` ; les autres de `q` ne sont là que comme voisines."""
        pcs = self.pcs
        tri, qui, mor, n = [], [], [], 0
        bas = np.min([pcs[i]["bas"] for i in coeur], 0) - 0.5
        haut = np.max([pcs[i]["haut"] for i in coeur], 0) + 0.5
        voisins = []                       # morceaux des voisins : supposés tenus, contrôlés dans leur propre tuile
        for i in q:
            f, lab = self.forme(pcs[i]["m"])[3:5]
            c = self.sommets(pcs[i])[f]
            k = lab + n
            n += lab.max() + 1
            if i not in coeur:             # seulement ce qui touche la tuile
                pres = (c.min(1) < haut).all(1) & (c.max(1) > bas).all(1)
                c, k = c[pres], k[pres]
                voisins.append(np.unique(k))
            tri.append(c)
            qui.append(np.full(len(c), i))
            mor.append(k)
        tri, qui, mor = np.concatenate(tri), np.concatenate(qui), np.concatenate(mor)
        # Un très grand bâtiment est mesuré un peu moins fin : la mémoire reste sous 1,5 Go.
        self.grain = max(self.maille, min(0.12, (sum(pcs[i]["aire"] for i in coeur) / 1.2e6) ** 0.5))
        pts, t = geo.semer(tri, self.grain)
        piece, lab = qui[t], mor[t]
        dy = pts[:, 1] - self.t.sol(pts[:, 0], pts[:, 2])

        g = geo.grappes(pts, lab, n, self.grain)[lab]
        ids, inv = np.unique(g, return_inverse=True)
        mini = np.full(len(ids), 1e9)
        np.minimum.at(mini, inv, dy)
        if voisins:
            mini[np.unique(inv[np.isin(lab, np.concatenate(voisins))])] = 0.0
        volants = np.flatnonzero(mini > 0.05)
        if len(volants):
            tenu = pts[mini[inv] <= 0.05]
            arbre = cKDTree(tenu) if len(tenu) else None
            for k in volants:
                s = inv == k
                ici = pts[s]
                jour = float(arbre.query(ici[:: max(1, len(ici) // 4000)])[0].min()) if arbre else 99.0
                if piece[s][0] not in coeur:
                    continue
                noms = Counter(pcs[i]["nom"] for i in piece[s])
                self.signale("volant", noms.most_common(1)[0][0], ici.mean(0), min(jour, mini[k]),
                             f"sol à {mini[k]:.2f} m, taille {np.round(np.ptp(ici, axis=0), 1).tolist()}, {len(set(piece[s]))} pièces")

        objets = {o: j for j, o in enumerate(dict.fromkeys(pcs[i]["objet"] for i in q))}
        if len(objets) > 1:
            rep = {o: next(i for i in q if pcs[i]["objet"] == o) for o in objets}
            inverse = list(objets)
            num = np.zeros(len(pcs), int)
            for i in q:
                num[i] = objets[pcs[i]["objet"]]
            touche = geo.rencontres(pts, num[piece], max(0.08, self.grain))
            paires = defaultdict(list)
            for a, b, x, y, z in touche:
                paires[int(a), int(b)].append((x, y, z))
            for (a, b), l in paires.items():
                if min(rep[inverse[a]], rep[inverse[b]]) not in coeur:
                    continue
                l = np.array(l)
                noms = sorted((pcs[rep[inverse[a]]]["nom"] if inverse[a][0] == "o" else "bâtiment", pcs[rep[inverse[b]]]["nom"] if inverse[b][0] == "o" else "bâtiment"))
                ens = " ".join(noms)
                oa, ob = self.pose(rep[inverse[a]]), self.pose(rep[inverse[b]])
                assemble = inverse[a][0] == inverse[b][0] == "o" and np.hypot(oa[3] - ob[3], oa[11] - ob[11]) < 0.15
                pareils = noms[0] == noms[1] and noms[0] in ("filet", "barriere") or noms[0].startswith("panneau_") and noms[1].startswith("signe_")
                pose = pareils or any(k in ens for k in SUPPORTS) and "bâtiment" not in ens or ens.count("tapis") == 2 or ens.count("voie") == 2
                if len(l) >= 6 and not assemble and not pose:
                    self.signale("croise", " + ".join(noms), l.mean(0), len(l) * 0.08)

        murs = np.isin(piece, [i for i in q if any(k in pcs[i]["nom"] for k in MURS)])
        murs = cKDTree(pts[murs]) if murs.any() else None
        tout = None
        # Pièce par pièce : pied, enfouissement, terrain, hauteur de skieur.
        ordre = np.argsort(piece, kind="stable")
        bornes = np.searchsorted(piece[ordre], q := sorted(q))
        self.reste = []
        for i, a, b in zip(q, bornes, [*bornes[1:], len(ordre)]):
            if i not in coeur:
                continue
            s = ordre[a:b]
            y, xyz, p = dy[s], pts[s], pcs[i]
            nom, m16 = p["nom"], self.pose(i)
            o = m16[[3, 7, 11]]
            if any(k in nom for k in FENTES):
                sous = float((y < -0.05).mean())
                if sous > 0.35:
                    self.signale("enfoui", nom, o, sous, "part sous la neige")
            elif p["systeme"] != "village" and y.max() < 0.15 and nom not in ("voie",):
                self.signale("enfoui", nom, xyz.mean(0), y.max(), "point le plus haut")
            if murs and p["systeme"] == "village" and any(k in nom for k in PORTES):
                b = m16[:12].reshape(3, 4)[:, :3]
                ax = b[:, 0] / np.linalg.norm(b[:, 0])
                u = (xyz - o) @ ax
                for bord in (u < u.min() + 0.12, u > u.max() - 0.12):
                    d = murs.query(xyz[bord][:: max(1, bord.sum() // 60)])[0].min()
                    if d > 0.3:
                        self.signale("deborde", nom, xyz[bord].mean(0), d, "bord sans mur derrière")
                        break
            pied = xyz[:, 1] < xyz[:, 1].min() + 0.08
            pose = p["systeme"] in ("remontees", "decor") and not nom.startswith(SUSPENDUS) or nom.startswith(("socle", "clocher", "bois_", "congere", "nis_escalier", "zer_pilotis"))
            if pose and mini[inv[s]].min() <= 0.05:   # un groupe entier en l'air est déjà signalé
                jour = float(np.percentile(y[pied], 95))
                if jour > 0.12 and y.min() < 0.05 or (0.12 < jour < 1.5 and y.min() > 0.05):
                    k = s[pied][np.argmax(y[pied])]
                    if tout is None:
                        tout = cKDTree(pts)
                    if all(piece[j] == i for j in tout.query_ball_point(pts[k], 0.2)):   # sinon posé sur une terrasse
                        self.signale("pied", nom, pts[k], jour, f"au mieux {y.min():.2f}")
            if pose and nom.startswith(("gare", "quai", "terrasse", "deck", "abri", "cabane", "socle_gare", "local")):
                bx = np.linspace(p["bas"][0] + 0.5, p["haut"][0] - 0.5, 8)
                bz = np.linspace(p["bas"][2] + 0.5, p["haut"][2] - 0.5, 8)
                X, Z = np.meshgrid(bx, bz)
                monte = float((self.t.sol(X, Z) - o[1]).max())
                if monte > 0.5:
                    self.signale("terrain", nom, o, monte)
            m = (y > BAS) & (y < HAUT)
            if m.sum() > 8:
                c = np.unique(np.floor(xyz[m][:, [0, 2]] / 0.2).astype(int), axis=0) * 0.2 + 0.1
                self.reste.append(("m", np.c_[c[:, 0], self.t.sol(c[:, 0], c[:, 1]) + 0.9, c[:, 1], np.full(len(c), i)].astype(np.float32)))
            if p["systeme"] != "village" or y.min() < 6:
                c = xyz[:: 4]
                c = c[self.utile[tuple(((c[:, [0, 2]] + self.t.demi) // 8).astype(int).clip(0, np.array(self.utile.shape) - 1).T)]]
                self.reste.append(("s", np.c_[c, np.full(len(c), i)].astype(np.float32)))

    # -------------------------------------------------------------- collisions

    def collisions(self) -> None:
        v = [[*s[:7]] for s in self.doc["volumes"]]
        ronds = [[x, z, 2 * r, 0.0, 0.0, -1e6, 1e6] for x, z, r in self.doc["ronds"]]
        boites = Volumes(np.array(v, float).reshape(-1, 7), self.t.demi)
        self.boites = boites
        self.rond = cKDTree(np.array(self.doc["ronds"])[:, :2]) if ronds else None
        libre = ~boites.dans(self.murs[:, :3], 0.2)
        par, tot = Counter(), Counter()
        ordre = np.argsort(self.murs[:, 3], kind="stable")
        self.murs, libre = self.murs[ordre], libre[ordre]
        i = self.murs[:, 3].astype(int)
        nb = np.bincount(i, minlength=len(self.pcs))
        fin = np.cumsum(nb)
        ouv = np.bincount(i[libre], minlength=len(self.pcs))
        for k in np.flatnonzero(nb >= 2):
            nom = self.pcs[k]["nom"]
            tot[nom] += 1
            if ouv[k] > 0.35 * nb[k]:
                par[nom] += 1
                c = self.murs[fin[k] - nb[k] + np.argmax(libre[fin[k] - nb[k]:fin[k]])]
                self.signale("traverse", nom, c[:3], ouv[k] / nb[k])
        self.traverse = {n: [par[n], tot[n]] for n in tot}
        for k in np.flatnonzero(nb >= 2):
            c = self.murs[fin[k] - nb[k]:fin[k]]
            self.cibles[self.pcs[k]["nom"]].append(np.round(c[:: max(1, len(c) // 80), :3].astype(float), 2).tolist())
        # Murs invisibles : bord du volume loin de toute surface visible.
        vus = cKDTree(self.murs[:, [0, 2]]) if len(self.murs) else None
        for s in self.doc["volumes"]:
            x, z, l, w, a = s[:5]
            if w == 0:
                bord = np.array([[np.cos(t) * l / 2, np.sin(t) * l / 2] for t in np.linspace(0, 6.28, 9)[:-1]])
            else:
                nl, nw = max(int(l), 2), max(int(w), 2)
                bord = np.concatenate([[[u * l, c * w / 2] for u in np.linspace(-.5, .5, nl) for c in (-1, 1)],
                                       [[c * l / 2, u * w] for u in np.linspace(-.5, .5, nw) for c in (-1, 1)]])
            c, q = np.cos(a), np.sin(a)
            p = np.c_[bord[:, 0] * c - bord[:, 1] * q + x, bord[:, 0] * q + bord[:, 1] * c + z]
            loin = vus.query(p)[0] if vus else np.full(len(p), 99.0)
            vide = float((loin > 0.9).mean())
            if vide > 0.3:
                k = int(np.argmax(loin))
                self.signale("invisible", s[8], (p[k, 0], float(self.t.sol(p[k, 0], p[k, 1])[0]), p[k, 1]), min(loin[k], 99), f"{vide:.0%} du contour, {l:.0f} x {w:.0f} m")

    def pistes(self) -> None:
        d = self.t.piste(self.murs[:, 0], self.murs[:, 2])
        i = self.murs[:, 3].astype(int)
        for k in np.unique(i[d > 1.0]):
            s = (i == k) & (d > 1.0)
            j = np.argmax(np.where(s, d, -99))
            self.signale("piste", self.pcs[k]["nom"], self.murs[j, :3], d[j], "bâtiment" if self.pcs[k]["systeme"] == "village" else "")

    # -------------------------------------------------------------- remontées, textes

    def lignes(self) -> None:
        s = self.solide
        arbre = cKDTree(s[:, :3])
        for l in self.doc["lignes"]:
            cab = np.array(l["cable"], float)
            gare = np.array([l["bas"], l["haut"]])
            if l["type"] not in ("tapis", "funiculaire"):
                for b, nom in ((cab[0], "départ"), (cab[-1], "arrivée")):
                    d = min(arbre.query(b)[0], 99.0)
                    if d > l["cote"] + 1.5:
                        self.signale("cable", f"{l['type']} {nom}", b, d, l["nom"])
                pas = np.linspace(0, len(cab) - 1, len(cab) * 4)
                c = np.stack([np.interp(pas, range(len(cab)), cab[:, k]) for k in range(3)], 1)
                g = c[:, 1] - self.t.sol(c[:, 0], c[:, 2])
                if g.min() < 1.0:
                    self.signale("cable", l["type"] + " au sol", c[np.argmin(g)], g.min(), l["nom"])
            if l["nombre"] == 0:
                continue
            f = self.forme(l["maillage"])
            nom = self.nom_de(l["maillage"])
            v = f[0] + f[1]
            pts, _ = geo.semer(v[f[3]], 0.35)
            pts = pts[pts[:, 1] < pts[:, 1].max() - (1.2 if l["type"] != "funiculaire" else 0)]
            P = self.poses[l["debut"]:l["debut"] + l["nombre"]].astype(float)
            bas, choc = [], Counter()
            ou = {}
            for p in P:
                w = pts @ p[:12].reshape(3, 4)[:, :3].T + p[[3, 7, 11]]
                g = (w[:, 1] - self.t.sol(w[:, 0], w[:, 2])).min()
                pres = np.hypot(*(gare[:, [0, 2]] - p[[3, 11]]).T).min()
                bas.append((g, pres, *p[[3, 7, 11]]))
                if l["type"] == "funiculaire":
                    continue
                d, k = arbre.query(w, distance_upper_bound=0.15)
                k = k[d < 0.15]
                for j in np.unique(s[k, 3]).astype(int):
                    n = self.pcs[j]["nom"]
                    choc[n, j] += 1
                    ou.setdefault((n, j), p[[3, 7, 11]])
            bas = np.array(bas)
            ligne = bas[bas[:, 1] > 14]
            if len(ligne) and ligne[:, 0].min() < 0.1 and l["type"] != "funiculaire" and l["type"] != "teleski":
                self.signale("vehicule", f"{nom} dans le sol", ligne[np.argmin(ligne[:, 0]), 2:], ligne[:, 0].min(), f"{l['nom']}, {(ligne[:, 0] < 0.1).sum()} m de ligne")
            quai = bas[bas[:, 1] <= 14]
            if len(quai) and quai[:, 0].min() < -0.15 and l["type"] != "teleski":
                self.signale("vehicule", f"{nom} dans le sol en gare", quai[np.argmin(quai[:, 0]), 2:], quai[:, 0].min(), l["nom"])
            for (n, j), c in choc.items():
                self.signale("vehicule", f"{nom} dans {n}", ou[n, j], c, l["nom"])
            self.compte["positions de véhicules"] += len(P)

    def textes(self) -> None:
        if not len(self.solide):
            return
        arbre = cKDTree(self.solide[:, :3])
        for t in self.doc["textes"]:
            p = np.array(t["pose"], float)
            b, o = p.reshape(3, 4)[:, :3], p[[3, 7, 11]]
            l, h = t["taille"]
            c = np.array([[x * l / 2, y * h / 2, 0] for x in (-0.9, 0, 0.9) for y in (-0.8, 0.8)]) @ b.T + o
            d = arbre.query(c)[0]
            self.compte["textes"] += 1
            if t["face"] or d.max() > 0.25:
                self.signale("texte", t["systeme"][:20] if t["systeme"].startswith("@") is False else "texte", o, d.max(), t["texte"][:40])

    # -------------------------------------------------------------- forêt

    def foret(self) -> None:
        bat = Volumes(np.array([[*b[:5], -1e6, 1e6] for b in self.doc["batiments"]], float).reshape(-1, 7), self.t.demi)
        cases = cKDTree(self.murs[:, [0, 2]]) if len(self.murs) else None
        gros = []
        for lot in self.doc["lots"]:
            if not lot["systeme"].startswith("foret"):
                continue
            genre = lot["systeme"][6:]
            nom = self.nom_de(lot["maillage"])
            P = self.poses[lot["debut"]:lot["debut"] + lot["nombre"]].astype(float)
            self.compte["végétaux et rochers"] += len(P)
            x, y, z = P[:, 3], P[:, 7], P[:, 11]
            e = np.linalg.norm(P[:, [1, 5, 9]], axis=1)
            r = self.rayons(lot["maillage"], e)
            p3 = np.c_[x, y + 0.9, z]
            for k in np.flatnonzero(bat.dans(p3, -0.1))[:4000]:
                self.signale("foret", f"{genre} dans un bâtiment", (x[k], y[k], z[k]), 0, nom)
            if genre != "petit":
                d = self.t.piste(x, z)
                for k in np.flatnonzero(d > 1.0):
                    self.signale("foret", f"{genre} sur une piste", (x[k], y[k], z[k]), d[k], nom)
                if cases:
                    d = cases.query(p3[:, [0, 2]])[0]
                    for k in np.flatnonzero((d < 0.3 + (r if genre == "gros" else 0)) & ~bat.dans(p3, -0.1)):
                        self.signale("foret", f"{genre} dans un objet", (x[k], y[k], z[k]), d[k], nom)
            if genre != "arbre":
                gros.append(np.c_[x, y, z, r, np.full(len(x), lot["maillage"]), np.full(len(x), genre == "gros")])
            if self.rond is not None and r.max() > 0:
                d, j = self.rond.query(np.c_[x, z])
                reg = np.where(d < 0.35, np.array(self.doc["ronds"])[np.minimum(j, len(self.doc["ronds"]) - 1), 2], 0)
                m = (r > 0.35) & (r - reg > np.maximum(0.35, 0.4 * r)) if genre != "arbre" else (reg == 0)
                if r.max() > 0.05:
                    self.traverse[f"foret_{genre}:{nom}"] = [int(m.sum()), len(x)]
                    for k in np.flatnonzero(m)[:3000]:
                        self.signale("traverse", f"foret_{genre}:{nom}", (x[k], y[k] + 0.9, z[k]), r[k] - reg[k], f"visible {r[k]:.2f} m, arrêté {reg[k]:.2f} m")
        g = np.concatenate(gros) if gros else np.zeros((0, 6))
        g = g[g[:, 3] > 0.45]
        if len(g) > 1:
            for i, j in cKDTree(g[:, [0, 2]]).query_pairs(4.0):
                d = np.hypot(g[i, 0] - g[j, 0], g[i, 2] - g[j, 2])
                if d < 0.6 * (g[i, 3] + g[j, 3]):
                    self.signale("foret", "rochers ou souches imbriqués", g[i, :3], d, f"{self.nom_de(int(g[i, 4]))} + {self.nom_de(int(g[j, 4]))}")

    def rayons(self, maillage: int, e: np.ndarray) -> np.ndarray:
        """Rayon visible et dur à hauteur de skieur, à la taille de chaque exemplaire."""
        v, ec = self.forme(maillage)[:2]
        dur = (ec[:, 1] > 1.5) | (ec[:, 1] < 0.03) & (ec[:, 0] < 0.01)   # uv.y : 2 = roche
        r = np.zeros(len(e))
        for pas in np.unique(np.round(e, 1)):
            q = (v[:, 1] * pas > BAS + 0.15) & (v[:, 1] * pas < HAUT) & dur
            if q.sum() > 6:
                r[np.round(e, 1) == pas] = np.percentile(np.hypot(v[q, 0], v[q, 2]), 80) * pas
        return r

    def cibles_foret(self, rng: np.random.Generator) -> None:
        """Échantillon tiré dans toute la station, hors de la bordure où le skieur ne va pas."""
        a = np.linspace(0, 2 * np.pi, 13)[:-1]
        for lot in self.doc["lots"]:
            if lot["systeme"] not in ("foret_arbre", "foret_gros"):
                continue
            P = self.poses[lot["debut"]:lot["debut"] + lot["nombre"]].astype(float)
            r = self.rayons(lot["maillage"], np.linalg.norm(P[:, [1, 5, 9]], axis=1))
            bon = np.flatnonzero((r > 0.2) & (np.abs(P[:, [3, 11]]) < self.t.demi - 120).all(1))
            for k in rng.permutation(bon)[:40]:
                x, y, z = P[k, [3, 7, 11]]
                self.cibles[f"{lot['systeme']}:{self.nom_de(lot['maillage'])}"].append(np.round(np.c_[
                    x + 0.8 * r[k] * np.cos(a), np.full(12, y + 0.9), z + 0.8 * r[k] * np.sin(a)], 2).tolist())

    # -------------------------------------------------------------- eau

    def eau(self) -> None:
        """Torrents : fosse trop profonde, eau au-dessus du sol, bassin isolé. Berges en l'air. Lacs suspendus."""
        for lot in self.doc["lots"]:
            if lot["systeme"] != "eau" or lot["shader"] not in ("torrent", "berge", "ice"):
                continue
            f = self.forme(lot["maillage"])[3]
            if not len(f):
                continue
            for p in self.poses[lot["debut"]:lot["debut"] + lot["nombre"]]:
                w = self.monde(lot["maillage"], p, lot["shader"])
                self.compte["surfaces d'eau"] += 1
                if lot["shader"] == "ice":
                    # Les coins débordent du lac et sont effacés à l'affichage : on juge le cœur, loin des bords.
                    c, r = (w.min(0) + w.max(0)) / 2, np.ptp(w, axis=0) * 0.2
                    q = w[(np.abs(w - c)[:, [0, 2]] < r[[0, 2]] + 1).all(1)]
                    h = q[:, 1] - self.t.sol(q[:, 0], q[:, 2]) if len(q) else np.zeros(0)
                    if len(h) and np.median(h) > 0.5:
                        self.signale("eau", "lac au-dessus du sol", c, np.median(h))
                    continue
                h = w[:, 1] - self.t.sol(w[:, 0], w[:, 2])
                k = np.argmax(h)
                if h[k] > (0.3 if lot["shader"] == "torrent" else 0.6):
                    self.signale("eau", f"{'torrent' if lot['shader'] == 'torrent' else 'berge'} au-dessus du sol", w[k], h[k])
                if lot["shader"] == "torrent":
                    k = np.argmin(h)
                    if h[k] < -2.0:
                        self.signale("eau", "torrent au fond d'une fosse de plus de 2 m", w[k], -h[k])
                    l = np.hypot(*np.ptp(w[:, [0, 2]], axis=0))
                    if l < 30:
                        self.signale("eau", "bassin isolé de moins de 30 m", w.mean(0), l)

    def tout(self) -> None:
        for etape in (self.objets, self.collisions, self.pistes, self.lignes, self.textes, self.foret, self.eau):
            t = time.time()
            etape()
            print(f"  {etape.__name__} {time.time() - t:.0f} s", flush=True)
        for l in self.defauts.values():
            l.sort(key=lambda d: -abs(d["mesure"]))
        rng = np.random.default_rng(3)
        self.cibles_foret(rng)
        (self.dossier / "cibles.json").write_text(json.dumps(
            {n: [l[k] for k in rng.permutation(len(l))[:20]] for n, l in self.cibles.items()}), encoding="utf-8")
        (self.dossier / "defauts.json").write_text(json.dumps(
            {"station": self.nom, "compte": self.compte, "traverse": self.traverse, "defauts": self.defauts}, ensure_ascii=False), encoding="utf-8")


def resume(s: Station) -> None:
    print(f"\n# {s.nom} : " + ", ".join(f"{n} {k}" for k, n in s.compte.items()))
    for fam, liste in s.defauts.items():
        par = defaultdict(list)
        for d in liste:
            par[d["nom"]].append(d)
        print(f"## {fam} : {len(liste)}")
        for nom, l in sorted(par.items(), key=lambda q: -len(q[1]))[:28]:
            d = l[0]
            sur = f"{s.traverse[nom][0]} sur {s.traverse[nom][1]}" if fam == "traverse" else str(len(l))
            print(f"  {sur} {nom} | max {d['mesure']} en ({d['x']}, {d['y']}, {d['z']}) {d.get('note', '')}")


if __name__ == "__main__":
    for a in sys.argv[1:]:
        s = Station(Path(a))
        s.tout()
        resume(s)
