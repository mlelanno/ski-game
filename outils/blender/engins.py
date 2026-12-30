"""Engins de station aux cotes de vrais modèles (sources : game/data/materiel.json, famille « engins »).

PistenBully 600, TechnoAlpin TT10 et TL8 7 m, Ski-Doo Skandic. Sculptés à la main d'après les cotes
publiées ; aucun fichier du constructeur n'est repris. Avant vers +z, y = 0 à la surface de la neige.
"""
import math

import numpy as np

from atelier import BETON, FIXE, LAMPE, NEIGE_COL, P, TEINTE_B, VERRE, VITRE, rot
from moulage import ACIER_M, GALVA_M, GOMME_M, PEINT_M, TOILE_M, Forme, clair, de, fonce, mele

UNI = (1, 1, 1)
NOIR = de(mele(P["INK"], (0, 0, 0), 0.45), PEINT_M)
CAOUTCHOUC = de(mele(P["INK"], (0, 0, 0), 0.3), GOMME_M)
SOMBRE = de(mele(P["STEEL"], P["INK"], 0.65), ACIER_M)
CLAIR = de(mele(P["STEEL"], P["PAPER"], 0.45), GALVA_M)
JAUNE = de(P["YELLOW"], PEINT_M)
BLEU = de(P["BLEUE"], GOMME_M)
COTE = rot("y", -90)  # profil (x, y) -> (z, y)


