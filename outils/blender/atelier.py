"""Bibliothèque de sculpture commune : formes taillées, pigments, export .glb.

Se lance dans Blender (voir bati.py, remontees.py, objets.py, faune.py).

Repère : mètres, x à droite, y en haut, z vers l'avant du modèle.
Un point est un couple (ancre, écart) : le jeu calcule `matrice * ancre + rotation * écart`.
Les pièces étirables (toits, fûts de pylône) gardent ainsi une épaisseur constante quelle
que soit la taille du bâtiment. L'écart est rangé dans UV0 et UV1.x ; UV1.y porte la matière.
"""
from __future__ import annotations

import json
import math
import random
import re
import struct
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

RACINE = Path(__file__).resolve().parents[2]
SORTIE = RACINE / "game" / "assets" / "models"

# Matières reconnues par game/shaders/matiere.gdshaderinc
FIXE, TEINTE_A, TEINTE_B, VITRE, NEIGE, LAMPE, FACADE = range(7)


def _palette() -> dict[str, tuple[float, float, float]]:
    """Les pigments viennent de palette.gd, seule source de couleurs."""
    texte = (RACINE / "game" / "core" / "palette.gd").read_text(encoding="utf-8")
    trouve = re.findall(r'const (\w+) := Color\("([0-9a-f]{6})"\)', texte)
    trouve += [(n.upper(), h) for n, h in re.findall(r'"(\w+)": Color\("([0-9a-f]{6})"\)', texte.split("STATIONS")[0])]
    return {n: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) for n, h in trouve}


P = _palette()


def mele(a, b, t: float):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def fonce(c, t: float):
    return tuple(x * (1 - t) for x in c)


def clair(c, t: float):
    return mele(c, (1, 1, 1), t)


NEIGE_COL = P["SNOW_LIT"]
BOIS = mele(P["WOOD_OLD"], P["WOOD_NEW"], 0.35)
BOIS_NOIR = fonce(P["WOOD_OLD"], 0.35)
ACIER = P["STEEL"]
ACIER_NOIR = mele(P["STEEL"], P["INK"], 0.65)
BETON = mele(P["STONE"], P["PAPER"], 0.45)
PIERRE = P["STONE"]
VERRE = mele(P["SNOW_DEEP"], P["INK"], 0.45)


def pt(a, b=(0.0, 0.0, 0.0)) -> np.ndarray:
    return np.array([*a, *b], dtype=float)


