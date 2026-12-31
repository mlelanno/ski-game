"""Dacia Logan MCV de 2009, dessinée en code : aucune donnée ni modèle extérieur.

Deux nappes portent toute la caisse. Le flanc est un dessin (u, y) posé sur x = largeur(u, y). La ceinture suit le
profil du pare-chocs avant jusqu'au pare-chocs arrière, par-dessus le toit : un dessin (s, x), s étant la longueur
parcourue. Vitres, joints, feux et baguettes sont des polygones découpés dans ces dessins.
u part du pare-chocs avant ; dans le jeu z = u - CENTRE et l'avant regarde vers -z.

python outils/voiture/modele.py  ->  game/assets/models/voiture/logan.glb
"""
import json
import struct
from pathlib import Path

import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

SORTIE = Path(__file__).parents[2] / "game/assets/models/voiture/logan.glb"
CENTRE = 2.2525
ESSIEUX = (0.80, 3.705)
ROUE = 0.302
MAILLE = 0.085

# Couleurs sRGB ; la 4e valeur dit la matière : 1 laque, 0,75 chrome, 0,5 plastique ou tissu.
LAQUE = (0.016, 0.050, 0.225, 1.0)
CHROME = (0.60, 0.62, 0.66, 0.75)
NOIR = (0.045, 0.048, 0.055, 0.5)
GRIS = (0.120, 0.125, 0.140, 0.5)
JOINT = (0.010, 0.014, 0.040, 0.5)
ALU = (0.44, 0.46, 0.49, 0.75)
VERRE = (0.10, 0.13, 0.15, 1.0)
OPTIQUE = (0.34, 0.38, 0.43, 1.0)
ROUGE = (0.62, 0.02, 0.03, 1.0)
BLANC = (0.86, 0.86, 0.84, 0.75)
ORANGE = (0.90, 0.42, 0.06, 1.0)
TISSU = (0.150, 0.155, 0.175, 0.5)


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ la forme

PROFIL = np.array([
    (0.13, 0.20), (0.05, 0.25), (0.012, 0.36), (0.0, 0.47), (0.012, 0.565), (0.035, 0.62), (0.075, 0.72), (0.115, 0.785), (0.19, 0.835),
    (0.40, 0.895), (0.70, 0.955), (1.00, 1.005), (1.17, 1.035), (1.36, 1.155), (1.62, 1.325), (1.88, 1.475), (2.05, 1.535), (2.35, 1.578),
    (2.80, 1.600), (3.30, 1.600), (3.80, 1.585), (4.10, 1.560), (4.215, 1.530), (4.265, 1.480), (4.315, 1.30), (4.365, 1.05), (4.385, 0.90),
    (4.392, 0.72), (4.398, 0.625), (4.440, 0.600), (4.452, 0.52), (4.450, 0.38), (4.42, 0.27), (4.36, 0.20)])


def _courbe():
    """Le profil passé en courbe douce, échantillonné tous les 5 mm."""
    p = PROFIL
    d = np.zeros(len(p))
    d[1:] = np.cumsum(np.sqrt(np.linalg.norm(np.diff(p, axis=0), axis=1)))
    out = []
    for i in range(len(p) - 1):
        a, b, c, e = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        ta, tb, tc, te = d[max(i - 1, 0)], d[i], d[i + 1], d[min(i + 2, len(p) - 1)]
        mb = (c - a) / (tc - ta) * (tc - tb)
        mc = (e - b) / (te - tb) * (tc - tb)
        for t in np.linspace(0, 1, 60, endpoint=False):
            out.append((2 * t**3 - 3 * t**2 + 1) * b + (t**3 - 2 * t**2 + t) * mb + (-2 * t**3 + 3 * t**2) * c + (t**3 - t**2) * mc)
    out.append(p[-1])
    q = np.array(out)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    grille = np.arange(0, s[-1], 0.005)
    return grille, np.stack([np.interp(grille, s, q[:, 0]), np.interp(grille, s, q[:, 1])], 1)


S, C = _courbe()
N = np.gradient(C, axis=0)
N = np.stack([-N[:, 1], N[:, 0]], 1)
for _ in range(50):      # normale adoucie : les angles vifs du profil ne plissent pas la caisse
    N = (np.roll(N, 1, 0) + N + np.roll(N, -1, 0)) / 3
N /= np.linalg.norm(N, axis=1)[:, None]
# Devant et derrière, les coins reculent à plat : la nappe rejoint le flanc à la même hauteur.
for _m, _k in ((C[:, 0] < 0.6, -1.0), (C[:, 0] > 4.2, 1.0)):
    _p = _m * (1 - lisse(0.76, 0.86, C[:, 1]) if _k < 0 else 1 - lisse(1.30, 1.50, C[:, 1]))
    N = N * (1 - _p)[:, None] + np.stack([_k * _p, 0 * _p], 1)
N /= np.linalg.norm(N, axis=1)[:, None]

AVANT_FIN = S[np.argmin(np.hypot(C[:, 0] - 0.115, C[:, 1] - 0.785))]
CAPOT_FIN = S[np.argmin(np.hypot(C[:, 0] - 1.17, C[:, 1] - 1.035))]
TOIT_DEBUT = S[np.argmin(np.hypot(C[:, 0] - 1.95, C[:, 1] - 1.50))]
TOIT_FIN = S[np.argmin(np.hypot(C[:, 0] - 4.24, C[:, 1] - 1.51))]

