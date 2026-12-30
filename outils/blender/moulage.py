"""Finition semi-réaliste du mobilier et de la faune : arêtes abattues, ronds lisses, matières.

S'ajoute à atelier.py sans le modifier. Une couleur porte sa matière (`de(couleur, matière)`),
lue par game/shaders/objets.gdshader ; les normales du .glb sont lissées après écriture.
"""
import json
import math
import struct

import numpy as np

import atelier
from atelier import FIXE, NEIGE, SORTIE

GALVA_M, GOMME_M, BOIS_M, PEINT_M, TOILE_M, ACIER_M = 12, 13, 14, 17, 18, 19  # bois : 14 à 16 selon le sens du fil


class Couleur(tuple):
    """Couleur qui sait de quoi elle est faite."""
    m = FIXE


def de(col, m: int) -> Couleur:
    c = Couleur(col)
    c.m = m
    return c


def _garde(calcul):
    return lambda a, *reste: de(calcul(a, *reste), getattr(a, "m", FIXE))


mele, fonce, clair = _garde(atelier.mele), _garde(atelier.fonce), _garde(atelier.clair)


def _fil(methode):
    """Oriente le fil du bois selon la plus grande longueur de la pièce."""
    def pose(self, *a, **k):
        n = len(self.tris)
        methode(self, *a, **k)
        bois = [i for i in range(n, len(self.tris)) if BOIS_M <= self.tris[i][4] < BOIS_M + 3]
        if bois:
            p = np.array([self.lieu(q) for i in bois for q in self.tris[i][:3]])
            m = BOIS_M + int(np.argmax(np.ptp(p, axis=0)))
            for i in bois:
                t = self.tris[i]
                self.tris[i] = (*t[:4], m, t[5])
    return pose


class Forme(atelier.Forme):
    def ton(self, col, a=0.06):
        return de(super().ton(col, a), getattr(col, "m", FIXE))

    def tri(self, a, b, c, col, mat=FIXE, neige=1.0) -> None:
        super().tri(a, b, c, col, getattr(col, "m", FIXE) if mat == FIXE else mat, neige)

    @_fil
    def boite(self, centre, taille, col, mat=FIXE, neige=1.0, ch=None, r=None, haut=1.0, dessus=None) -> None:
        if ch is None:
            petit = min(taille)
            ch = min(petit * 0.16, 0.014) if petit > 0.035 else 0.0
        super().boite(centre, taille, col, mat, neige, ch, r, haut, dessus)

    @_fil
    def poutre(self, a, b, l, h, col, mat=FIXE, neige=1.0, haut=(0, 1, 0), bouts=True, ch=None) -> None:
        """Pièce droite de section l x h aux arêtes abattues."""
        if ch is None:
            ch = min(min(l, h) * 0.16, 0.014) if min(l, h) > 0.035 else 0.0
        if not ch:
            super().poutre(a, b, l, h, col, mat, neige, haut, bouts)
            return
        a, b = self.base(a), self.base(b)
        d = self.lieu(b) - self.lieu(a)
        d /= max(np.linalg.norm(d), 1e-6)
        haut = np.array(haut, float)
        if abs(d @ haut) > 0.97:
            haut = np.array((0, 0, 1.0)) if abs(d[2]) < 0.9 else np.array((1.0, 0, 0))
        u = np.cross(haut, d)
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        x, y = l / 2, h / 2
        c = [(-x + ch, -y), (x - ch, -y), (x, -y + ch), (x, y - ch), (x - ch, y), (-x + ch, y), (-x, y - ch), (-x, -y + ch)]
        self.peau([[self.plus(p, u * i + v * j) for i, j in c] for p in (a, b)], col, mat, neige, bouts)

    @_fil
    def tube(self, pts, ray, n, col, mat=FIXE, neige=1.0, bouts=True, tourne=0.0) -> None:
        gros = ray if np.isscalar(ray) else max(ray)
        super().tube(pts, ray, max(n, 6 if gros < 0.02 else 8 if gros < 0.05 else 12 if gros < 0.2 else 18), col, mat, neige, bouts, tourne)

    @_fil
    def tour(self, base, profil, n, col, mat=FIXE, neige=1.0, r=None, decale=0.0, irr=0.0, bouts=True) -> None:
        gros = max(p[0] for p in profil)
        super().tour(base, profil, max(n, 8 if gros < 0.05 else 12 if gros < 0.2 else 20 if gros < 0.5 else 28), col, mat, neige, r, decale, irr * 0.6, bouts)

    @_fil
    def peau(self, anneaux, col, mat=FIXE, neige=1.0, bouts=True) -> None:
        super().peau(anneaux, col, mat, neige, bouts)

    @_fil
    def profil(self, base, poly, z0, z1, col, mat=FIXE, neige=1.0, r=None, flanc=None) -> None:
        super().profil(base, poly, z0, z1, col, mat, neige, r, flanc)


def ecrire(chemin: str, formes: list) -> None:
    atelier.ecrire(chemin, formes)
    lisser(SORTIE / chemin)


def lisser(fichier, angle=0.6) -> None:
    """Normales pondérées par l'aire entre faces voisines peu inclinées ; le sens des faces reste libre."""
    data = bytearray(fichier.read_bytes())
    lg = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + lg])
    debut = 20 + lg + 8

    def lire(i, typ, n):
        a = doc["accessors"][i]
        o = debut + doc["bufferViews"][a["bufferView"]]["byteOffset"]
        return np.frombuffer(data, typ, a["count"] * n, o).reshape(-1, n), o

    for m in doc["meshes"]:
        at = m["primitives"][0]["attributes"]
        p, _ = lire(at["POSITION"], "<f4", 3)
        n, o = lire(at["NORMAL"], "<f4", 3)
        u, _ = lire(at["TEXCOORD_0"], "<f4", 2)
        w, _ = lire(at["TEXCOORD_1"], "<f4", 2)
        i, _ = lire(m["primitives"][0]["indices"], "<u4", 1)
        n = n.copy()
        t = i.reshape(-1, 3)
        lieu = p + np.column_stack((u, w[:, 0]))
        if m["name"].startswith(("filet", "fanions")):  # pièces de 5 m étirées en x
            lieu = p * (5, 1, 1) + np.column_stack((u, w[:, 0]))
        aire = np.linalg.norm(np.cross(lieu[t[:, 1]] - lieu[t[:, 0]], lieu[t[:, 2]] - lieu[t[:, 0]]), axis=1)
        poids = np.zeros(len(p))
        for k in range(3):
            np.add.at(poids, t[:, k], aire)
        coins: dict[tuple, list[int]] = {}
        for k, q in enumerate(np.round(lieu, 4)):
            coins.setdefault((*q, w[k, 1] == NEIGE), []).append(k)
        doux = n.copy()
        for g in coins.values():
            if len(g) == 1:
                continue
            v = n[g]
            d = v @ v.T
            s = ((np.abs(d) > angle) * np.sign(d) * (poids[g] + 1e-9)) @ v
            l = np.linalg.norm(s, axis=1, keepdims=True)
            doux[g] = np.where(l > 1e-9, s / np.maximum(l, 1e-9), v)
        data[o:o + doux.nbytes] = doux.astype("<f4").tobytes()
    fichier.write_bytes(data)