def rot(axe: str, deg: float) -> np.ndarray:
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array({"x": [[1, 0, 0], [0, c, -s], [0, s, c]], "y": [[c, 0, s], [0, 1, 0], [-s, 0, c]],
                     "z": [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[axe], dtype=float)


class Forme:
    """Un modèle en cours de sculpture."""

    def __init__(self, nom: str, taille=(1.0, 1.0, 1.0)) -> None:
        self.nom = nom
        self.taille = np.array(taille, dtype=float)  # dimensions types d'une pièce étirable
        self.tris: list[tuple[np.ndarray, np.ndarray, np.ndarray, tuple, int, float]] = []
        self.r = random.Random(nom)

    # --- repères -------------------------------------------------------------
    def base(self, p) -> np.ndarray:
        p = np.asarray(p, dtype=float)
        return p if p.size == 6 else pt(p)

    def lieu(self, p) -> np.ndarray:
        return p[:3] * self.taille + p[3:]

    @staticmethod
    def plus(p, d) -> np.ndarray:
        q = p.copy()
        q[3:] += d
        return q

    def bruit(self, a: float) -> float:
        return self.r.uniform(-a, a)

    def ton(self, col, a=0.06):
        """Petite variation de teinte : deux planches ne sont jamais identiques."""
        k = 1 + self.bruit(a)
        return tuple(min(max(c * k + self.bruit(a * 0.2), 0), 1) for c in col)

    # --- faces ---------------------------------------------------------------
    def tri(self, a, b, c, col, mat=FIXE, neige=1.0) -> None:
        self.tris.append((self.base(a), self.base(b), self.base(c), tuple(col), mat, neige))

    def quad(self, a, b, c, d, col, mat=FIXE, neige=1.0) -> None:
        self.tri(a, b, c, col, mat, neige)
        self.tri(a, c, d, col, mat, neige)

    def face(self, pts, col, mat=FIXE, neige=1.0) -> None:
        pts = [self.base(p) for p in pts]
        for i, j, k in tessellate_polygon([[Vector(self.lieu(p)) for p in pts]]):
            self.tri(pts[i], pts[j], pts[k], col, mat, neige)

    # --- volumes -------------------------------------------------------------
    def boite(self, centre, taille, col, mat=FIXE, neige=1.0, ch=0.0, r=None, haut=1.0, dessus=None) -> None:
        """Boîte aux arêtes abattues (`ch`), sommet resserré par `haut`."""
        c = self.base(centre)
        h = np.array(taille, dtype=float) / 2
        r = np.eye(3) if r is None else r
        ch = min(ch, h.min() * 0.9)

        def coin(sx, sy, sz, axe):
            v = h * (sx, sy, sz)
            k = haut if sy > 0 else 1.0
            for i in range(3):
                if ch and i != axe:
                    v[i] -= ch * (sx, sy, sz)[i]
            v[0] *= k
            v[2] *= k
            return self.plus(c, r @ v)

        S = (-1, 1)
        for axe in range(3):
            i, j = [k for k in range(3) if k != axe]
            for s in S:
                q = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    v = [0, 0, 0]
                    v[axe], v[i], v[j] = s, a, b
                    q.append(coin(*v, axe))
                self.quad(*q, dessus if dessus and axe == 1 and s > 0 else col, mat, neige)
        if ch:
            for axe in range(3):  # arêtes parallèles à `axe`
                i, j = [k for k in range(3) if k != axe]
                for a in S:
                    for b in S:
                        q = []
                        for s, f in ((-1, i), (1, i), (1, j), (-1, j)):
                            v = [0, 0, 0]
                            v[axe], v[i], v[j] = s, a, b
                            q.append(coin(*v, f))
                        self.quad(*q, col, mat, neige)
            for a in S:
                for b in S:
                    for d in S:
                        self.tri(*[coin(a, b, d, k) for k in range(3)], col, mat, neige)

    def poutre(self, a, b, l, h, col, mat=FIXE, neige=1.0, haut=(0, 1, 0), bouts=True) -> None:
        """Pièce droite de section l x h entre deux points."""
        a, b = self.base(a), self.base(b)
        d = self.lieu(b) - self.lieu(a)
        d /= max(np.linalg.norm(d), 1e-6)
        haut = np.array(haut, float)
        if abs(d @ haut) > 0.97:
            haut = np.array((0, 0, 1.0)) if abs(d[2]) < 0.9 else np.array((1.0, 0, 0))
        u = np.cross(haut, d)
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        c = [(-l / 2, -h / 2), (l / 2, -h / 2), (l / 2, h / 2), (-l / 2, h / 2)]
        A = [self.plus(a, u * x + v * y) for x, y in c]
        B = [self.plus(b, u * x + v * y) for x, y in c]
        for i in range(4):
            j = (i + 1) % 4
            self.quad(A[i], A[j], B[j], B[i], col, mat, neige)
        if bouts:
            self.quad(*A, fonce(col, 0.05), mat, neige)
            self.quad(*B, fonce(col, 0.05), mat, neige)

    def tube(self, pts, ray, n, col, mat=FIXE, neige=1.0, bouts=True, tourne=0.0) -> None:
        """Tube à facettes le long d'une ligne ; `ray` peut varier par point."""
        pts = [self.base(p) for p in pts]
        L = [self.lieu(p) for p in pts]
        ray = [ray] * len(pts) if np.isscalar(ray) else ray
        anneaux, u = [], None
        for i, p in enumerate(pts):
            d = L[min(i + 1, len(L) - 1)] - L[max(i - 1, 0)]
            d /= max(np.linalg.norm(d), 1e-6)
            if u is None:
                g = np.array((0, 1.0, 0)) if abs(d[1]) < 0.9 else np.array((0, 0, 1.0))
                u = np.cross(g, d)
            u = u - d * (u @ d)
            u /= max(np.linalg.norm(u), 1e-6)
            v = np.cross(d, u)
            anneaux.append([self.plus(p, (u * math.cos(t) + v * math.sin(t)) * ray[i])
                            for t in (tourne + 2 * math.pi * k / n for k in range(n))])
        self.peau(anneaux, col, mat, neige, bouts)

    def peau(self, anneaux, col, mat=FIXE, neige=1.0, bouts=True) -> None:
        """Relie des anneaux de même nombre de points."""
        n = len(anneaux[0])
        cols = col if isinstance(col, list) else [col] * (len(anneaux) - 1)
        for i in range(len(anneaux) - 1):
            for k in range(n):
                j = (k + 1) % n
                self.quad(anneaux[i][k], anneaux[i][j], anneaux[i + 1][j], anneaux[i + 1][k], cols[i], mat, neige)
        if bouts:
            for a, c in ((anneaux[0], cols[0]), (anneaux[-1], cols[-1])):
                m = sum(a) / n
                for k in range(n):
                    self.tri(m, a[k], a[(k + 1) % n], c, mat, neige)

    def tour(self, base, profil, n, col, mat=FIXE, neige=1.0, r=None, decale=0.0, irr=0.0, bouts=True) -> None:
        """Forme tournée : profil [(rayon, hauteur)], autour de y (ou de l'axe donné par `r`)."""
        base = self.base(base)
        r = np.eye(3) if r is None else r
        an = []
        for ray, y in profil:
            an.append([self.plus(base, r @ np.array((ray * math.cos(t) * (1 + self.bruit(irr)), y + self.bruit(irr) * ray * 0.4,
                                                     ray * math.sin(t) * (1 + self.bruit(irr)))))
                       for t in (decale + 2 * math.pi * k / n for k in range(n))])
        self.peau(an, col, mat, neige, bouts)

    def profil(self, base, poly, z0, z1, col, mat=FIXE, neige=1.0, r=None, flanc=None) -> None:
        """Contour plan (x, y) épaissi de z0 à z1."""
        base = self.base(base)
        r = np.eye(3) if r is None else r
        A = [self.plus(base, r @ np.array((x, y, z0))) for x, y in poly]
        B = [self.plus(base, r @ np.array((x, y, z1))) for x, y in poly]
        self.face(A, col, mat, neige)
        self.face(B, col, mat, neige)
        for i in range(len(poly)):
            j = (i + 1) % len(poly)
            self.quad(A[i], A[j], B[j], B[i], flanc or col, mat, neige)

    def coussin(self, centre, lx, lz, h, nx=3, nz=2, creux=0.25, r=None) -> None:
        """Paquet de neige posé : bords ronds, dessus irrégulier."""
        c = self.base(centre)
        r = np.eye(3) if r is None else r
        g = [[None] * (nz + 3) for _ in range(nx + 3)]
        xs = [-0.5, -0.5 + min(0.12 / lx * 1.5, 0.2)] + [(-0.5 + i / nx) for i in range(1, nx)] + [0.5 - min(0.12 / lx * 1.5, 0.2), 0.5]
        zs = [-0.5, -0.5 + min(0.12 / lz * 1.5, 0.2)] + [(-0.5 + i / nz) for i in range(1, nz)] + [0.5 - min(0.12 / lz * 1.5, 0.2), 0.5]
        for i, x in enumerate(xs):
            for j, z in enumerate(zs):
                bord = i in (0, len(xs) - 1) or j in (0, len(zs) - 1)
                y = 0.0 if bord else h * (1 - self.r.random() * creux)
                g[i][j] = self.plus(c, r @ np.array((x * lx + (0 if bord else self.bruit(0.04 * lx / nx)), y, z * lz)))
        for i in range(len(xs) - 1):
            for j in range(len(zs) - 1):
                self.quad(g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1], NEIGE_COL, NEIGE, 1.0)

    def joindre(self, autre: "Forme", dep=(0, 0, 0), r=None, e=1.0) -> None:
        """Copie une forme déjà sculptée (non étirable) dans celle-ci."""
        r = np.eye(3) if r is None else r
        dep = self.base(dep)
        for *pts, col, mat, neige in autre.tris:
            self.tris.append((*[self.plus(dep, r @ (autre.lieu(p) * e)) for p in pts], col, mat, neige))


# ------------------------------------------------------------------ export

def _rayons(n: int) -> list[np.ndarray]:
    d = []
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        a = i * 2.399963
        r = math.sqrt(1 - y * y)
        d.append(np.array((r * math.cos(a), y, r * math.sin(a))))
    return d


RAYONS = _rayons(40)


def contact(f: Forme, portee=0.9) -> dict:
    """Ombre de contact par sommet et par face : part du ciel bouchée par la pièce elle-même."""
    pts = [tuple(f.lieu(p)) for t in f.tris for p in t[:3]]
    arbre = BVHTree.FromPolygons(pts, [(i, i + 1, i + 2) for i in range(0, len(pts), 3)])
    ombre = {}
    for a, b, c, *_ in f.tris:
        la, lb, lc = f.lieu(a), f.lieu(b), f.lieu(c)
        n = np.cross(lb - la, lc - la)
        lg = np.linalg.norm(n)
        if lg < 1e-9:
            continue
        n /= lg
        m = (la + lb + lc) / 3
        for p, l in ((a, la), (b, lb), (c, lc)):
            cle = (*np.round(p, 4), *np.round(np.abs(n), 2))
            if cle in ombre:
                continue
            o = l + (m - l) * 0.06
            libre = []
            for s in (1, -1):  # le sens des faces est libre : on garde le côté dégagé
                r = [d for d in RAYONS if d @ n * s > 0.08]
                q = o + n * s * 0.012
                libre.append(sum(1 if (h := arbre.ray_cast(Vector(q), Vector(d), portee))[0] is None else min(h[3] / portee, 1) ** 0.6 for d in r) / len(r))
            ombre[cle] = 0.58 + 0.42 * min(max(libre) * 1.12, 1.0)
    return ombre


def lisser(f: Forme, angle: float) -> dict:
    """Normales par sommet : moyenne, pondérée par l'aire, des faces voisines à moins de `angle` degrés."""
    faces, autour = {}, {}
    for i, t in enumerate(f.tris):
        a, b, c = (f.lieu(p) for p in t[:3])
        n = np.cross(b - a, c - a)
        if np.linalg.norm(n) > 1e-9:
            faces[i] = n
            for p in t[:3]:
                autour.setdefault(tuple(np.round(p, 4)), []).append(i)
    seuil, r = math.cos(math.radians(angle)), {}
    for i, n in faces.items():
        u = n / np.linalg.norm(n)
        for p in f.tris[i][:3]:
            cle = tuple(np.round(p, 4))
            s = np.zeros(3)
            for j in autour[cle]:
                d = (faces[j] @ u) / np.linalg.norm(faces[j])  # le sens des faces est libre
                if abs(d) > seuil:
                    s += faces[j] * math.copysign(1.0, d)
            r[i, cle] = s / np.linalg.norm(s)
    return r


def ecrire(chemin: str, formes: list[Forme], lisse=0.0) -> None:
    """Écrit un .glb à plusieurs maillages, avec couleurs de sommets et ancrages. `lisse` : angle de lissage (degrés)."""
    blob = bytearray()
    vues, acces, mailles, noeuds = [], [], [], []

    def ajoute(data: np.ndarray, comp: int, typ: str, cible=34962, norm=False, bornes=False) -> int:
        while len(blob) % 4:
            blob.append(0)
        vues.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": cible})
        blob.extend(data.tobytes())
        a = {"bufferView": len(vues) - 1, "componentType": comp, "count": len(data), "type": typ}
        if norm:
            a["normalized"] = True
        if bornes:
            a["min"], a["max"] = data.min(0).tolist(), data.max(0).tolist()
        acces.append(a)
        return len(acces) - 1

    total = 0
    for f in formes:
        sommets: dict[tuple, int] = {}
        P_, N, C, U0, U1, I = [], [], [], [], [], []
        ombre = contact(f)
        douces = lisser(f, lisse) if lisse else {}
        for i, (a, b, c, col, mat, neige) in enumerate(f.tris):
            la, lb, lc = f.lieu(a), f.lieu(b), f.lieu(c)
            n = np.cross(lb - la, lc - la)
            lg = np.linalg.norm(n)
            if lg < 1e-9:
                continue
            n = n / lg
            for p in (a, b, c):
                o = 1.0 if mat in (VITRE, FACADE, LAMPE) else ombre[(*np.round(p, 4), *np.round(np.abs(n), 2))]
                m = douces.get((i, tuple(np.round(p, 4))), n)
                cle = (*np.round(p, 4), *np.round(m, 2), *np.round(col, 3), mat, neige)
                if cle not in sommets:
                    sommets[cle] = len(P_)
                    P_.append(p[:3])
                    N.append(m)
                    C.append([*(int(round(min(max(x * o, 0), 1) * 255)) for x in col), int(round(neige * 255))])
                    U0.append([p[3], p[4]])
                    U1.append([p[5], mat])
                I.append(sommets[cle])
        total += len(I) // 3
        prim = {"attributes": {
            "POSITION": ajoute(np.array(P_, "<f4"), 5126, "VEC3", bornes=True),
            "NORMAL": ajoute(np.array(N, "<f4"), 5126, "VEC3"),
            "COLOR_0": ajoute(np.array(C, "u1"), 5121, "VEC4", norm=True),
            "TEXCOORD_0": ajoute(np.array(U0, "<f4"), 5126, "VEC2"),
            "TEXCOORD_1": ajoute(np.array(U1, "<f4"), 5126, "VEC2")},
            "indices": ajoute(np.array(I, "<u4"), 5125, "SCALAR", 34963)}
        mailles.append({"name": f.nom, "primitives": [prim]})
        noeuds.append({"name": f.nom, "mesh": len(mailles) - 1})
        print(f"  {f.nom:28s} {len(I) // 3:6d} triangles")
    while len(blob) % 4:
        blob.append(0)
    doc = json.dumps({"asset": {"version": "2.0", "generator": "Grand Domaine, outils/blender"}, "scene": 0,
                      "scenes": [{"nodes": list(range(len(noeuds)))}], "nodes": noeuds, "meshes": mailles,
                      "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(blob)}]}).encode()
    doc += b" " * (-len(doc) % 4)
    sortie = SORTIE / chemin
    sortie.parent.mkdir(parents=True, exist_ok=True)
    with open(sortie, "wb") as s:
        s.write(struct.pack("<4sII", b"glTF", 2, 28 + len(doc) + len(blob)))
        s.write(struct.pack("<I4s", len(doc), b"JSON") + doc)
        s.write(struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    print(f"{chemin} : {len(formes)} modèles, {total} triangles, {sortie.stat().st_size // 1024} Ko")
    _reglages(sortie)


def _reglages(sortie: Path) -> None:
    """Réglages d'import : les écarts sont dans les UV, Godot ne doit rien souder ni compresser."""
    f = sortie.with_name(sortie.name + ".import")
    if f.exists():
        return
    f.write_text("""[remap]

importer="scene"
importer_version=1
type="PackedScene"

[deps]

source_file="res://%s"

[params]

meshes/ensure_tangents=false
meshes/generate_lods=false
meshes/create_shadow_meshes=false
meshes/light_baking=0
meshes/force_disable_compression=true
animation/import=false
""" % sortie.relative_to(RACINE / "game").as_posix(), encoding="utf-8", newline="\n")