# Recul des bords par rapport à l'axe : l'avant est très arrondi en plan, le toit à peine bombé.
RECUL = np.interp(S, [0, AVANT_FIN - 0.05, AVANT_FIN + 0.18, CAPOT_FIN - 0.1, CAPOT_FIN + 0.15, TOIT_DEBUT, TOIT_DEBUT + 0.5, TOIT_FIN - 0.15, TOIT_FIN + 0.1, S[-1]],
                  [0.31, 0.28, 0.085, 0.075, 0.105, 0.105, 0.085, 0.080, 0.075, 0.095])
for _ in range(20):
    RECUL[1:-1] = (RECUL[:-2] + RECUL[1:-1] + RECUL[2:]) / 3
BORD = C - N * RECUL[:, None]


def largeur(u, y):
    """Demi-largeur du flanc : ventre à mi-porte, montants penchés, coins ronds devant et derrière."""
    w = np.interp(y, [0.15, 0.22, 0.32, 0.45, 0.60, 0.76, 0.88, 0.97, 1.05, 1.20, 1.35, 1.50, 1.60],
                  [0.790, 0.812, 0.838, 0.857, 0.868, 0.868, 0.860, 0.846, 0.826, 0.776, 0.722, 0.662, 0.615])
    w = w - 0.105 * np.clip((0.95 - u) / 0.75, 0, 1) ** 2.0
    w = w - 0.060 * np.clip((u - 3.75) / 0.70, 0, 1) ** 2.2
    for c in ESSIEUX:      # joues d'aile autour des roues
        r = np.hypot(u - c, y - ROUE)
        w = w + 0.012 * np.exp(-((r - 0.385) / 0.055) ** 2)
    return w


XB = largeur(BORD[:, 0], BORD[:, 1])


def ceinture(s, x):
    u, y = np.interp(s, S, C[:, 0]), np.interp(s, S, C[:, 1])
    nu, ny = np.interp(s, S, N[:, 0]), np.interp(s, S, N[:, 1])
    t = np.abs(x) / np.interp(s, S, XB)
    p = np.interp(s, [0, AVANT_FIN, AVANT_FIN + 0.25, TOIT_DEBUT, TOIT_DEBUT + 0.4, TOIT_FIN, TOIT_FIN + 0.2], [2.9, 2.9, 3.4, 3.2, 4.0, 4.0, 5.0])
    d = np.interp(s, S, RECUL) * np.minimum(t, 1.05) ** p
    nerf = 0.006 * np.exp(-((np.abs(x) - 0.42 - 0.12 * lisse(0.2, 1.1, u)) / 0.050) ** 2) * lisse(AVANT_FIN, AVANT_FIN + 0.12, s) * lisse(CAPOT_FIN, CAPOT_FIN - 0.12, s)
    d = d - nerf
    return np.stack([x, y - ny * d, u - nu * d - CENTRE], -1)


def flanc(u, y):
    return np.stack([largeur(u, y), y, u - CENTRE], -1)


def normale(nappe, a, b, dehors):
    e = 0.004
    n = np.cross(nappe(a + e, b) - nappe(a - e, b), nappe(a, b + e) - nappe(a, b - e))
    n /= np.linalg.norm(n, axis=-1)[:, None] + 1e-12
    return n * dehors(n)


def _n_flanc(u, y):
    return normale(flanc, u, y, lambda n: np.sign(n[:, 0:1] + 1e-9))


def _n_ceinture(s, x):
    ref = np.stack([np.zeros_like(s), np.interp(s, S, N[:, 1]), np.interp(s, S, N[:, 0])], -1)
    return normale(ceinture, s, x, lambda n: np.sign((n * ref).sum(-1, keepdims=True) + 1e-9))


# L'arête entre les deux nappes est arrondie par la lumière : les deux normales s'y rejoignent.
_NA = _n_flanc(BORD[:, 0], BORD[:, 1]) + _n_ceinture(S, XB * 0.985)
_NA /= np.linalg.norm(_NA, axis=1)[:, None]


def n_flanc(u, y):
    n = _n_flanc(u, y)
    d = np.hypot(u[:, None] - BORD[None, ::4, 0], y[:, None] - BORD[None, ::4, 1])
    k = d.argmin(1)
    m = (1 - lisse(0.0, 0.055, d.min(1)))[:, None]
    n = n * (1 - m) + _NA[::4][k] * m
    return n / np.linalg.norm(n, axis=1)[:, None]


def n_ceinture(s, x):
    n = _n_ceinture(s, x)
    m = (1 - lisse(0.0, 0.055, np.interp(s, S, XB) - np.abs(x)))[:, None]
    a = np.stack([np.interp(s, S, _NA[:, i]) for i in range(3)], -1)
    a[:, 0] *= np.sign(x)
    n = n * (1 - m) + a * m
    return n / np.linalg.norm(n, axis=1)[:, None]


def s_de_y(y, arriere=False):
    m = S > TOIT_FIN if arriere else S < CAPOT_FIN
    k = np.argsort(C[m, 1], kind="stable")
    return float(np.interp(y, C[m, 1][k], S[m][k]))


def s_de_u(u):
    m = (S > AVANT_FIN) & (S < TOIT_FIN)
    return float(np.interp(u, C[m, 0], S[m]))


# ------------------------------------------------------------------ mailles