def _enveloppe(cercles, pas=10) -> list[np.ndarray]:
    """Contour convexe tendu autour de cercles (z, y, rayon) : une chenille sur ses roues."""
    pts = sorted({(round(z + r * math.cos(math.radians(a)), 4), round(y + r * math.sin(math.radians(a)), 4))
                  for z, y, r in cercles for a in range(0, 360, pas)})

    def moitie(q):
        h = []
        for p in q:
            while len(h) > 1 and (h[-1][0] - h[-2][0]) * (p[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (p[0] - h[-2][0]) <= 0:
                h.pop()
            h.append(p)
        return h[:-1]
    return [np.array(p) for p in moitie(pts) + moitie(pts[::-1])]


def _chenille(f, x0, x1, roues, ep, pas, barrette, col=CLAIR, fermee=False) -> None:
    """Bande de caoutchouc entre x0 et x1, avec ses barrettes."""
    c = _enveloppe(roues)
    n = len(c)
    m = sum(c) / n
    dedans = [p + (m - p) / np.linalg.norm(m - p) * ep for p in c]
    for i in range(n):
        j = (i + 1) % n
        for q in (c, dedans):
            f.quad((x0, q[i][1], q[i][0]), (x1, q[i][1], q[i][0]), (x1, q[j][1], q[j][0]), (x0, q[j][1], q[j][0]), CAOUTCHOUC, neige=0.5)
        for x in (x0, x1):
            f.quad((x, c[i][1], c[i][0]), (x, c[j][1], c[j][0]), (x, dedans[j][1], dedans[j][0]), (x, dedans[i][1], dedans[i][0]), CAOUTCHOUC, neige=0.2)
            if fermee:
                f.tri((x, m[1], m[0]), (x, c[i][1], c[i][0]), (x, c[j][1], c[j][0]), CAOUTCHOUC, neige=0)
    reste = 0.0
    for i in range(n):
        a, b = c[i], c[(i + 1) % n]
        l = np.linalg.norm(b - a)
        d = (b - a) / max(l, 1e-6)
        dehors = np.array((d[1], -d[0])) * barrette * 0.5
        while reste < l:
            p = a + d * reste + dehors
            f.poutre((x0 + 0.02, p[1], p[0]), (x1 - 0.02, p[1], p[0]), 0.045, barrette, col, neige=0.5, haut=(0, dehors[1], dehors[0]), ch=0)
            reste += pas
        reste -= l


def _roue(f, x, y, z, ray, large) -> None:
    f.tour((x - large / 2, y, z), [(ray * 0.62, 0.02), (ray * 0.94, 0), (ray, 0.025), (ray, large - 0.025), (ray * 0.94, large), (ray * 0.62, large - 0.02)], 18, CAOUTCHOUC, r=rot("z", -90), neige=0, bouts=False)
    for s in (0.03, large - 0.03):
        f.tour((x - large / 2 + s, y, z), [(ray * 0.64, 0), (ray * 0.3, 0.012), (ray * 0.12, 0.03)], 14, CLAIR, r=rot("z", -90), neige=0)


def dameuse(formes) -> None:
    """PistenBully 600 : 8,92 m avec lame et fraise, 4,21 m sur chenilles, 2,88 m de haut."""
    f = Forme("dameuse")
    formes.append(f)
    roues = [(2.02, 0.66, 0.42), (-2.02, 0.70, 0.44), (-1.45, 0.42, 0.38), (0, 0.42, 0.38), (1.45, 0.42, 0.38)]
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.455, s * 2.105))
        _chenille(f, x0, x1, roues, 0.035, 0.19, 0.055)
        for z in (-1.4, -0.7, 0.0, 0.7, 1.4):
            for x in (s * 0.78, s * 1.72):
                _roue(f, x, 0.42, z, 0.34, 0.16)
        for x in (s * 0.78, s * 1.72):
            _roue(f, x, 0.66, 2.02, 0.37, 0.16)
            f.tour((x - 0.05, 0.70, -2.02), [(0.38, 0), (0.38, 0.1)], 18, SOMBRE, r=rot("z", -90), neige=0)
            for k in range(11):  # barbotin denté
                a = k * 2 * math.pi / 11
                f.boite((x, 0.70 + 0.385 * math.sin(a), -2.02 + 0.385 * math.cos(a)), (0.09, 0.05, 0.09), SOMBRE, neige=0, ch=0, r=rot("x", -math.degrees(a)))
        f.boite((s * 0.47, 0.62, 0), (0.12, 0.26, 3.7), SOMBRE, neige=0)
    f.boite((0, 0.72, -0.05), (0.88, 0.72, 4.3), SOMBRE, neige=0.2, ch=0.05)
    # caisse et garde-boue, 2,50 m de large
    f.boite((0, 1.23, -0.12), (2.50, 0.13, 4.45), NOIR, neige=0.35, ch=0.03)
    for s in (-1, 1):
        f.boite((s * 1.24, 1.235, -0.12), (0.05, 0.16, 4.47), UNI, TEINTE_B, 0.1, ch=0.012)
        f.boite((s * 0.98, 1.306, 1.35), (0.42, 0.03, 0.9), SOMBRE, neige=0.5)
    # capot moteur derrière la cabine
    f.boite((0, 1.60, -0.62), (2.14, 0.66, 0.86), UNI, TEINTE_B, 0.15, ch=0.07, haut=0.97)
    for s in (-1, 1):
        for i in range(7):
            f.boite((s * 1.075, 1.42 + i * 0.06, -0.62), (0.03, 0.024, 0.62), NOIR, neige=0, ch=0, r=rot("z", s * 24))
    f.tube([(-0.86, 1.8, -0.86), (-0.86, 2.62, -0.86), (-0.86, 2.74, -0.95)], 0.065, 12, CLAIR, neige=0)
    f.tube([(-0.86, 1.95, -0.86), (-0.86, 2.4, -0.86)], 0.09, 12, SOMBRE, neige=0)
    f.boite((0.84, 2.06, -0.72), (0.26, 0.34, 0.26), NOIR, neige=0.4, ch=0.05)
    f.coussin((0.0, 1.93, -0.62), 1.3, 0.72, 0.1, 4, 2)
    # plateau de charge 1,89 x 1,92 m et ses ridelles
    f.boite((0, 1.34, -1.72), (1.89, 0.07, 1.30), CLAIR, neige=0.6)
    for s in (-1, 1):
        f.poutre((s * 0.93, 1.62, -1.08), (s * 0.93, 1.62, -2.34), 0.05, 0.05, SOMBRE)
        for z in (-1.1, -1.72, -2.33):
            f.poutre((s * 0.93, 1.30, z), (s * 0.93, 1.62, z), 0.05, 0.05, SOMBRE)
    f.poutre((-0.93, 1.62, -2.34), (0.93, 1.62, -2.34), 0.05, 0.05, SOMBRE)
    f.coussin((0.05, 1.375, -1.7), 1.7, 1.15, 0.14, 4, 3)
    # cabine : base, ceinture, vitrages galbés, toit
    plan = lambda l, ar, av, nez: [(-l, ar), (l, ar), (l, av), (l * 0.70, av + nez), (-l * 0.70, av + nez), (-l, av)]
    niveaux = [(1.28, plan(1.02, -0.12, 1.30, 0.42)), (1.62, plan(1.06, -0.16, 1.38, 0.50)), (2.62, plan(0.92, -0.10, 0.92, 0.32)), (2.70, plan(0.90, -0.10, 0.88, 0.30))]
    A = [[np.array((x, y, z)) for x, z in q] for y, q in niveaux]
    f.peau(A[:2], UNI, TEINTE_B, 0.1)
    f.peau([[p + (0, 0.004, 0) for p in A[1]], *A[2:]], NOIR, neige=0)
    centre = np.array((0, 2.1, 0.6))
    for i in range(6):
        j = (i + 1) % 6
        coins = [A[1][i], A[1][j], A[2][j], A[2][i]]
        m = sum(coins) / 4
        large = np.linalg.norm(coins[1] - coins[0])
        kx, ky = 1 - 0.11 / large, 0.91
        u, v = (coins[1] - coins[0] + coins[2] - coins[3]) / 2, (coins[3] - coins[0] + coins[2] - coins[1]) / 2
        n = np.cross(u, v)
        n /= np.linalg.norm(n)
        n = n if n @ (m - centre) > 0 else -n
        q = []
        for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            p = m + u * 0.5 * a * kx + v * 0.5 * b * ky
            p = p + (u / np.linalg.norm(u)) * (-a * b) * (np.linalg.norm(coins[1] - coins[0]) - np.linalg.norm(coins[2] - coins[3])) * 0.25 * kx
            q.append(p + n * 0.012)
        f.quad(*q, VERRE, VITRE, 0)
    f.boite((0, 2.77, 0.42), (1.86, 0.13, 1.34), UNI, TEINTE_B, 0.15, ch=0.05, haut=0.95)
    f.coussin((0, 2.82, 0.36), 1.62, 1.1, 0.1, 4, 3)
    f.boite((0, 2.74, 1.16), (1.62, 0.10, 0.12), NOIR, neige=0.2)
    for x in (-0.68, -0.42, 0.42, 0.68):  # phares de travail
        f.tour((x, 2.74, 1.20), [(0.085, 0), (0.09, 0.05), (0.075, 0.06)], 12, NOIR, r=rot("x", 90), neige=0)
        f.tour((x, 2.74, 1.262), [(0.072, 0), (0.05, 0.012)], 12, clair(JAUNE, 0.7), LAMPE, r=rot("x", 90))
    f.tour((0.62, 2.83, -0.08), [(0.065, 0), (0.065, 0.02), (0.055, 0.03)], 12, NOIR)
    f.tour((0.62, 2.855, -0.08), [(0.052, 0), (0.052, 0.09), (0.03, 0.115)], 12, P["ITINERAIRE"], LAMPE)
    f.tube([(-0.7, 2.8, -0.05), (-0.72, 3.0, -0.12)], 0.006, 6, NOIR, neige=0)
    for s in (-1, 1):
        f.tube([(s * 0.36, 1.72, 1.90), (s * 0.05, 2.32, 1.50)], 0.012, 6, NOIR, neige=0)  # essuie-glaces
        f.tube([(s * 0.98, 1.95, 1.22), (s * 1.34, 2.02, 1.40), (s * 1.34, 2.1, 1.40)], 0.018, 8, NOIR, neige=0)
        f.boite((s * 1.34, 2.16, 1.40), (0.2, 0.36, 0.08), NOIR, neige=0.3, ch=0.025)
        f.boite((s * 1.34, 2.16, 1.355), (0.16, 0.31, 0.006), VERRE, VITRE, 0, ch=0)
        f.poutre((s * 1.025, 1.33, 0.62), (s * 0.99, 2.6, 0.55), 0.02, 0.03, NOIR, neige=0)  # montant de porte
        f.boite((s * 1.065, 1.72, 0.80), (0.03, 0.04, 0.16), CLAIR, neige=0)
        f.tube([(s * 1.14, 1.34, -0.02), (s * 1.14, 2.3, -0.06), (s * 1.0, 2.36, -0.06)], 0.018, 8, JAUNE, neige=0)
        f.boite((s * 1.2, 0.98, 1.98), (0.34, 0.03, 0.3), CLAIR, neige=0.4)
        f.boite((s * 0.86, 1.46, 1.66), (0.2, 0.13, 0.05), clair(JAUNE, 0.7), LAMPE, r=rot("y", s * 25), ch=0.02)
    # porte-outil et lame de 5,25 m, haute de 1,17 m
    f.boite((0, 0.62, 2.5), (1.5, 0.5, 0.35), SOMBRE, neige=0.3, ch=0.05)
    for s in (-1, 1):
        f.poutre((s * 0.42, 0.55, 2.2), (s * 0.62, 0.52, 3.38), 0.16, 0.2, SOMBRE, neige=0.4)
        f.tube([(s * 0.22, 1.0, 2.25), (s * 0.27, 0.93, 2.8)], 0.06, 12, SOMBRE, neige=0.4)
        f.tube([(s * 0.27, 0.93, 2.8), (s * 0.32, 0.86, 3.4)], 0.034, 12, CLAIR, neige=0)
        f.tube([(s * 0.9, 0.7, 3.32), (s * 1.75, 0.62, 3.50)], 0.045, 12, CLAIR, neige=0.3)
    creux = [(0.0, 0.40), (0.12, 0.28), (0.32, 0.16), (0.56, 0.10), (0.80, 0.13), (1.02, 0.24), (1.12, 0.33)]
    large, aile, avance = 1.92, 2.625, 0.42
    bord = lambda s, k: (s * (large if k == 0 else aile), 3.42 + (0 if k == 0 else avance))
    for (y0, z0), (y1, z1) in zip(creux, creux[1:]):
        for ep in (0.0, -0.05):
            f.quad((-large, y0, 3.42 + z0 + ep), (large, y0, 3.42 + z0 + ep), (large, y1, 3.42 + z1 + ep), (-large, y1, 3.42 + z1 + ep), UNI, TEINTE_B, 0.1)
            for s in (-1, 1):
                (xa, za), (xb, zb) = bord(s, 0), bord(s, 1)
                f.quad((xa, y0, za + z0 + ep), (xb, y0, zb + z0 + ep), (xb, y1, zb + z1 + ep), (xa, y1, za + z1 + ep), UNI, TEINTE_B, 0.1)
        for s in (-1, 1):
            xb, zb = bord(s, 1)
            f.quad((xb, y0, zb + z0), (xb, y0, zb + z0 - 0.05), (xb, y1, zb + z1 - 0.05), (xb, y1, zb + z1), UNI, TEINTE_B, 0)
    lame = [(-aile, 3.42 + avance), (-large, 3.42), (large, 3.42), (aile, 3.42 + avance)]
    for (xa, za), (xb, zb) in zip(lame, lame[1:]):
        f.poutre((xa, 1.13, za + 0.30), (xb, 1.13, zb + 0.30), 0.10, 0.08, NOIR, neige=0.6)
        f.poutre((xa, 0.02, za + 0.40), (xb, 0.02, zb + 0.40), 0.05, 0.10, CLAIR, neige=0)
        f.poutre((xa, 0.52, za + 0.02), (xb, 0.52, zb + 0.02), 0.12, 0.14, SOMBRE, neige=0.4)
    for s in (-1, 1):
        for y in (0.3, 0.85):
            f.tube([(s * large, y - 0.1, 3.52), (s * large, y + 0.1, 3.52)], 0.045, 12, SOMBRE, neige=0)
        f.tube([(s * 2.58, 1.12, 4.12), (s * 2.58, 1.9, 4.12)], 0.012, 8, de(P["ITINERAIRE"], PEINT_M), neige=0)
    # fraise de 5,48 m et peigne lisseur
    f.poutre((0, 0.78, -2.1), (0, 0.62, -3.15), 0.34, 0.16, SOMBRE, neige=0.4)
    for s in (-1, 1):
        f.tube([(s * 0.35, 1.08, -2.2), (s * 0.45, 0.78, -3.1)], 0.04, 12, CLAIR, neige=0.3)
        x0, x1 = s * 0.05, s * 2.74
        f.tube([(x0, 0.28, -3.35), (x1, 0.28, -3.35)], 0.13, 12, SOMBRE, neige=0)
        for k in range(20):
            a = k * 2.4
            f.boite((s * (0.15 + k * 0.132), 0.28 + 0.16 * math.sin(a), -3.35 + 0.16 * math.cos(a)), (0.03, 0.09, 0.05), CLAIR, neige=0, ch=0, r=rot("x", -math.degrees(a) + 90))
        capot = [(-0.36, 0.34), (-0.28, 0.52), (-0.08, 0.60), (0.16, 0.58), (0.32, 0.42)]
        for (z0, y0), (z1, y1) in zip(capot, capot[1:]):
            f.quad((x0, y0, -3.35 + z0), (x1, y0, -3.35 + z0), (x1, y1, -3.35 + z1), (x0, y1, -3.35 + z1), UNI, TEINTE_B, 0.5)
        f.profil((x1, 0, -3.35), [*capot, (0.3, 0.2), (-0.34, 0.2)], -0.02, 0.02, NOIR, neige=0, r=COTE)
        for k in range(9):  # bavettes du peigne
            a, b = s * (0.06 + k * 0.298), s * (0.06 + (k + 1) * 0.298 - 0.02)
            f.quad((a, 0.36, -3.70), (b, 0.36, -3.70), (b, 0.05, -4.16), (a, 0.05, -4.16), CAOUTCHOUC, neige=0.2)
            f.quad((a, 0.05, -4.16), (b, 0.05, -4.16), (b, 0.0, -4.62), (a, 0.0, -4.62), CAOUTCHOUC, neige=0.2)
        f.poutre((x0, 0.38, -3.72), (x1, 0.38, -3.72), 0.07, 0.05, SOMBRE, neige=0.5)
    f.coussin((0, 0.585, -3.36), 5.1, 0.36, 0.09, 9, 1)


