"""Géométrie commune des audits : lecture des .glb et des exports, échantillonnage, contacts, terrain."""
from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

import numpy as np
from numba import njit
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from pipeline.formats import lire  # noqa: E402

JEU = Path(__file__).resolve().parents[1]

# Étirement usuel de chaque pièce, premier motif reconnu (complète TAILLES de planches.gd).
TAILLES = [
    ("filet", (5, 1, 1)), ("fanions", (5, 1, 1)), ("pont_travee", (7, 1, 5)), ("pont_culee", (7, 3, 1)),
    ("toit_", (9, 2.4, 8)), ("corps", (8, 5.8, 7)), ("socle", (8, 1.2, 7)), ("pointe", (1, 2.4, 8)),
    ("terrasson", (9, 1, 8)), ("zer_pilotis", (4.5, 1, 3.8)), ("balcon", (3, 1, 1)), ("loggia", (3, 1, 1)),
    ("couronne", (3, 1, 1)), ("congere", (3, 1, 1)), ("glacons", (3, 1, 1)), ("jac_ferme", (1, 2.4, 7)),
    ("fut_treillis", (1, 26, 1)), ("fut", (1, 9, 1)), ("tapis_bout", (1, 1, 1)), ("tapis", (1, 1, 5)),
    ("voie", (1, 1, 5)), ("viaduc", (1, 5, 5)), ("pile", (1, 5, 1)),
]


def taille(nom: str) -> np.ndarray:
    return np.array(next((t for k, t in TAILLES if k in nom), (1, 1, 1)), float)


# ------------------------------------------------------------------ lecture

TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
LARGEUR = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def lire_glb(chemin: Path) -> list[dict]:
    """Un dictionnaire par nœud porteur d'un maillage : nom, v, n, f, uv, uv2, col, matrice."""
    brut = chemin.read_bytes()
    n = struct.unpack_from("<I", brut, 12)[0]
    doc = json.loads(brut[20:20 + n])
    corps = brut[28 + n:]

    def acces(i):
        a = doc["accessors"][i]
        vue = doc["bufferViews"][a["bufferView"]]
        t, k = np.dtype(TYPES[a["componentType"]]), LARGEUR[a["type"]]
        debut = vue.get("byteOffset", 0) + a.get("byteOffset", 0)
        pas = vue.get("byteStride", t.itemsize * k)
        r = np.ndarray((a["count"], k), t, corps, debut, (pas, t.itemsize)).astype(float)
        if a.get("normalized"):
            r /= np.iinfo(t).max
        return r

    parent = {e: i for i, nd in enumerate(doc["nodes"]) for e in nd.get("children", [])}

    def locale(nd):
        if "matrix" in nd:
            return np.array(nd["matrix"], float).reshape(4, 4).T
        m = np.eye(4)
        x, y, z, w = nd.get("rotation", (0, 0, 0, 1))
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                              [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * nd.get("scale", (1, 1, 1))
        m[:3, 3] = nd.get("translation", (0, 0, 0))
        return m

    sortie = []
    for i, nd in enumerate(doc["nodes"]):
        if "mesh" not in nd:
            continue
        m, k = np.eye(4), i
        while k is not None:
            m = locale(doc["nodes"][k]) @ m
            k = parent.get(k)
        blocs, base = [], 0
        for p in doc["meshes"][nd["mesh"]]["primitives"]:
            a = p["attributes"]
            v = acces(a["POSITION"])
            f = acces(p["indices"]).astype(int).reshape(-1, 3) if "indices" in p else np.arange(len(v)).reshape(-1, 3)
            vide = lambda c, l: acces(a[c]) if c in a else np.zeros((len(v), l))
            blocs.append((v, vide("NORMAL", 3), vide("TEXCOORD_0", 2), vide("TEXCOORD_1", 2), vide("COLOR_0", 4)[:, :3], f + base))
            base += len(v)
        v, nn, uv, uv2, col, f = (np.concatenate([b[j] for b in blocs]) for j in range(6))
        sortie.append({"nom": nd.get("name", ""), "v": v, "n": nn, "uv": uv, "uv2": uv2, "col": col, "f": f.astype(int),
                       "matrice": m, "peau": "skin" in nd})
    return sortie


class Terrain:
    """Hauteur du terrain (B-spline cubique du jeu) et distance au bord de piste."""

    def __init__(self, station: str) -> None:
        d = JEU / "data" / "stations" / station
        self.doc = json.loads((d / "station.json").read_text(encoding="utf-8"))
        self.c, self.r, self.pas = int(self.doc["cols"]), int(self.doc["rows"]), float(self.doc["cell"])
        self.demi = np.array(self.doc["size"], float) / 2
        self.h = np.frombuffer(lire(d / "height.bin"), np.float32).astype(np.float64)
        self.surface = np.frombuffer(lire(d / "surface.bin"), np.uint8).reshape(self.r, self.c, 4)

    def sol(self, x, z) -> np.ndarray:
        return _sol(np.asarray(x, float).ravel(), np.asarray(z, float).ravel(), self.h, self.c, self.r, self.pas, self.demi[0], self.demi[1])

    def _case(self, x, z):
        i = np.clip(np.rint((np.asarray(x) + self.demi[0]) / self.pas).astype(int), 0, self.c - 1)
        return np.clip(np.rint((np.asarray(z) + self.demi[1]) / self.pas).astype(int), 0, self.r - 1), i

    def piste(self, x, z) -> np.ndarray:
        """Mètres à l'intérieur de la piste (négatif = dehors)."""
        return (self.surface[self._case(x, z)][..., 0] / 255 - 0.5) * 64

    def eau(self, x, z) -> np.ndarray:
        return self.surface[self._case(x, z)][..., 2] > 128


@njit(cache=True, fastmath=True)
def _sol(x, z, h, cols, rows, pas, dx, dz):
    s = np.empty(len(x))
    for q in range(len(x)):
        c = min(max((x[q] + dx) / pas, 1.0), cols - 3.001)
        r = min(max((z[q] + dz) / pas, 1.0), rows - 3.001)
        i, j = int(c), int(r)
        t, u = c - i, r - j
        a0, a1, a3 = (1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t * t + 4) / 6, t ** 3 / 6
        b0, b1, b3 = (1 - u) ** 3 / 6, (3 * u ** 3 - 6 * u * u + 4) / 6, u ** 3 / 6
        a2, b2 = 1 - a0 - a1 - a3, 1 - b0 - b1 - b3
        y = 0.0
        for k, b in ((-1, b0), (0, b1), (1, b2), (2, b3)):
            p = (j + k) * cols + i
            y += b * (h[p - 1] * a0 + h[p] * a1 + h[p + 1] * a2 + h[p + 2] * a3)
        s[q] = y
    return s


# ------------------------------------------------------------------ formes

def morceaux(v: np.ndarray, f: np.ndarray, soude=1e-3) -> np.ndarray:
    """Composante connexe de chaque triangle, sommets confondus à `soude` près."""
    _, w = np.unique(np.rint(v / soude).astype(np.int64), axis=0, return_inverse=True)
    w = w.ravel()[f]
    n = w.max() + 1
    a, b = np.r_[w[:, 0], w[:, 1]], np.r_[w[:, 1], w[:, 2]]
    _, lab = connected_components(coo_matrix((np.ones(len(a)), (a, b)), (n, n)), directed=False)
    return np.unique(lab[w[:, 0]], return_inverse=True)[1].ravel()


@njit(cache=True)
def _seme(t, pas0, pts, qui):
    """Rangées parallèles au plus grand côté : une planche fine ne coûte pas plus que son aire."""
    n, ecrit = 0, len(qui) > 0
    for i in range(len(t)):
        c = [((t[i, (k + 1) % 3] - t[i, k]) ** 2).sum() for k in range(3)]
        k = 0 if c[0] >= c[1] and c[0] >= c[2] else (1 if c[1] >= c[2] else 2)
        a, b, s = t[i, k], t[i, (k + 1) % 3], t[i, (k + 2) % 3]
        long = np.sqrt(c[k])
        haut = np.sqrt((np.cross(b - a, s - a) ** 2).sum()) / max(long, 1e-9)
        pas = pas0 * 2 if long * haut > 8 else pas0      # grands pans : deux fois moins serré
        m = min(int(np.ceil(haut / pas)), 4000)
        for q in range(m + 1):
            w = q / max(m, 1)
            u = min(int(np.ceil(long * (1 - w) / pas)), 8000)
            if ecrit:
                d, e = a + (s - a) * w, b + (s - b) * w
                for p in range(u + 1):
                    pts[n + p] = d + (e - d) * (p / max(u, 1))
                    qui[n + p] = i
            n += u + 1
    return n


def semer(t: np.ndarray, pas: float) -> tuple[np.ndarray, np.ndarray]:
    """Points répartis sur les triangles (n, 3, 3), et le triangle de chacun."""
    t = np.ascontiguousarray(t, float)
    n = _seme(t, pas, np.empty((0, 3)), np.empty(0, np.int64))
    pts, qui = np.empty((n, 3)), np.empty(n, np.int64)
    _seme(t, pas, pts, qui)
    return pts, qui

@njit(cache=True)
def _cle(a, b, c):
    return ((a + 1048576) << 42) | ((b + 1048576) << 21) | (c + 1048576)


@njit(cache=True)
def _case(k, masque):
    k = k ^ (k >> 31)
    k = (k * 7046029254386353131) & 0x7fffffffffffffff
    return (k ^ (k >> 29)) & masque


@njit(cache=True)
def _racine(p, i):
    while p[i] != i:
        p[i] = p[p[i]]
        i = p[i]
    return i


@njit(cache=True)
def grappes(pts, lab, n, g):
    """Réunit les morceaux qui se touchent, à une maille `g` près. Renvoie la grappe de chaque morceau."""
    p = np.arange(n)
    taille_ = 1024
    while taille_ < 2 * len(pts):
        taille_ *= 2
    cles = np.full(taille_, -1, np.int64)
    val = np.zeros(taille_, np.int32)
    masque = taille_ - 1
    o = pts[0]
    for i in range(len(pts)):
        k = _cle(int(np.floor((pts[i, 0] - o[0]) / g)), int(np.floor((pts[i, 1] - o[1]) / g)), int(np.floor((pts[i, 2] - o[2]) / g)))
        h = _case(k, masque)
        while cles[h] != -1 and cles[h] != k:
            h = (h + 1) & masque
        if cles[h] == -1:
            cles[h] = k
            val[h] = lab[i]
        else:
            a, b = _racine(p, val[h]), _racine(p, lab[i])
            if a != b:
                p[a] = b
    for e in range(taille_):
        if cles[e] == -1:
            continue
        for d in range(14, 27):
            k = cles[e] + _cle(d // 9 - 1, d // 3 % 3 - 1, d % 3 - 1) - _cle(0, 0, 0)
            h = _case(k, masque)
            while cles[h] != -1 and cles[h] != k:
                h = (h + 1) & masque
            if cles[h] == k:
                a, b = _racine(p, val[e]), _racine(p, val[h])
                if a != b:
                    p[a] = b
    for i in range(n):
        p[i] = _racine(p, i)
    return p


@njit(cache=True)
def rencontres(pts, lab, g):
    """Mailles partagées par deux étiquettes différentes : lignes (a, b, x, y, z)."""
    taille_ = 1024
    while taille_ < 2 * len(pts):
        taille_ *= 2
    cles = np.full(taille_, -1, np.int64)
    val = np.zeros(taille_, np.int32)
    vu = np.full(taille_, -1, np.int32)
    masque = taille_ - 1
    o = pts[0]
    sortie = []
    for i in range(len(pts)):
        k = _cle(int(np.floor((pts[i, 0] - o[0]) / g)), int(np.floor((pts[i, 1] - o[1]) / g)), int(np.floor((pts[i, 2] - o[2]) / g)))
        h = _case(k, masque)
        while cles[h] != -1 and cles[h] != k:
            h = (h + 1) & masque
        if cles[h] == -1:
            cles[h] = k
            val[h] = lab[i]
        elif val[h] != lab[i] and vu[h] != lab[i]:
            vu[h] = lab[i]
            sortie.append((float(min(val[h], lab[i])), float(max(val[h], lab[i])), pts[i, 0], pts[i, 1], pts[i, 2]))
    return sortie


@njit(cache=True)
def _memes_plans(t, n, d, ordre, tol):
    """Aire de recouvrement des triangles coplanaires de même sens. Renvoie (i, j, aire)."""
    s = []
    m = len(ordre)
    for x in range(m):
        i = ordre[x]
        for y in range(x + 1, m):
            j = ordre[y]
            if d[j] - d[i] > tol:
                break
            if n[i] @ n[j] < 0.9998:
                continue
            ok = True
            for k in range(3):
                if t[i, :, k].max() < t[j, :, k].min() - 1e-6 or t[j, :, k].max() < t[i, :, k].min() - 1e-6:
                    ok = False
                    break
            if not ok:
                continue
            aire = _commun(t[i], t[j], n[i])
            if aire > 1e-4:
                s.append((i, j, aire))
    return s


@njit(cache=True)
def _commun(a, b, n):
    """Aire commune de deux triangles d'un même plan (découpe de Sutherland-Hodgman)."""
    u = a[1] - a[0]
    u = u / np.sqrt(u @ u)
    v = np.array([n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0]])
    p = np.empty((12, 2))
    q = np.empty((3, 2))
    for k in range(3):
        p[k, 0], p[k, 1] = (a[k] - a[0]) @ u, (a[k] - a[0]) @ v
        q[k, 0], q[k, 1] = (b[k] - a[0]) @ u, (b[k] - a[0]) @ v
    if (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[1, 1] - q[0, 1]) * (q[2, 0] - q[0, 0]) < 0:
        q = q[::-1].copy()
    m = 3
    for k in range(3):
        c, e = q[k], q[(k + 1) % 3]
        r = np.empty((12, 2))
        w = 0
        for i in range(m):
            f, g = p[i], p[(i + 1) % m]
            sf = (e[0] - c[0]) * (f[1] - c[1]) - (e[1] - c[1]) * (f[0] - c[0])
            sg = (e[0] - c[0]) * (g[1] - c[1]) - (e[1] - c[1]) * (g[0] - c[0])
            if sf >= 0:
                r[w] = f
                w += 1
            if (sf >= 0) != (sg >= 0):
                r[w] = f + (g - f) * (sf / (sf - sg))
                w += 1
        p, m = r, w
        if m < 3:
            return 0.0
    s = 0.0
    for i in range(m):
        j = (i + 1) % m
        s += p[i, 0] * p[j, 1] - p[j, 0] * p[i, 1]
    return abs(s) / 2


def plans_confondus(t: np.ndarray, tol=0.002) -> list[tuple[int, int, float]]:
    """Faces superposées qui scintillent : même plan à `tol` près, même sens, aire commune."""
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    a = np.linalg.norm(n, axis=1)
    bon = np.flatnonzero(a > 2e-4)
    if len(bon) == 0:
        return []
    t, n = np.ascontiguousarray(t[bon]), n[bon] / a[bon, None]
    centre = t.reshape(-1, 3).mean(0)
    d = ((t[:, 0] - centre) * n).sum(1)
    cles = np.rint(n * 20).astype(int)
    r = []
    for c in np.unique(cles, axis=0):   # familles d'orientation voisines ; une orientation à cheval est vue par sa voisine
        q = np.flatnonzero((np.abs(n - c / 20) < 0.06).all(1) & (cles == c).all(1))
        if len(q) > 1:
            r += [(bon[i], bon[j], s) for i, j, s in _memes_plans(t, n, d, q[np.argsort(d[q])], tol)]
    return r