class Mailles:
    def __init__(self):
        self.p, self.n, self.c, self.t = [], [], [], []
        self.k = 0

    def tri(self, p, n, col, tris):
        """Ajoute des triangles ; chacun est tourné du côté de ses normales."""
        p, n, tris = np.asarray(p, float), np.asarray(n, float), np.asarray(tris, int)
        g = np.cross(p[tris[:, 1]] - p[tris[:, 0]], p[tris[:, 2]] - p[tris[:, 0]])
        tris = tris[np.linalg.norm(g, axis=1) > 1e-9]
        g = np.cross(p[tris[:, 1]] - p[tris[:, 0]], p[tris[:, 2]] - p[tris[:, 0]])
        faux = (g * n[tris].sum(1)).sum(1) < 0
        tris[faux] = tris[faux][:, [0, 2, 1]]
        col = np.asarray(col, float)
        lin = np.where(col[:3] <= 0.04045, col[:3] / 12.92, ((col[:3] + 0.055) / 1.055) ** 2.4)
        self.p.append(p), self.n.append(n), self.t.append(tris + self.k)
        self.c.append(np.tile(np.append(lin, col[3]), (len(p), 1)))
        self.k += len(p)

    def grille(self, p, col, dehors=None, ferme=False):
        """Nappe (m, n, 3) aux normales douces. `dehors` : point intérieur, ou axe calculé par rangée."""
        p = np.asarray(p, float)
        m, n = p.shape[:2]
        gu = np.gradient(p, axis=0)
        gv = (np.roll(p, -1, 1) - np.roll(p, 1, 1)) if ferme else np.gradient(p, axis=1)
        no = np.cross(gu, gv)
        no /= np.linalg.norm(no, axis=-1, keepdims=True) + 1e-12
        if dehors is None:
            dehors = p.mean(1, keepdims=True) if ferme else p.mean((0, 1), keepdims=True)
        if ((p - dehors) * no).sum() < 0:
            no = -no
        q = []
        for i in range(m - 1):
            for j in range(n if ferme else n - 1):
                a, b = i * n + j, i * n + (j + 1) % n
                q += [(a, b, a + n), (b, b + n, a + n)]
        self.tri(p.reshape(-1, 3), no.reshape(-1, 3), col, q)

    def boite(self, centre, taille, col, tourne=None, rond=0.0):
        """Pavé, aux arêtes adoucies si `rond` : superellipsoïde."""
        r = np.eye(3) if tourne is None else tourne
        if rond:
            a = np.linspace(-np.pi / 2, np.pi / 2, 9)[:, None]
            b = np.linspace(-np.pi, np.pi, 17)[None, :]
            f = lambda v: np.sign(v) * np.abs(v) ** rond
            q = np.stack([f(np.cos(a)) * f(np.cos(b)), f(np.sin(a)) * np.ones_like(b), f(np.cos(a)) * f(np.sin(b))], -1)
            self.grille(q * np.array(taille) / 2 @ r.T + centre, col)
            return
        for ax in range(3):
            for sg in (-1, 1):
                n = np.zeros(3)
                n[ax] = sg
                i, j = [k for k in range(3) if k != ax]
                q = np.zeros((4, 3))
                q[:, ax] = sg
                q[:, i] = [-1, 1, 1, -1]
                q[:, j] = [-1, -1, 1, 1]
                self.tri(q * np.array(taille) / 2 @ r.T + centre, np.tile(n @ r.T, (4, 1)), col, [(0, 1, 2), (0, 2, 3)])

    def tube(self, pts, rayon, col, cotes=8, plat=1.0):
        pts = np.asarray(pts, float)
        d = np.gradient(pts, axis=0)
        d /= np.linalg.norm(d, axis=1)[:, None]
        h = np.eye(3)[[1, 0, 2][int(np.abs(d[:, [1, 0, 2]]).max(0).argmin())]]
        a = np.cross(d, h)
        a /= np.linalg.norm(a, axis=1)[:, None]
        b = np.cross(a, d)
        t = np.linspace(0, 2 * np.pi, cotes, endpoint=False)
        r = np.broadcast_to(np.asarray(rayon, float), (len(pts),))[:, None, None]
        self.grille(pts[:, None] + r * (np.cos(t)[None, :, None] * a[:, None] + plat * np.sin(t)[None, :, None] * b[:, None]), col, ferme=True)

    def tour(self, profil, col, n=36, centre=(0, 0, 0), interieur=None):
        """Pièce tournée autour de l'axe x : profil (x, rayon)."""
        t = np.linspace(0, 2 * np.pi, n, endpoint=False)
        q = np.array([[(x, r * np.cos(a), r * np.sin(a)) for a in t] for x, r in profil]) + np.array(centre)
        self.grille(q, col, dehors=interieur, ferme=True)

    def pose(self, forme, nappe, norm, col, saillie=0.0, miroir=False, maille=MAILLE):
        """Découpe un dessin en petits triangles et le pose sur sa nappe."""
        if forme.is_empty:
            return
        a0, b0, a1, b1 = forme.bounds
        cases = [box(a, b, a + maille, b + maille) for a in np.arange(np.floor(a0 / maille) * maille, a1, maille)
                 for b in np.arange(np.floor(b0 / maille) * maille, b1, maille)]
        pts, tris = [], []
        shapely.prepare(forme)
        for q in shapely.intersection(np.array(cases, dtype=object), forme):
            for g in getattr(q, "geoms", [q]):
                if g.geom_type != "Polygon" or g.area < 1e-9:
                    continue
                for t in shapely.constrained_delaunay_triangles(g).geoms:
                    tris.append((len(pts), len(pts) + 1, len(pts) + 2))
                    pts += list(t.exterior.coords)[:3]
        if not pts:
            return
        v = np.round(np.array(pts), 6)
        u, inv = np.unique(v, axis=0, return_inverse=True)
        p, n = nappe(u[:, 0], u[:, 1]), norm(u[:, 0], u[:, 1])
        p = p + n * saillie
        if miroir:
            p, n = p * [-1, 1, 1], n * [-1, 1, 1]
        self.tri(p, n, col, inv.reshape(-1, 3))