def canon(formes) -> None:
    """TechnoAlpin TT10 : turbine sur mât, 4,10 m de haut, 24 buses et 8 nucléateurs."""
    f = Forme("enneigeur_canon")
    formes.append(f)
    f.boite((0, 0.0, 0), (1.1, 0.9, 1.1), de(BETON, FIXE), ch=0.05)
    f.tour((0, 0.43, 0), [(0.27, 0), (0.27, 0.035), (0.14, 0.05)], 20, CLAIR, neige=0.5)
    for k in range(8):
        a = k * math.pi / 4
        f.tube([(0.22 * math.cos(a), 0.45, 0.22 * math.sin(a)), (0.22 * math.cos(a), 0.51, 0.22 * math.sin(a))], 0.018, 6, CLAIR, neige=0.3)
    f.tube([(0, 0.4, 0), (0, 2.72, 0)], 0.115, 18, CLAIR, neige=0.1)
    f.tour((0, 2.70, 0), [(0.17, 0), (0.19, 0.03), (0.19, 0.14), (0.15, 0.17)], 20, SOMBRE, neige=0.3)
    # berceau
    f.boite((0, 2.92, 0), (1.12, 0.10, 0.22), SOMBRE, neige=0.3, ch=0.03)
    for s in (-1, 1):
        f.profil((s * 0.55, 0, 0), [(-0.11, 2.9), (0.11, 2.9), (0.08, 3.62), (-0.08, 3.62)], -0.03, 0.03, SOMBRE, neige=0.2, r=COTE)
        f.tour((s * 0.57, 3.52, 0), [(0.08, 0), (0.08, 0.05), (0.05, 0.06)], 12, CLAIR, r=rot("z", -90 * s), neige=0)
    q = rot("x", 66)  # l'axe du fût monte de 24 degrés vers l'avant
    c = np.array((0, 3.52, 0))
    lieu = lambda v: tuple(c + q @ np.array(v, float))
    f.tour(c, [(0.44, -0.86), (0.49, -0.84), (0.50, -0.78), (0.46, -0.66), (0.445, -0.4), (0.44, 0.28)], 28, UNI, TEINTE_B, 0.25, r=q, bouts=False)
    f.tour(c, [(0.44, -0.86), (0.41, -0.7), (0.40, 0.5)], 28, NOIR, r=q, neige=0, bouts=False)
    f.tour(c, [(0.44, 0.28), (0.485, 0.31), (0.485, 0.60), (0.43, 0.74), (0.40, 0.74), (0.40, 0.5)], 28, [SOMBRE, SOMBRE, CLAIR, CLAIR, NOIR], r=q, neige=0.2, bouts=False)
    f.tour(c, [(0.10, -0.62), (0.15, -0.55), (0.16, 0.1), (0.13, 0.32), (0.03, 0.5)], 16, SOMBRE, r=q, neige=0)
    for k in range(9):  # pales
        a = k * 2 * math.pi / 9
        f.quad(*[lieu(v) for v in ((0.14 * math.cos(a), -0.42, 0.14 * math.sin(a)), (0.39 * math.cos(a + 0.1), -0.46, 0.39 * math.sin(a + 0.1)),
                 (0.39 * math.cos(a + 0.42), -0.34, 0.39 * math.sin(a + 0.42)), (0.14 * math.cos(a + 0.5), -0.28, 0.14 * math.sin(a + 0.5)))], CLAIR, neige=0)
    for k in range(5):  # grille d'aspiration
        f.tour(c, [(0.07 + k * 0.085, -0.875), (0.078 + k * 0.085, -0.865)], 24, SOMBRE, r=q, neige=0, bouts=False)
    for k in range(6):
        a = k * math.pi / 6
        f.poutre(lieu((-0.44 * math.cos(a), -0.87, -0.44 * math.sin(a))), lieu((0.44 * math.cos(a), -0.87, 0.44 * math.sin(a))), 0.008, 0.008, SOMBRE, neige=0)
    for k in range(24):  # buses en couronne
        a = k * math.pi / 12
        f.tube([lieu((r * math.cos(a), y, r * math.sin(a))) for r, y in ((0.455, 0.66), (0.475, 0.72))], 0.017, 6, de(P["YELLOW"], GALVA_M), neige=0)
    for k in range(8):
        a = (k + 0.5) * math.pi / 4
        f.tube([lieu((r * math.cos(a), y, r * math.sin(a))) for r, y in ((0.41, 0.72), (0.41, 0.79))], 0.02, 6, CLAIR, neige=0)
    f.boite((0.36, 1.95, 0), (0.42, 0.72, 0.34), UNI, TEINTE_B, 0.2, ch=0.03)  # armoire et compresseur
    f.boite((0.575, 2.02, 0), (0.012, 0.44, 0.24), NOIR, neige=0, ch=0)
    f.boite((-0.34, 2.3, 0), (0.38, 0.4, 0.42), SOMBRE, neige=0.3, ch=0.05)
    f.tube([(0.36, 1.6, 0), (0.42, 1.0, 0.1), (0.5, 0.3, 0.3), (0.9, 0.03, 0.62), (1.3, -0.08, 0.7)], 0.026, 8, CAOUTCHOUC, neige=0.4)
    f.tube([(-0.12, 2.62, -0.1), (-0.3, 1.4, -0.2), (-0.42, 0.3, -0.42), (-0.9, 0.03, -0.7), (-1.3, -0.1, -0.76)], 0.05, 12, BLEU, neige=0.5)
    f.tube([(-0.30, 2.45, 0.12), (-0.44, 2.85, 0.36), (-0.28, 3.37, 0.56)], 0.035, 8, BLEU, neige=0.2)
    f.coussin((0, 3.95, -0.12), 0.46, 0.9, 0.09, 2, 3, r=rot("x", -24))