def arrondi(poly, r):
    return poly.buffer(-r).buffer(2 * r).buffer(-r)


def trait(pts, l=0.0045):
    return LineString(pts).buffer(l, cap_style="flat", join_style="round")


class Dessin:
    """Couches posées l'une sur l'autre : chacune retire sa place aux précédentes."""

    def __init__(self, fond, col):
        self.couches = [["caisse", fond, col, 0.0]]

    def ajoute(self, piece, forme, col, saillie=0.0):
        for c in self.couches:
            c[1] = c[1].difference(forme)
        self.couches.append([piece, forme, col, saillie])

    def trou(self, forme):
        for c in self.couches:
            c[1] = c[1].difference(forme)


pieces = {k: Mailles() for k in ("caisse", "vitres", "phares", "feux", "stop", "recul", "volant", "roue", "compteurs")}
caisse = pieces["caisse"]

# ------------------------------------------------------------------ les flancs

BAS = 0.215
contour = Polygon(np.vstack([BORD[::3], BORD[-1:]])).buffer(0)
contour = contour.intersection(box(-1, BAS, 6, 3))

vitre_av = arrondi(Polygon([(1.49, 1.030), (1.93, 1.340), (2.08, 1.432), (2.335, 1.462), (2.335, 1.030)]), 0.018)
vitre_ar = arrondi(Polygon([(2.435, 1.030), (2.435, 1.468), (3.165, 1.470), (3.165, 1.040)]), 0.030)
vitre_coffre = arrondi(Polygon([(3.285, 1.045), (3.285, 1.465), (3.93, 1.445), (4.03, 1.34), (4.055, 1.20), (3.99, 1.085), (3.88, 1.045)]), 0.050)


def dessin_flanc(droite):
    d = Dessin(contour, LAQUE)
    d.trou(unary_union([Point(c, ROUE).buffer(0.352, 32) for c in ESSIEUX]))
    for c in ESSIEUX:
        d.ajoute("caisse", Point(c, ROUE).buffer(0.360, 32).difference(Point(c, ROUE).buffer(0.352, 32)).intersection(contour), JOINT)
    d.ajoute("caisse", box(1.17, 0, 3.34, 0.236).intersection(contour), GRIS, 0.004)
    # portes : de haut en bas, autour des vitres
    d.ajoute("caisse", trait([(1.335, 1.015), (1.300, 0.90), (1.285, 0.60), (1.30, 0.285)]).intersection(contour), JOINT)
    d.ajoute("caisse", trait([(1.345, 1.010), (1.90, 1.395), (2.07, 1.478), (2.385, 1.490)]), JOINT)
    d.ajoute("caisse", trait([(2.385, 1.490), (2.385, 0.285)]), JOINT)
    d.ajoute("caisse", trait([(2.385, 1.490), (3.225, 1.492), (3.225, 0.85), (3.185, 0.70), (3.225, 0.52)]), JOINT)
    d.ajoute("caisse", trait([(3.225, 0.52), (3.262, 0.40), (3.285, 0.285)]).difference(Point(ESSIEUX[1], ROUE).buffer(0.36)), JOINT)
    # vitres, encadrées de noir ; montants entre les vitres
    d.ajoute("caisse", unary_union([v.buffer(0.020) for v in (vitre_av, vitre_ar, vitre_coffre)]), NOIR, -0.002)
    d.ajoute("caisse", box(2.350, 1.030, 2.378, 1.466), NOIR, -0.001)
    d.ajoute("caisse", box(2.392, 1.030, 2.420, 1.470), NOIR, -0.001)
    for v in (vitre_av, vitre_ar, vitre_coffre):
        d.ajoute("vitres", v, VERRE, -0.008)
    # baguettes
    for a, b in ((1.345, 2.340), (2.430, 3.165)):
        d.ajoute("caisse", arrondi(box(a, 0.535, b, 0.625), 0.02), GRIS, 0.016)
    # optique qui tourne l'angle, feu arrière et montant sombre, joints de pare-chocs
    d.ajoute("phares", Polygon([(0.0, 0.590), (0.33, 0.612), (0.500, 0.690), (0.575, 0.800), (0.40, 0.800), (0.0, 0.775)]).intersection(contour), OPTIQUE, 0.004)
    d.ajoute("caisse", trait([(0.0, 0.578), (0.34, 0.598), (0.485, 0.60)]).intersection(contour), JOINT)
    haut = Polygon([(4.12, 1.055), (4.55, 1.055), (4.55, 0.615), (4.20, 0.615)])
    d.ajoute("feux", haut.intersection(contour), ROUGE, 0.007)
    d.ajoute("caisse", trait([(4.055, 0.52), (4.09, 0.603), (4.6, 0.603)]).intersection(contour), JOINT)
    d.ajoute("caisse", Polygon([(4.165, 1.062), (4.55, 1.062), (4.55, 1.55), (4.20, 1.47)]).intersection(contour), NOIR, 0.001)
    d.ajoute("caisse", Point(1.215, 0.790).buffer(0.022), ORANGE, 0.006)
    if droite:
        trappe = arrondi(box(3.80, 0.80, 3.97, 0.965), 0.035)
        d.ajoute("caisse", trappe.boundary.buffer(0.004), JOINT)
    return d


for droite in (True, False):
    for piece, forme, col, saillie in dessin_flanc(droite).couches:
        pieces[piece].pose(forme, flanc, n_flanc, col, saillie, miroir=not droite)

# garnitures : derrière les joints et les baguettes, rien de l'habitacle ne se voit
garniture = box(1.20, 0.26, 4.10, 1.012).intersection(contour).difference(unary_union([Point(c, ROUE).buffer(0.365, 32) for c in ESSIEUX]))
for miroir in (False, True):
    caisse.pose(garniture, flanc, n_flanc, (0.07, 0.07, 0.08, 0.5), -0.022, miroir=miroir, maille=0.12)

# ------------------------------------------------------------------ avant, capot, toit, arrière

bord = np.stack([S, XB], 1)[::3]
bande = Polygon(np.vstack([bord, [[S[-1], XB[-1]], [S[-1], -XB[-1]]], (bord * [1, -1])[::-1]])).buffer(0)
bande = bande.intersection(box(s_de_y(BAS), -2, s_de_y(BAS, True), 2))


def av(pts):
    """Dessin vu de face : (x, y) -> (s, x)."""
    return Polygon([(s_de_y(y), x) for x, y in pts])


def ar(pts):
    return Polygon([(s_de_y(y, True), x) for x, y in pts])


def sym(p):
    return unary_union([p, affinity.scale(p, 1, -1, origin=(0, 0))])


d = Dessin(bande, LAQUE)
# calandre : trapèze sombre à lames, jonc chromé, écusson uni
d.ajoute("caisse", arrondi(av([(-0.515, 0.738), (0.515, 0.738), (0.415, 0.590), (-0.415, 0.590)]), 0.012), NOIR, -0.010)
for y in (0.612, 0.642, 0.672, 0.702):
    l = 0.415 + (y - 0.590) * 0.66
    d.ajoute("caisse", av([(-l, y + 0.015), (l, y + 0.015), (l - 0.008, y), (-l + 0.008, y)]), (0.20, 0.21, 0.23, 0.75), 0.004)
d.ajoute("caisse", av([(-0.535, 0.776), (0.535, 0.776), (0.512, 0.742), (-0.512, 0.742)]), CHROME, 0.008)
d.ajoute("caisse", arrondi(av([(-0.066, 0.742), (0.066, 0.742), (0.050, 0.672), (0.0, 0.652), (-0.050, 0.672)]), 0.006), CHROME, 0.018)
# optiques
d.ajoute("phares", sym(av([(0.555, 0.776), (0.95, 0.776), (0.95, 0.590), (0.445, 0.590)])).intersection(bande), OPTIQUE, 0.004)
d.ajoute("caisse", trait([(s_de_y(0.578), -1), (s_de_y(0.578), 1)]).intersection(bande), JOINT)
# bouclier : prise d'air, antibrouillards
d.ajoute("caisse", arrondi(av([(-0.505, 0.455), (0.505, 0.455), (0.415, 0.285), (-0.415, 0.285)]), 0.015), NOIR, -0.012)
for y in (0.315, 0.350, 0.385, 0.420):
    l = 0.415 + (y - 0.285) * 0.48
    d.ajoute("caisse", av([(-l, y + 0.006), (l, y + 0.006), (l, y), (-l, y)]), GRIS, 0.0)
d.ajoute("caisse", arrondi(sym(av([(0.565, 0.455), (0.735, 0.475), (0.725, 0.300), (0.500, 0.300)])), 0.012).intersection(bande), GRIS, -0.006)
d.ajoute("caisse", sym(Point(s_de_y(0.385), 0.625).buffer(0.040)), CHROME, 0.004)
# capot, auvent, pare-brise
d.ajoute("caisse", sym(trait([(s_de_u(0.21), 0.56), (s_de_u(0.32), 0.665), (s_de_u(0.70), 0.715), (s_de_u(1.12), 0.735)])), JOINT)
d.ajoute("caisse", trait([(s_de_y(0.795), -0.56), (s_de_y(0.795), 0.56)]), JOINT)
auvent = Polygon([(s_de_u(1.10), -0.73), (s_de_u(1.075), 0), (s_de_u(1.10), 0.73), (s_de_u(1.215), 0.72), (s_de_u(1.215), -0.72)])
d.ajoute("caisse", auvent, NOIR, -0.004)
brise = arrondi(Polygon([(s_de_u(1.20), -0.715), (s_de_u(1.20), 0.715), (s_de_u(1.905), 0.575), (s_de_u(1.905), -0.575)]), 0.03)
d.ajoute("caisse", brise.buffer(0.018), NOIR, -0.002)
d.ajoute("vitres", brise.buffer(-0.012), VERRE, -0.004)
# toit : gouttières
d.ajoute("caisse", sym(trait([(s_de_u(2.0), 0.575), (s_de_u(2.4), 0.585), (s_de_u(4.18), 0.575)], 0.007)), JOINT)
# portes battantes : la gauche est la plus large
JOUR = 0.115
d.ajoute("caisse", ar([(-0.95, 1.500), (0.95, 1.500), (0.95, 1.062), (-0.95, 1.062)]).intersection(bande).difference(ar([(-0.60, 1.6), (0.60, 1.6), (0.60, 0.9), (-0.60, 0.9)])), NOIR, 0.001)
d.ajoute("feux", sym(ar([(0.665, 1.055), (0.95, 1.055), (0.95, 0.615), (0.690, 0.615)])).intersection(bande), ROUGE, 0.007)
for a, b in ((-0.600, JOUR - 0.018), (JOUR + 0.018, 0.600)):
    g = arrondi(ar([(a, 1.440), (b, 1.440), (b, 1.030), (a, 1.030)]), 0.045)
    d.ajoute("caisse", g.buffer(0.012), NOIR, -0.001)
    d.ajoute("vitres", g, VERRE, 0.001)