def perche(formes) -> None:
    """TechnoAlpin TL8, tube de 7 m : 7,17 m de haut, inclinée à 15°, quatre couronnes de trois buses."""
    f = Forme("enneigeur_perche")
    formes.append(f)
    f.boite((0, 0.0, 0), (0.8, 0.8, 0.8), de(BETON, FIXE), ch=0.04)
    f.tour((0, 0.38, 0), [(0.22, 0), (0.22, 0.03), (0.1, 0.045)], 20, CLAIR, neige=0.5)
    f.tube([(0, 0.35, 0), (0, 1.22, 0)], 0.085, 14, CLAIR, neige=0.2)
    f.tour((0, 1.18, 0), [(0.12, 0), (0.13, 0.02), (0.13, 0.12), (0.10, 0.14)], 18, SOMBRE, neige=0.2)
    d = np.array((math.sin(math.radians(15)), math.cos(math.radians(15)), 0))
    a = np.array((-0.2, 0.85, 0.0))
    bout = a + d * ((7.17 - 0.85) / d[1])
    f.boite((-0.06, 1.38, 0), (0.12, 0.34, 0.16), SOMBRE, neige=0.2, ch=0.02, r=rot("z", -15))
    f.poutre(a, a + d * 1.5, 0.09, 0.07, SOMBRE, neige=0.2)
    f.tube([a + d * 0.1, a + d * 3.2, bout - d * 0.3], [0.05, 0.044, 0.034], 12, CLAIR, neige=0.35)
    for t in (1.7, 3.4, 5.0):
        f.tour(a + d * t, [(0.054, -0.03), (0.054, 0.03)], 12, SOMBRE, r=rot("z", -15), neige=0.2)
    f.tour(bout - d * 0.42, [(0.04, 0), (0.07, 0.05), (0.075, 0.38), (0.05, 0.44)], 14, CLAIR, r=rot("z", -15), neige=0.2)
    for i in range(4):
        for k in range(3):
            t = rot("z", -15) @ rot("y", k * 120 + i * 30) @ np.array((0.075, 0, 0))
            p = bout - d * (0.34 - i * 0.085)
            f.tube([p + t, p + t * 1.45], 0.018, 8, de(P["YELLOW"], GALVA_M), neige=0)
    f.tube([a + (0, 0.1, 0), (-0.05, 0.62, 0.12), (0.12, 0.42, 0.2), (0.55, 0.05, 0.5), (1.1, -0.1, 0.66)], 0.032, 10, BLEU, neige=0.5)
    f.boite((-0.27, 0.80, 0.0), (0.24, 0.42, 0.36), UNI, TEINTE_B, 0.2, ch=0.025)  # compresseur
    f.boite((-0.27, 0.80, 0.184), (0.17, 0.26, 0.01), NOIR, neige=0, ch=0)
    f.poutre((0.0, 0.62, 0), (0.24, 1.32 + 0.6, 0), 0.05, 0.05, SOMBRE, neige=0.2)
    f.coussin((-0.27, 1.01, 0), 0.23, 0.34, 0.07, 2, 1)