for x in (-0.655, 0.655, JOUR):
    d.ajoute("caisse", trait([(s_de_y(1.500, True), x), (s_de_y(0.612, True), x)]), JOINT)
d.ajoute("caisse", trait([(s_de_y(1.500, True), -0.655), (s_de_y(1.500, True), 0.655)]), JOINT)
d.ajoute("caisse", trait([(s_de_y(0.612, True), -0.9), (s_de_y(0.612, True), 0.9)], 0.006).intersection(bande), JOINT)
d.ajoute("stop", arrondi(ar([(-0.375, 1.490), (-0.180, 1.490), (-0.180, 1.462), (-0.375, 1.462)]), 0.008), ROUGE, 0.010)
d.ajoute("caisse", ar([(-0.62, 0.605), (0.62, 0.605), (0.62, 0.590), (-0.62, 0.590)]), GRIS, 0.004)
d.ajoute("feux", sym(ar([(0.46, 0.400), (0.64, 0.400), (0.64, 0.360), (0.46, 0.360)])), ROUGE, 0.004)
for piece, forme, col, saillie in d.couches:
    pieces[piece].pose(forme, ceinture, n_ceinture, col, saillie)


def sur(s, x, h=0.0):
    p, n = ceinture(np.array([s]), np.array([float(x)])), n_ceinture(np.array([s]), np.array([float(x)]))
    return (p + n * h)[0]


# --- détail des optiques : projecteur, clignotant ; feux : cabochon blanc du recul, feu stop
for sg in (-1, 1):
    for x, y, r in ((0.60, 0.690, 0.056), (0.725, 0.690, 0.046)):
        s = s_de_y(y)
        disque = Point(s, x * sg).buffer(r, 20)
        pieces["phares"].pose(disque.intersection(bande), ceinture, n_ceinture, (0.56, 0.60, 0.65, 1.0), 0.010, maille=0.05)
        pieces["caisse"].pose(disque.buffer(0.009).difference(disque).intersection(bande), ceinture, n_ceinture, (0.33, 0.35, 0.38, 0.75), 0.009, maille=0.05)
    n0 = lambda a, b: n_flanc(a, b)
    caisse.pose(Polygon([(0.36, 0.640), (0.46, 0.685), (0.525, 0.785), (0.44, 0.785)]).intersection(contour), flanc, n0, ORANGE, 0.008, miroir=sg < 0)
    for piece, y0, y1, col in (("recul", 0.700, 0.800, BLANC), ("stop", 0.880, 1.030, ROUGE)):
        pieces[piece].pose(ar([(0.700 * sg, y1), (0.95 * sg, y1), (0.95 * sg, y0), (0.705 * sg, y0)]).intersection(bande), ceinture, n_ceinture, col, 0.012)
        pieces[piece].pose(Polygon([(4.26, y1), (4.5, y1), (4.5, y0), (4.28, y0)]).intersection(contour), flanc, n0, col, 0.012, miroir=sg < 0)

# --- barre de préhension et serrure des portes arrière, rebord de plaque
sb = s_de_y(0.905, True)
pts = np.array([sur(sb, x, 0.022 if abs(x) < 0.44 else 0.004) for x in np.linspace(-0.47, 0.50, 24)])
caisse.tube(pts, 0.030, GRIS, 10, 1.0)
caisse.boite(sur(sb, -0.02, 0.054), (0.16, 0.030, 0.014), NOIR, rond=0.5)

# --- essuie-glaces
for x0, x1, u0, u1 in ((-0.50, 0.08, 1.205, 1.285), (0.10, 0.62, 1.205, 1.275)):
    s0, s1 = s_de_u(u0), s_de_u(u1)
    caisse.tube([sur(s_de_u(1.19), x1 - 0.02, 0.012), sur((s0 + s1) / 2, (x0 + x1) / 2, 0.030)], 0.008, NOIR, 6)
    caisse.tube([sur(s0 + (s1 - s0) * t, x0 + (x1 - x0) * t, 0.012) for t in np.linspace(0, 1, 8)], 0.0075, NOIR, 6)
caisse.tube([sur(s_de_y(1.045, True), -0.33, 0.02), sur(s_de_y(1.10, True), -0.50, 0.02)], 0.009, NOIR, 6)
caisse.tube([sur(s_de_y(1.055, True), -0.13, 0.014), sur(s_de_y(1.115, True), -0.56, 0.014)], 0.007, NOIR, 6)

# --- barres de toit sur leurs pieds, antenne
for sg in (-1, 1):
    b = []
    for t in np.linspace(0, 1, 25):
        u = 2.12 + t * 1.98
        h = 0.062 * min(1.0, np.sin(np.pi * t) * 5.0) ** 0.7 if 0 < t < 1 else 0.0
        b.append(sur(s_de_u(u), sg * (0.545 + 0.012 * np.sin(np.pi * t)), h))
    caisse.tube(b, 0.0165, ALU, 10)
    caisse.boite(sur(s_de_u(3.11), sg * 0.557, 0.030), (0.026, 0.060, 0.075), ALU, rond=0.6)