def motoneige(formes) -> None:
    """Ski-Doo Skandic : 3,22 m de long, 1,09 m de large, 1,51 m au pare-brise, skis écartés de 0,889 m."""
    f = Forme("motoneige")
    formes.append(f)
    _chenille(f, -0.255, 0.255, [(-1.32, 0.24, 0.20), (-0.9, 0.13, 0.12), (0.2, 0.13, 0.12), (0.42, 0.34, 0.12)], 0.02, 0.085, 0.032, CAOUTCHOUC, True)
    for s in (-1, 1):
        x = s * 0.4445
        prof = [(0.28, 0.05), (0.40, 0.025), (1.28, 0.025), (1.46, 0.08), (1.58, 0.20), (1.63, 0.33)]
        for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
            f.poutre((x, y0, z0), (x, y1, z1), 0.17, 0.028, NOIR, neige=0.5, ch=0.006)
            f.poutre((x, y0 + 0.028, z0), (x, y1 + 0.028, z1), 0.05, 0.03, NOIR, neige=0.3, ch=0)
        f.tube([(x, 0.05, 1.12), (x, 0.24, 1.38), (x, 0.33, 1.6)], 0.012, 8, NOIR, neige=0)
        f.poutre((x, 0.05, 0.86), (x, 0.36, 0.80), 0.06, 0.09, SOMBRE, neige=0.2)
        for y, z in ((0.17, 0.72), (0.17, 0.98), (0.36, 0.82)):
            f.tube([(x * 0.95, y + 0.06, z * 0.99), (s * 0.18, y + 0.14, z - 0.1)], 0.015, 8, SOMBRE, neige=0.2)
        f.tube([(x * 0.86, 0.26, 0.84), (s * 0.20, 0.62, 0.70)], 0.032, 10, JAUNE, neige=0)
        f.boite((s * 0.36, 0.30, -0.25), (0.20, 0.03, 1.25), NOIR, neige=0.5, r=rot("z", s * 5))  # marchepied
        f.boite((s * 0.455, 0.345, -0.25), (0.02, 0.06, 1.25), NOIR, neige=0.2)
    f.boite((0, 0.42, -0.5), (0.53, 0.10, 1.75), NOIR, neige=0.1, ch=0.02)  # tunnel
    section = lambda z, l, bas, haut: [np.array((x, y, z)) for x, y in ((-l * 0.7, bas), (l * 0.7, bas), (l, bas + (haut - bas) * 0.35), (l * 0.93, bas + (haut - bas) * 0.72),
                                       (l * 0.5, haut), (-l * 0.5, haut), (-l * 0.93, bas + (haut - bas) * 0.72), (-l, bas + (haut - bas) * 0.35))]
    f.peau([section(1.20, 0.13, 0.34, 0.48), section(1.12, 0.25, 0.28, 0.60), section(0.92, 0.36, 0.26, 0.76), section(0.62, 0.42, 0.26, 0.92), section(0.34, 0.40, 0.30, 0.98), section(0.12, 0.30, 0.34, 0.90)], UNI, TEINTE_B, 0.2)
    f.peau([section(1.205, 0.10, 0.36, 0.46), section(1.225, 0.08, 0.37, 0.45)], NOIR, neige=0)
    for s in (-1, 1):
        f.quad(*[(s * x, y, z) for x, y, z in ((0.05, 0.565, 1.155), (0.21, 0.565, 1.10), (0.25, 0.665, 0.985), (0.05, 0.69, 1.025))], clair(JAUNE, 0.7), LAMPE, 0)
        for i in range(4):
            f.boite((s * 0.395, 0.48 + i * 0.055, 0.55), (0.03, 0.02, 0.26), NOIR, neige=0, ch=0, r=rot("z", s * 15))
    pb = [[np.array((x * k, y, z - abs(x) * 0.28)) for x in (-0.34, -0.2, 0, 0.2, 0.34)] for y, z, k in ((0.92, 0.66, 1.0), (1.2, 0.52, 0.94), (1.513, 0.36, 0.74))]
    for a, b in zip(pb, pb[1:]):
        for i in range(4):
            f.quad(a[i], a[i + 1], b[i + 1], b[i], VERRE, VITRE, 0)
    f.tube([(0, 0.85, 0.32), (0, 1.02, 0.16)], 0.035, 10, NOIR, neige=0)
    f.tube([(-0.36, 1.06, 0.0), (-0.2, 1.08, 0.12), (0, 1.03, 0.16), (0.2, 1.08, 0.12), (0.36, 1.06, 0.0)], 0.014, 8, NOIR, neige=0)
    for s in (-1, 1):
        f.tube([(s * 0.25, 1.075, 0.085), (s * 0.37, 1.06, -0.01)], 0.02, 8, CAOUTCHOUC, neige=0)
    selle = lambda z, l, bas, haut: [np.array((x, y, z)) for x, y in ((-l, bas + 0.012), (l, bas + 0.012), (l * 0.96, haut - 0.05), (l * 0.72, haut), (-l * 0.72, haut), (-l * 0.96, haut - 0.05))]
    f.peau([selle(0.14, 0.13, 0.45, 0.76), selle(-0.1, 0.16, 0.45, 0.74), selle(-0.5, 0.19, 0.45, 0.72), selle(-0.56, 0.2, 0.45, 0.79), selle(-1.02, 0.19, 0.45, 0.80), selle(-1.08, 0.17, 0.45, 0.76)], de(NOIR, TOILE_M), neige=0.7)
    f.tube([(-0.17, 0.8, -1.08), (-0.15, 1.05, -1.16), (0.15, 1.05, -1.16), (0.17, 0.8, -1.08)], 0.016, 8, NOIR, neige=0.3)
    for x in (-0.25, 0.25):  # porte-bagages
        f.tube([(x, 0.50, -1.05), (x, 0.50, -1.50)], 0.014, 8, NOIR, neige=0.5)
    for z in (-1.15, -1.32, -1.50):
        f.tube([(-0.25, 0.50, z), (0.25, 0.50, z)], 0.014, 8, NOIR, neige=0.5)
    f.boite((0, 0.44, -1.42), (0.5, 0.05, 0.16), NOIR, neige=0.3)
    for s in (-1, 1):
        f.boite((s * 0.17, 0.43, -1.505), (0.12, 0.05, 0.012), P["VERMILION"], LAMPE, 0, ch=0)
    f.quad((-0.24, 0.42, -1.52), (0.24, 0.42, -1.52), (0.25, 0.08, -1.59), (-0.25, 0.08, -1.59), CAOUTCHOUC, neige=0)
    f.coussin((0, 0.80, -0.78), 0.30, 0.42, 0.05, 2, 2)