caisse.tube([sur(s_de_u(2.10), 0, 0.0), sur(s_de_u(2.10), 0, 0.02) + [0, 0.02, 0.02], sur(s_de_u(2.10), 0, 0) + [0, 0.20, 0.20]], [0.010, 0.006, 0.003], NOIR, 6)

# --- poignées, rétroviseurs
for sg in (-1, 1):
    for u in (2.235, 3.085):
        y = 0.855
        x = float(largeur(np.array([u]), np.array([y]))[0])
        caisse.pose(Point(u, y).buffer(0.042), flanc, n_flanc, (0.010, 0.028, 0.14, 1.0), 0.002, miroir=sg < 0, maille=0.05)
        caisse.boite((sg * (x + 0.010), y + 0.010, u - CENTRE), (0.028, 0.030, 0.125), LAQUE, rond=0.6)
    x = float(largeur(np.array([1.50]), np.array([1.03]))[0])
    caisse.boite((sg * (x + 0.02), 1.030, 1.545 - CENTRE), (0.12, 0.035, 0.07), NOIR, rond=0.6)
    caisse.boite((sg * (x + 0.120), 1.085, 1.525 - CENTRE), (0.205, 0.150, 0.110), LAQUE, rond=0.55)
    caisse.boite((sg * (x + 0.120), 1.085, 1.575 - CENTRE), (0.180, 0.126, 0.030), NOIR, rond=0.45)
    caisse.boite((sg * (x + 0.120), 1.085, 1.588 - CENTRE), (0.158, 0.104, 0.010), (0.55, 0.62, 0.70, 0.75), rond=0.35)
    # passages de roue et bavettes
    for c in ESSIEUX:
        t = np.linspace(-0.35, np.pi + 0.35, 20)
        arc = np.stack([np.zeros_like(t), ROUE + 0.358 * np.sin(t), c - CENTRE + 0.358 * np.cos(t)], 1)
        n = np.stack([np.zeros_like(t), -np.sin(t), -np.cos(t)], 1)
        xs = [float(largeur(np.array([a[2] + CENTRE]), np.array([max(a[1], 0.2)]))[0]) for a in arc]
        p = np.vstack([arc + [[sg * x, 0, 0] for x in xs], arc + [sg * 0.50, 0, 0]])
        caisse.tri(p, np.vstack([n, n]), NOIR, [q for i in range(19) for q in ((i, i + 1, i + 20), (i + 1, i + 21, i + 20))])
        caisse.tri(np.vstack([arc + [sg * 0.50, 0, 0], [[sg * 0.50, ROUE, c - CENTRE]]]), np.tile([sg, 0, 0], (21, 1)), NOIR, [(i, i + 1, 20) for i in range(19)])

# --- dessous, moteur masqué, échappement
caisse.boite((0, 0.270, 0.0), (0.90, 0.05, 3.80), NOIR)
caisse.boite((0, 0.270, 0.0), (1.60, 0.05, 2.12), NOIR)
caisse.boite((0, 0.300, 4.10 - CENTRE), (1.20, 0.05, 0.30), NOIR)
caisse.boite((0, 0.62, 1.12 - CENTRE), (1.30, 0.75, 0.04), NOIR)
caisse.tube([(0.42, 0.235, 3.95 - CENTRE), (0.42, 0.225, 4.44 - CENTRE)], 0.024, ALU, 10)

# ------------------------------------------------------------------ habitacle

caisse.boite((0, 0.30, 2.60 - CENTRE), (1.50, 0.05, 3.10), (0.07, 0.07, 0.08, 0.5))
caisse.boite((0, 0.90, 1.47 - CENTRE), (1.50, 0.24, 0.50), GRIS, rond=0.45)
caisse.boite((-0.37, 1.005, 1.62 - CENTRE), (0.42, 0.12, 0.24), NOIR, rond=0.6)
caisse.boite((0.02, 0.70, 1.68 - CENTRE), (0.27, 0.42, 0.14), (0.42, 0.43, 0.46, 0.5), rond=0.4)
caisse.boite((0, 0.42, 2.05 - CENTRE), (0.18, 0.20, 0.80), GRIS, rond=0.4)
caisse.tube([(0, 0.50, 1.90 - CENTRE), (0, 0.68, 1.93 - CENTRE)], [0.012, 0.022], NOIR, 8)
for x in (-0.445, -0.295):      # deux cadrans blancs, derrière le volant
    t = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    c = np.array([x, 1.010, 1.742 - CENTRE])
    p = np.vstack([c, c + np.stack([0.052 * np.cos(t), 0.050 * np.sin(t), -0.012 * np.sin(t)], 1)])
    pieces["compteurs"].tri(p, np.tile([0, 0.25, 0.97], (21, 1)), (0.85, 0.86, 0.84, 0.5), [(0, i + 1, (i + 1) % 20 + 1) for i in range(20)])


def incline(a):
    return np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])


def siege(x, u, l=0.50):
    caisse.boite((x, 0.475, u - CENTRE), (l, 0.17, 0.52), TISSU, incline(-0.12), 0.45)
    caisse.boite((x, 0.790, u + 0.305 - CENTRE), (l, 0.62, 0.15), TISSU, incline(0.22), 0.45)
    if l < 0.6:
        caisse.boite((x, 1.180, u + 0.400 - CENTRE), (0.25, 0.17, 0.10), TISSU, incline(0.15), 0.55)


siege(-0.36, 2.13)
siege(0.36, 2.13)
siege(0.0, 3.10, 1.28)
for x in (-0.42, 0.42):
    caisse.boite((x, 1.150, 3.50 - CENTRE), (0.25, 0.15, 0.09), TISSU, incline(0.15), 0.55)
caisse.boite((0, 0.62, 3.92 - CENTRE), (1.10, 0.60, 0.50), (0.07, 0.07, 0.08, 0.5), rond=0.3)
caisse.boite((0, 1.385, 1.90 - CENTRE), (0.21, 0.055, 0.025), NOIR, rond=0.5)

# --- volant, au repère de son moyeu : la jante est dans le plan xy
v = pieces["volant"]
t = np.linspace(0, 2 * np.pi, 33)
v.tube(np.stack([0.185 * np.cos(t), 0.185 * np.sin(t), 0 * t], 1), 0.016, NOIR, 8)
v.boite((0, 0, -0.012), (0.17, 0.135, 0.05), GRIS, rond=0.6)
for a in (0.12, np.pi - 0.12, -np.pi / 2 - 0.42, -np.pi / 2 + 0.42):
    v.tube([(0.06 * np.cos(a), 0.06 * np.sin(a), -0.010), (0.180 * np.cos(a), 0.180 * np.sin(a), 0)], [0.020, 0.016], GRIS, 6)

# ------------------------------------------------------------------ roue : pneu et enjoliveur à sept larges branches

r = pieces["roue"]
R = 0.3105
r.tour([(-0.080, 0.200), (-0.092, 0.225), (-0.095, 0.262), (-0.082, 0.297), (-0.062, R), (0.062, R), (0.082, 0.297), (0.095, 0.262), (0.092, 0.225), (0.080, 0.200)], NOIR, 40, interieur=np.array([[[0, 0, 0]]]))
for x in (-0.040, 0.0, 0.040):      # rainures de la bande de roulement
    r.tour([(x - 0.005, R + 0.0006), (x + 0.005, R + 0.0006)], (0.012, 0.012, 0.015, 0.5), 40)
r.tour([(0.030, 0.0), (0.045, 0.10), (0.060, 0.195)], (0.05, 0.05, 0.06, 0.5), 32, interieur=np.array([[[-1.0, 0, 0]]]))
r.tour([(0.078, 0.176), (0.090, 0.186), (0.092, 0.196), (0.080, 0.205)], ALU, 40, interieur=np.array([[[0.0, 0, 0]]]))
r.tour([(0.090, 0.001), (0.089, 0.030), (0.080, 0.046)], ALU, 24, interieur=np.array([[[-1.0, 0, 0]]]))
for i in range(7):
    a = i * 2 * np.pi / 7
    p = []
    for q, demi in ((0.036, 0.34), (0.085, 0.25), (0.135, 0.265), (0.182, 0.315)):
        x = 0.083 - 0.010 * (q / 0.18) ** 2 + 0.012 * lisse(0.12, 0.19, q)
        p.append([(x - (0.012 if abs(k) == 1 else 0.0), q * np.cos(a + k * demi), q * np.sin(a + k * demi)) for k in (-1, -0.85, -0.3, 0.3, 0.85, 1)])
    r.grille(p, ALU, dehors=np.array([[[-1.0, 0, 0]]]))
r.tour([(-0.080, 0.205), (-0.060, 0.0)], NOIR, 24, interieur=np.array([[[1.0, 0, 0]]]))


# ------------------------------------------------------------------ écriture

def ecrire():
    data, vues, acces, mailles, noeuds = b"", [], [], [], []

    def ajoute(a, genre, cible, bornes=False):
        nonlocal data
        vues.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes, "target": cible})
        x = {"bufferView": len(vues) - 1, "componentType": 5126 if a.dtype == np.float32 else 5125, "count": len(a), "type": genre}
        if bornes:
            x |= {"min": a.min(0).tolist(), "max": a.max(0).tolist()}
        acces.append(x)
        data += a.tobytes()
        return len(acces) - 1

    total = 0
    for nom, m in pieces.items():
        p, n, c = (np.vstack(q).astype(np.float32) for q in (m.p, m.n, m.c))
        t = np.vstack(m.t).astype(np.uint32)
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
        assert np.isfinite(p).all() and np.isfinite(n).all(), nom
        total += len(t)
        mailles.append({"name": nom, "primitives": [{"attributes": {"POSITION": ajoute(p, "VEC3", 34962, True), "NORMAL": ajoute(n, "VEC3", 34962),
                        "COLOR_0": ajoute(c, "VEC4", 34962)}, "indices": ajoute(t.reshape(-1, 1), "SCALAR", 34963)}]})
        noeuds.append({"name": nom, "mesh": len(mailles) - 1})
        print(f"{nom} : {len(t)} triangles, {p.min(0).round(2)} à {p.max(0).round(2)}")
    doc = json.dumps({"asset": {"version": "2.0", "generator": "Grand Domaine"}, "scene": 0, "scenes": [{"nodes": list(range(len(noeuds)))}],
                      "nodes": noeuds, "meshes": mailles, "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(data)}]}).encode()
    doc += b" " * (-len(doc) % 4)
    SORTIE.parent.mkdir(parents=True, exist_ok=True)
    SORTIE.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(doc) + len(data)) + struct.pack("<II", len(doc), 0x4E4F534A) + doc
                       + struct.pack("<II", len(data), 0x004E4942) + data)
    print(f"{total} triangles, {SORTIE.stat().st_size // 1024} Ko")


ecrire()
