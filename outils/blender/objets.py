"""Mobilier de domaine : panneaux, balises, filets, enneigeurs, dameuse, terrasses, croix, ponts.

blender --background --factory-startup --python outils/blender/objets.py

Repère : y = 0 à la surface de la neige (les pieds descendent dessous), face avant vers +z.
Teinte B de l'instance : couleur de piste ou livrée (gamme de game/world/props.gd).
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from atelier import *  # noqa: E402,F403
import engins  # noqa: E402
from moulage import ACIER_M, BOIS_M, GALVA_M, GOMME_M, TOILE_M, Forme, clair, de, ecrire, fonce, mele  # noqa: E402

PIERRE_M, PLANCHES, BARDAGE, TOLE = 7, 8, 9, 10
BOIS, BOIS_NOIR = de(BOIS, BOIS_M), de(BOIS_NOIR, BOIS_M)
ACIER, ACIER_NOIR = de(ACIER, GALVA_M), de(ACIER_NOIR, ACIER_M)
UNI = (1, 1, 1)
BLANC = P["PAPER"]
GOMME = de(mele(P["INK"], (0, 0, 0), 0.25), GOMME_M)
GALVA = de(mele(P["STEEL"], P["PAPER"], 0.38), GALVA_M)
ORANGE = P["ITINERAIRE"]
ROUGE = P["VERMILION"]
JAUNE = P["YELLOW"]
VIEUX = de(mele(P["WOOD_OLD"], P["STONE"], 0.45), BOIS_M)
MIEL = de(mele(P["WOOD_NEW"], P["PAPER"], 0.12), BOIS_M)
formes: list[Forme] = []


def forme(nom, taille=(1, 1, 1)) -> Forme:
    f = Forme(nom, taille)
    formes.append(f)
    return f


def piquet(f, x, z, h, ep, col, bas=-1.2, bonnet=True, penche=0.0) -> None:
    """Poteau de bois équarri à la main, coiffé de neige."""
    n = 6
    f.tube([(x, bas, z), (x + penche * 0.4, h * 0.45, z + f.bruit(0.015)), (x + penche, h, z)], [ep * 0.56, ep * 0.52, ep * 0.47], n, f.ton(col), neige=0.6, tourne=0.4)
    if bonnet:
        f.tour((x + penche, h - 0.01, z), [(ep * 0.62, 0), (ep * 0.66, ep * 0.3), (ep * 0.32, ep * 0.75)], 7, NEIGE_COL, NEIGE, irr=0.08)


def planche(f, c, l, h, ep, col, mat=FIXE, r=None, coins=0.05) -> None:
    """Planche aux coins cassés et bords un peu irréguliers."""
    x, y = l / 2, h / 2
    e = lambda: f.bruit(0.012)
    poly = [(-x + coins, -y + e()), (x - coins, -y + e()), (x + e(), -y + coins), (x + e(), y - coins),
            (x - coins, y + e()), (-x + coins, y + e()), (-x + e(), y - coins), (-x + e(), -y + coins)]
    c, r = f.base(c), np.eye(3) if r is None else r
    ch = min(ep * 0.25, 0.012)
    anneau = lambda k, z: [f.plus(c, r @ np.array((a * (1 - k / x), b * (1 - k / y), z))) for a, b in poly]
    f.peau([anneau(ch, -ep / 2), anneau(0, -ep / 2 + ch), anneau(0, ep / 2 - ch), anneau(ch, ep / 2)], col, mat, 0.7)


def tas(f, c, lx, lz, h) -> None:
    """Neige amassée au pied : contour irrégulier, bords fondus dans le sol."""
    n = 11
    c = f.base(c)
    phase = f.r.random() * 6
    bords = [1 + 0.1 * math.sin(2 * k * 2 * math.pi / n + phase) + f.bruit(0.07) for k in range(n)]
    anneaux = []
    for ray, y in ((0.54, -0.12), (0.47, 0.22), (0.33, 0.72), (0.13, 1.0)):
        anneaux.append([f.plus(c, np.array((math.cos(a) * ray * lx * b, y * h * (1 + f.bruit(0.1)), math.sin(a) * ray * lz * b)))
                        for a, b in ((2 * math.pi * k / n, bords[k]) for k in range(n))])
    f.peau(anneaux, NEIGE_COL, NEIGE)


def disque(f, c, ray, ep, col, mat=FIXE, n=14, r=None) -> None:
    f.profil(c, [(ray * math.cos(2 * math.pi * k / n), ray * math.sin(2 * math.pi * k / n)) for k in range(n)], -ep / 2, ep / 2, col, mat, 0.3, r)


def boulon(f, x, y, z, t=0.035) -> None:
    f.boite((x, y, z), (t, t, t), GALVA, neige=0, ch=0.006)


# ------------------------------------------------------------------ panneaux

def panneaux() -> None:
    f = forme("panneau_a")  # Alpes : planche peinte entre deux poteaux, liteau blanc dessous
    for x in (-1.22, 1.22):
        piquet(f, x, 0, 2.75, 0.17, BOIS, penche=f.bruit(0.03))
        boulon(f, x, 2.42, 0.11)
        boulon(f, x, 2.06, 0.11)
    planche(f, (0, 2.24, 0.06), 2.72, 0.66, 0.05, BLANC)
    planche(f, (0, 2.24, 0.085), 2.60, 0.55, 0.04, UNI, TEINTE_B)
    planche(f, (0, 1.70, 0.05), 2.30, 0.20, 0.04, MIEL)
    f.poutre((-1.3, 2.62, 0.0), (1.3, 2.62, 0.0), 0.2, 0.06, BOIS_NOIR)
    f.coussin((0, 2.64, 0.0), 2.75, 0.32, 0.17, 5, 1)

    f = forme("panneau_b")  # Ouest et Japon : madrier gravé sur mât d'acier, signe à part
    for x in (-0.62, 0.62):
        f.tube([(x, -1.2, -0.08), (x, 2.5, -0.08)], 0.045, 8, ACIER_NOIR, neige=0.2)
    planche(f, (0, 2.2, 0.0), 2.75, 0.62, 0.10, fonce(BOIS, 0.12), PLANCHES, coins=0.09)
    for y in (2.47, 1.93):
        f.poutre((-1.26, y, 0.055), (1.26, y, 0.055), 0.025, 0.02, MIEL, haut=(0, 1, 0))
    planche(f, (0.45, 1.66, 0.0), 1.5, 0.22, 0.07, fonce(BOIS, 0.2), PLANCHES)
    f.coussin((0, 2.5, 0.0), 2.7, 0.24, 0.19, 5, 1)

    f = forme("panneau_c")  # Carpates et Vosges : flèche de bois épais sur un seul pieu
    piquet(f, 0, -0.05, 2.75, 0.24, VIEUX, penche=0.03)
    e = [(-1.25, -0.3), (0.95, -0.3), (1.35, 0.0), (0.95, 0.31), (-1.22, 0.29), (-1.12, 0.05)]
    f.profil((0, 2.2, 0.12), e, -0.045, 0.045, fonce(BOIS, 0.15), FIXE, 0.7)
    f.profil((0, 2.2, 0.17), [(x * 0.94, y * 0.8) for x, y in e], -0.02, 0.02, UNI, TEINTE_B, 0.4)
    for y in (2.35, 2.05):
        boulon(f, 0, y, 0.2, 0.05)
    f.coussin((-0.12, 2.49, 0.1), 2.1, 0.2, 0.15, 4, 1)

    for nom, poly in (("signe_rond", [(0.2 * math.cos(k * math.pi / 8), 0.2 * math.sin(k * math.pi / 8)) for k in range(16)]),
                      ("signe_carre", [(-0.18, -0.18), (0.18, -0.18), (0.18, 0.18), (-0.18, 0.18)]),
                      ("signe_losange", [(0, -0.24), (0.21, 0), (0, 0.24), (-0.21, 0)])):
        f = forme(nom)
        f.profil((0, 0, 0), [(x * 1.18, y * 1.18) for x, y in poly], -0.01, 0.012, BLANC, neige=0)
        f.profil((0, 0, 0), poly, 0.0, 0.026, UNI, TEINTE_B, 0)

    f = forme("poteau_lieu")  # poteau indicateur d'un lieu
    piquet(f, 0, 0, 2.75, 0.17, BOIS)
    f.profil((0.42, 2.25, 0.1), [(-0.72, -0.2), (0.9, -0.2), (1.18, 0), (0.9, 0.21), (-0.7, 0.2)], -0.03, 0.03, MIEL)
    f.profil((0.42, 2.25, 0.1), [(-0.72, -0.2), (-0.56, -0.2), (-0.56, 0.2), (-0.7, 0.2)], -0.036, 0.036, UNI, TEINTE_B)
    f.profil((-0.3, 1.86, 0.1), [(0.55, -0.12), (-0.62, -0.12), (-0.8, 0), (-0.62, 0.12), (0.55, 0.12)], -0.025, 0.025, f.ton(BOIS))
    f.coussin((0.35, 2.45, 0.1), 1.5, 0.15, 0.1, 3, 1)

    f = forme("plan_pistes")  # panorama sous auvent : montagnes découpées et pistes peintes
    for x in (-2.15, 2.15):
        piquet(f, x, 0, 3.35, 0.22, BOIS_NOIR, bonnet=False)
        f.poutre((x, 2.5, -0.05), (x, 3.15, 0.55), 0.1, 0.1, BOIS_NOIR)
    f.boite((0, 1.95, 0.02), (4.3, 2.35, 0.1), BOIS, PLANCHES)
    f.boite((0, 1.95, 0.08), (4.0, 2.08, 0.03), mele(P["SNOW_HALF"], P["SNOW_SHADE"], 0.45), neige=0)
    crete = [(-2.0, 0.35), (-1.6, 0.62), (-1.25, 0.45), (-0.8, 0.88), (-0.45, 0.66), (0.05, 1.0), (0.42, 0.62), (0.85, 0.82), (1.3, 0.5), (1.65, 0.68), (2.0, 0.4)]
    for k, (dy, col, ech) in enumerate(((0.0, mele(P["SNOW_SHADE"], BLANC, 0.35), 1.0), (-0.42, mele(P["SNOW_HALF"], BLANC, 0.45), 0.85), (-0.86, BLANC, 0.6))):
        pts = [(x * (1 - 2 * (k == 1)), y * ech + dy + f.bruit(0.04)) for x, y in crete]
        if k == 1:
            pts.reverse()
        f.profil((0, 1.95, 0.098 + k * 0.016), [(2.0 - k * 0.004, -1.036 + k * 0.004), *reversed([(max(-2 + k * 0.004, min(2 - k * 0.004, x)), y) for x, y in pts]), (-2.0 + k * 0.004, -1.036 + k * 0.004)], 0, 0.022, col, neige=0)
    for x0, coul in ((-1.35, P["BLEUE"]), (-0.7, ROUGE), (-0.05, P["NOIRE"]), (0.6, P["VERTE"]), (1.25, P["BLEUE"]), (1.0, ROUGE)):
        q = [(x0, 0.42)]
        for i in range(6):
            q.append((q[-1][0] + f.bruit(0.16) + (0.03 if i % 2 else -0.05), 0.42 - (i + 1) * 0.2))
        for a, b in zip(q, q[1:]):
            f.poutre((a[0], 1.95 + a[1], 0.152), (b[0], 1.95 + b[1], 0.152), 0.045, 0.01, coul, neige=0, haut=(0, 0, 1), bouts=False)
    for i in range(9):  # bois de sapins peints
        x, y = f.bruit(1.8), -0.45 - f.r.random() * 0.45
        f.tri((x - 0.06, 1.95 + y, 0.162), (x + 0.06, 1.95 + y, 0.162), (x, 2.12 + y, 0.162), P["SPRUCE"], neige=0)
    for s in (-1, 1):
        f.boite((0, 3.35, s * 0.36 + 0.05), (4.95, 0.08, 0.86), BOIS_NOIR, BARDAGE, r=rot("x", s * 24))
    f.coussin((0, 3.46, 0.44), 5.0, 0.86, 0.24, 6, 2, r=rot("x", 24))
    f.coussin((0, 3.46, -0.34), 5.0, 0.86, 0.24, 6, 2, r=rot("x", -24))


# ------------------------------------------------------------------ bord de piste

def bord() -> None:
    for nom, bout in (("balise_g", None), ("balise_d", ORANGE)):  # à droite en descendant, le haut est orange
        f = forme(nom)
        f.tube([(0, -0.9, 0), (0, 1.95, 0)], 0.032, 6, UNI, TEINTE_B, neige=0.1)
        if bout:
            f.tube([(0, 1.62, 0), (0, 1.96, 0)], 0.036, 6, bout, neige=0.1)
        disque(f, (0, 1.36, 0.045), 0.19, 0.02, BLANC)
        disque(f, (0, 1.36, 0.052), 0.165, 0.02, UNI, TEINTE_B)
        f.tour((0, -0.04, 0), [(0.42, -0.22), (0.24, 0), (0.16, 0.09), (0.03, 0.12)], 9, NEIGE_COL, NEIGE, irr=0.1)
    f = forme("jalon")  # simple tige, là où la largeur n'est qu'estimée
    f.tube([(0, -0.9, 0), (0.02, 1.0, 0), (0, 1.75, 0)], 0.028, 5, UNI, TEINTE_B, neige=0.1)
    f.tube([(0.01, 1.3, 0), (0.005, 1.45, 0)], 0.032, 5, BLANC, neige=0.1)
    f = forme("bambou")  # Ouest et Japon : perche de bambou à disque
    for i in range(4):
        y = -0.7 + i * 0.72
        f.tube([(0.02 * i, y, 0), (0.02 * i + 0.02, y + 0.72, 0)], [0.026, 0.022], 6, f.ton(mele(JAUNE, P["PAPER"], 0.45), 0.1), neige=0.1)
        f.tour((0.02 * i, y, 0), [(0.031, -0.02), (0.031, 0.02)], 6, mele(JAUNE, BOIS, 0.5), neige=0)
    disque(f, (0.06, 1.62, 0.04), 0.17, 0.018, UNI, TEINTE_B, 12)
    f.tour((0, -0.04, 0), [(0.38, -0.22), (0.2, 0), (0.12, 0.08), (0.03, 0.1)], 9, NEIGE_COL, NEIGE, irr=0.1)

    for suffixe, pas in (("", 0.17), ("_m", 0.42)):  # filet de sécurité tendu, 5 m
        f = forme("filet" + suffixe, (5, 1, 1))
        for x in (-0.5, 0.5):
            f.tube([(x, 0, 0, 0, -0.8, 0), (x, 0, 0, 0, 1.75, 0)], 0.032, 5, ORANGE, neige=0.2)
        n = int(5 / pas)
        e = 0.018 if not suffixe else 0.03
        for i in range(-int(1.45 / pas), n):
            for sens in (1, -1):
                x0, x1 = i * pas, i * pas + 1.45
                a, b = max(x0, 0), min(x1, 5)
                if b - a < 0.05:
                    continue
                ya, yb = a - x0, b - x0
                if sens < 0:
                    ya, yb = 1.45 - ya, 1.45 - yb
                f.quad(*[((x / 5 - 0.5), 0, 0, 0, 0.12 + y + d, 0.03 * math.sin(x * 2)) for x, y, d in ((a, ya, -e), (b, yb, -e), (b, yb, e), (a, ya, e))], mele(ORANGE, ROUGE, 0.35), neige=0)
        for y in (0.12, 1.57):
            f.poutre((-0.5, 0, 0, 0, y, 0), (0.5, 0, 0, 0, y, 0), 0.03, 0.03, ORANGE, neige=0.3, bouts=False)
        if not suffixe:
            tas(f, (0, 0, 0, 0, -0.03, 0), 4.6, 0.55, 0.2)
    f = forme("fanions", (5, 1, 1))  # corde à fanions d'une zone à part
    for x in (-0.5, 0.5):
        f.tube([(x, 0, 0, 0, -0.8, 0), (x, 0, 0, 0, 1.35, 0)], 0.028, 5, JAUNE, neige=0.2)
    y = lambda t: 1.22 - 0.22 * (1 - (2 * t - 1) ** 2)
    for i in range(10):
        a, b = i / 10, (i + 1) / 10
        f.poutre((a - 0.5, 0, 0, 0, y(a), 0), (b - 0.5, 0, 0, 0, y(b), 0), 0.014, 0.014, BLANC, neige=0, bouts=False)
        f.tri((a - 0.5, 0, 0, 0.1, y(a), 0), (b - 0.5, 0, 0, -0.1, y(b), 0), ((a + b) / 2 - 0.5, 0, 0, 0, y(a) - 0.3, f.bruit(0.07)), (JAUNE, ROUGE)[i % 2], neige=0)

    f = forme("barriere")  # barrière de file, tube galvanisé
    for x in (-1.05, 1.05):
        f.tube([(x, 0.0, 0), (x, 1.02, 0)], 0.022, 6, GALVA, neige=0.3)
        f.tube([(x * 0.86, 0.02, -0.3), (x * 0.86, 0.14, 0), (x * 0.86, 0.02, 0.3)], 0.018, 5, GALVA, neige=0.3)
    for yy in (0.18, 1.04):
        f.tube([(-1.05, yy, 0), (1.05, yy, 0)], 0.022, 6, GALVA, neige=1)
    for i in range(12):
        f.tube([(-0.92 + i * 0.167, 0.18, 0), (-0.92 + i * 0.167, 1.04, 0)], 0.009, 4, GALVA, neige=0, bouts=False)
    f.boite((0, 0.72, 0.02), (1.1, 0.34, 0.015), UNI, TEINTE_B, 0.2)
    f.coussin((0, 1.05, 0), 2.1, 0.07, 0.05, 6, 1)


# ------------------------------------------------------------------ machines

def machines() -> None:
    engins.perche(formes)
    engins.canon(formes)
    engins.dameuse(formes)
    engins.motoneige(formes)


# ------------------------------------------------------------------ terrasses

def chaise(f, x, z, a, col) -> None:
    r = rot("y", a)
    o = np.array((x, 0, z))
    q = lambda v: tuple(o + r @ np.array(v))
    for sx in (-0.19, 0.19):
        f.poutre(q((sx, 0, 0.2)), q((sx, 0.45, 0.17)), 0.035, 0.035, col)
        f.poutre(q((sx, 0, -0.22)), q((sx, 0.92, -0.24)), 0.035, 0.035, col)
    for k in range(3):
        f.poutre(q((-0.21, 0.46, -0.14 + k * 0.14)), q((0.21, 0.46, -0.14 + k * 0.14)), 0.11, 0.025, f.ton(col))
    for yy in (0.66, 0.84):
        f.poutre(q((-0.2, yy, -0.24)), q((0.2, yy, -0.24)), 0.025, 0.09, f.ton(col))
    f.coussin(q((0, 0.475, 0)), 0.4, 0.38, 0.08, 1, 1, r=r)


def terrasses() -> None:
    f = forme("deck")  # plancher de terrasse, 6 x 5 m, posé sur plots
    for i in range(5):
        f.boite((0, 0.24, -2.0 + i * 1.0), (6.0, 0.10, 0.97), f.ton(MIEL, 0.08), PLANCHES)
    for z in (-2.5, 2.5):  # soubassement en bardage, jusque sous la neige
        f.boite((0, -0.75, z), (6.0, 1.9, 0.08), fonce(MIEL, 0.25), BARDAGE)
        f.boite((0, 0.1, z * 1.01), (6.06, 0.3, 0.07), BOIS)
    for x in (-2.96, 2.96):
        f.boite((x, -0.75, 0), (0.08, 1.9, 4.94), fonce(MIEL, 0.25), BARDAGE)
        f.boite((x * 1.008, 0.1, 0), (0.07, 0.3, 5.1), BOIS)
    f = forme("deck_marche")  # une marche, contremarche pleine
    f.boite((0, -0.92, 0), (1.56, 1.76, 0.38), fonce(MIEL, 0.3), PLANCHES)
    f.boite((0, -0.03, 0.01), (1.6, 0.06, 0.42), MIEL, PLANCHES)
    for nom, l, n in (("deck_rambarde", 6.0, 5), ("deck_garde", 2.4, 3)):  # au bord z = 0
        f = forme(nom)
        for i in range(n):
            piquet(f, -l / 2 + 0.06 + i * (l - 0.12) / (n - 1), 0, 1.28, 0.11, BOIS, bas=0.1, bonnet=False)
        f.boite((0, 1.3, 0), (l + 0.05, 0.07, 0.18), BOIS)
        f.boite((0, 0.5, 0), (l - 0.1, 0.06, 0.06), BOIS)
        m = int(l / 0.24) - 1
        for i in range(m):
            planche(f, ((i - (m - 1) / 2) * 0.24, 0.88, 0.0), 0.14, 0.74, 0.025, f.ton(MIEL, 0.1), coins=0.03)
        f.coussin((0, 1.335, 0), l - 0.1, 0.19, 0.13, max(3, int(l * 1.4)), 1)

    f = forme("table_ronde")
    f.tour((0, 0, 0), [(0.28, 0), (0.28, 0.04), (0.05, 0.1), (0.05, 0.7), (0.2, 0.73)], 8, ACIER_NOIR, neige=0.3)
    f.tour((0, 0.72, 0), [(0.45, 0), (0.47, 0.02), (0.47, 0.05)], 12, MIEL)
    f.tour((0.02, 0.765, 0), [(0.44, 0), (0.41, 0.08), (0.2, 0.12)], 10, NEIGE_COL, NEIGE, irr=0.05)
    for a in (20, 145, 262):
        chaise(f, 0.78 * math.sin(math.radians(a)), 0.78 * math.cos(math.radians(a)), a + 180 + f.bruit(14), MIEL)
    f = forme("table_bancs")
    for k in range(4):
        f.poutre((-0.95, 0.76, -0.3 + k * 0.2), (0.95, 0.76, -0.3 + k * 0.2), 0.18, 0.045, f.ton(BOIS, 0.1))
    for s in (-1, 1):
        for k in (0, 1):
            f.poutre((-0.95, 0.46, s * (0.7 + k * 0.16)), (0.95, 0.46, s * (0.7 + k * 0.16)), 0.14, 0.045, f.ton(BOIS, 0.1))
        for x in (-0.7, 0.7):
            f.poutre((x, 0, s * 0.72), (x, 0.74, s * 0.25), 0.07, 0.09, BOIS)
        f.coussin((s * 0.1, 0.485, s * 0.78), 1.7, 0.28, 0.11, 3, 1)
    for x in (-0.7, 0.7):
        f.poutre((x, 0.41, -0.85), (x, 0.41, 0.85), 0.05, 0.09, BOIS)
    f.coussin((0.05, 0.785, 0), 1.75, 0.72, 0.15, 4, 2)

    f = forme("parasol_ferme")
    f.boite((0, 0.05, 0), (0.6, 0.1, 0.6), BETON, ch=0.03)
    f.tube([(0, 0, 0), (0, 2.75, 0)], 0.028, 6, MIEL, neige=0)
    f.tour((0, 1.0, 0), [(0.12, 0), (0.17, 0.3), (0.13, 0.85), (0.15, 0.95), (0.1, 1.5), (0.03, 1.72)], 8, UNI, TEINTE_B, 0.2, irr=0.12)
    f.tour((0, 1.86, 0), [(0.16, 0), (0.16, 0.06)], 8, BLANC, neige=0)
    f = forme("parasol_ouvert")
    f.boite((0, 0.05, 0), (0.7, 0.1, 0.7), BETON, ch=0.03)
    f.tube([(0, 0, 0), (0, 2.75, 0)], 0.03, 6, MIEL, neige=0)
    n = 8
    p = lambda k, ray, y: (ray * math.cos(k * 2 * math.pi / n), y, ray * math.sin(k * 2 * math.pi / n))
    for k in range(n):
        col, mat = ((UNI, TEINTE_B), (BLANC, FIXE))[k % 2]
        f.quad(p(k, 0.05, 2.8), p(k + 1, 0.05, 2.8), p(k + 1, 0.85, 2.6), p(k, 0.85, 2.6), col, mat)
        f.quad(p(k, 0.85, 2.6), p(k + 1, 0.85, 2.6), p(k + 1, 1.55, 2.22), p(k, 1.55, 2.22), col, mat)
        f.quad(p(k, 1.55, 2.22), p(k + 1, 1.55, 2.22), p(k + 1, 1.54, 2.03), p(k, 1.54, 2.03), col, mat, 0)
        f.poutre((0, 1.9, 0), p(k, 1.0, 2.5), 0.02, 0.02, MIEL, neige=0, bouts=False)
    f.tour((0, 2.62, 0), [(1.05, -0.06), (0.95, 0.08), (0.4, 0.26), (0.05, 0.3)], 9, NEIGE_COL, NEIGE, irr=0.09, bouts=False)

    f = forme("transat")
    for s in (-1, 1):
        f.poutre((s * 0.3, 0.02, 0.55), (s * 0.3, 0.95, -0.55), 0.04, 0.05, MIEL)
        f.poutre((s * 0.26, 0.02, -0.5), (s * 0.26, 0.55, 0.4), 0.04, 0.05, MIEL)
    toile = [(0.93, -0.53), (0.55, -0.25), (0.36, 0.02), (0.34, 0.25), (0.5, 0.42)]
    for k, ((y0, z0), (y1, z1)) in enumerate(zip(toile, toile[1:])):
        for i in range(4):
            x0, x1 = -0.27 + i * 0.135, -0.27 + (i + 1) * 0.135
            f.quad((x0, y0, z0), (x1, y0, z0), (x1, y1, z1), (x0, y1, z1), BLANC if i % 2 else UNI, FIXE if i % 2 else TEINTE_B, 0)
    f.poutre((-0.32, 0.95, -0.55), (0.32, 0.95, -0.55), 0.05, 0.05, MIEL)
    f.coussin((0, 0.36, 0.13), 0.48, 0.34, 0.09, 2, 1)

    f = forme("banc_a")  # banc de planches à dossier
    for x in (-0.75, 0.75):
        f.boite((x, 0.05, 0), (0.09, 0.8, 0.46), BOIS_NOIR, ch=0.02)
        f.poutre((x, 0.4, -0.2), (x, 0.98, -0.34), 0.08, 0.07, BOIS_NOIR)
    for k in range(3):
        f.poutre((-0.98, 0.47, -0.14 + k * 0.17), (0.98, 0.47, -0.14 + k * 0.17), 0.15, 0.05, f.ton(MIEL, 0.1))
    for y, z in ((0.68, -0.24), (0.88, -0.29)):
        f.poutre((-0.98, y, z), (0.98, y, z), 0.04, 0.15, f.ton(MIEL, 0.1))
    f.coussin((0, 0.5, 0.03), 1.9, 0.48, 0.17, 4, 1)
    f.coussin((0, 0.955, -0.3), 1.8, 0.09, 0.07, 4, 1)
    f = forme("banc_b")  # demi-tronc sur deux billes
    for x in (-0.62, 0.62):
        f.tour((x, -0.3, 0), [(0.19, 0), (0.17, 0.62)], 7, P["BARK"], irr=0.06)
    f.profil((0, 0.46, 0), [(-0.24, 0.02), (-0.18, -0.12), (0, -0.19), (0.18, -0.12), (0.24, 0.02)], -1.05, 1.05, MIEL, r=rot("y", 90), flanc=mele(BOIS, MIEL, 0.4))
    f.coussin((0, 0.48, 0), 2.0, 0.44, 0.19, 4, 1)

    f = forme("porte_skis")
    for x in (-1.1, 1.1):
        f.poutre((x, -0.3, -0.35), (x, 1.05, 0.0), 0.07, 0.07, BOIS)
        f.poutre((x, -0.3, 0.35), (x, 1.05, 0.0), 0.07, 0.07, BOIS)
    f.poutre((-1.25, 1.05, 0.0), (1.25, 1.05, 0.0), 0.09, 0.09, BOIS)
    f.poutre((-1.1, 0.35, 0.22), (1.1, 0.35, 0.22), 0.05, 0.05, BOIS)
    tons = [mele(UNI, BLANC, 0.5), ACIER_NOIR, mele(P["SPRUCE_LIT"], BLANC, 0.2), mele(JAUNE, BOIS, 0.3), BLANC]
    for i in range(5):
        x = -0.85 + i * 0.4 + f.bruit(0.07)
        for d in (0, 0.105):
            r = rot("x", -13 + f.bruit(2))
            prof = [(-0.045, 0), (0.045, 0), (0.034, 0.9), (0.052, 1.55), (0.02, 1.68), (-0.02, 1.68), (-0.052, 1.55), (-0.034, 0.9)]
            f.profil((x + d, 0.05, 0.36), prof, -0.01, 0.01, tons[i], r=r, neige=0.3)
        f.tube([(x + 0.2, 0.02, 0.34), (x + 0.2 + f.bruit(0.05), 1.2, 0.05)], 0.01, 4, GOMME, neige=0)
    f.coussin((0, 1.1, 0), 2.4, 0.1, 0.08, 5, 1)

    f = forme("ardoise")  # menu à la craie
    for s in (-1, 1):
        r = rot("x", -s * 13)
        planche(f, (0, 0.56, s * 0.14), 0.66, 1.1, 0.03, BOIS, r=r)
        planche(f, (0, 0.6, s * 0.16), 0.54, 0.86, 0.02, mele(P["INK"], P["SPRUCE"], 0.4), r=r)
        for k in range(6):
            l = 0.36 - (k % 3) * 0.07
            c = np.array((0, 0.6, s * 0.16)) + r @ np.array((0, 0.27 - k * 0.09, s * 0.0115))
            f.boite(tuple(c), (l, 0.018, 0.004), BLANC, neige=0, ch=0, r=r)
    f.coussin((0, 1.1, 0), 0.62, 0.12, 0.08, 2, 1)
    f = forme("tonneau")
    f.tour((0, 0, 0), [(0.29, 0), (0.35, 0.28), (0.37, 0.47), (0.35, 0.66), (0.29, 0.94)], 20, BOIS)
    for y, ray in ((0.14, 0.335), (0.72, 0.35), (0.3, 0.362)):
        f.tour((0, y, 0), [(ray + 0.006, 0), (ray + 0.012, 0.05)], 20, ACIER_NOIR, neige=0.2, bouts=False)
    f.tour((0, 0.94, 0), [(0.29, 0), (0.26, 0.12), (0.12, 0.17)], 9, NEIGE_COL, NEIGE, irr=0.06)
    f = forme("brasero")
    for a in (0, 120, 240):
        c = rot("y", a) @ np.array((0.3, 0, 0))
        f.poutre(tuple(c * 1.2), (c[0] * 0.8, 0.5, c[2] * 0.8), 0.04, 0.04, ACIER_NOIR)
    f.tour((0, 0.4, 0), [(0.01, 0), (0.14, 0), (0.36, 0.14), (0.44, 0.3), (0.4, 0.3), (0.3, 0.17)], 16, ACIER_NOIR, neige=0, bouts=False)
    f.tour((0, 0.565, 0), [(0.29, 0.005), (0.2, 0.05)], 16, mele(ORANGE, ROUGE, 0.5), LAMPE)
    for a in (10, 75, 140):
        d = rot("y", a) @ np.array((0.26, 0, 0))
        f.tube([(-d[0], 0.61, -d[2]), (d[0], 0.68, d[2])], 0.05, 6, P["BARK"], neige=0)
    f = forme("lampadaire")
    f.tube([(0, -1.0, 0), (0, 0.5, 0), (0, 3.4, 0)], [0.09, 0.07, 0.045], 8, ACIER_NOIR, neige=0.2)
    f.tour((0, 0.3, 0), [(0.12, 0), (0.12, 0.1), (0.07, 0.2)], 8, ACIER_NOIR, neige=0.4)
    f.tube([(0, 3.3, 0), (0.12, 3.6, 0), (0.42, 3.62, 0), (0.5, 3.45, 0)], 0.025, 5, ACIER_NOIR, neige=0.6)
    f.tour((0.5, 2.98, 0), [(0.1, 0), (0.17, 0.32), (0.17, 0.34)], 6, clair(JAUNE, 0.45), LAMPE)
    f.tour((0.5, 3.3, 0), [(0.24, 0), (0.12, 0.14), (0.03, 0.2)], 6, ACIER_NOIR)
    f.tour((0.5, 3.36, 0), [(0.21, 0), (0.17, 0.12), (0.05, 0.19)], 7, NEIGE_COL, NEIGE, irr=0.08)
    f = forme("luge")
    for s in (-1, 1):
        f.tube([(s * 0.22, 0.05, -0.55), (s * 0.22, 0.05, 0.4), (s * 0.22, 0.2, 0.62), (s * 0.2, 0.36, 0.55)], 0.022, 5, MIEL)
        for z in (-0.35, 0.2):
            f.poutre((s * 0.22, 0.05, z), (s * 0.19, 0.27, z), 0.03, 0.04, MIEL)
    for k in range(4):
        f.poutre((-0.15 + k * 0.1, 0.29, -0.55), (-0.15 + k * 0.1, 0.29, 0.5), 0.075, 0.02, (UNI if k % 3 else MIEL), TEINTE_B if k % 3 else FIXE)


# ------------------------------------------------------------------ montagne

def pierre_seche(f, base, ray, h, rangs, col=PIERRE) -> None:
    """Tas de pierres posées une à une, resserré vers le haut."""
    for i in range(rangs):
        t = i / rangs
        r0 = ray * (1 - t) ** 0.8
        n = max(3, int(r0 * 6.5 / (h / rangs) * 0.42))
        for k in range(n):
            a = 2 * math.pi * (k + 0.5 * (i % 2)) / n + f.bruit(0.12)
            c = np.array(base) + (math.cos(a) * r0 * 0.72, h * (t + 0.5 / rangs), math.sin(a) * r0 * 0.72)
            l = 2 * math.pi * r0 / n * 0.95
            f.boite(tuple(c), (max(r0 * 0.75, 0.16), h / rangs * 1.15, max(l * 0.95, 0.16)), f.ton(col, 0.16), ch=min(0.05, h / rangs * 0.25),
                    r=rot("y", -math.degrees(a) + f.bruit(9)) @ rot("z", f.bruit(7)), haut=0.9)


def montagne() -> None:
    f = forme("cairn_a")
    pierre_seche(f, (0, -1.5, 0), 1.25, 1.1, 3)
    pierre_seche(f, (0, -0.5, 0), 0.95, 1.9, 6)
    f.boite((0.03, 1.5, 0), (0.24, 0.4, 0.2), PIERRE, ch=0.05, r=rot("z", 8))
    f = forme("cairn_b")
    pierre_seche(f, (0, -0.9, 0), 0.62, 0.95, 3)
    y = -0.2
    for k, l in enumerate((0.95, 0.72, 0.62, 0.42, 0.3)):  # pierres plates en équilibre
        h = 0.27 - k * 0.022
        f.boite((f.bruit(0.06), y + h / 2, f.bruit(0.06)), (l, h, l * 0.8), f.ton(PIERRE, 0.15), ch=0.035, r=rot("y", f.bruit(60)), neige=0.25)
        y += h * 0.98
    f.tour((0, y - 0.02, 0), [(0.14, 0), (0.12, 0.07), (0.04, 0.1)], 7, NEIGE_COL, NEIGE, irr=0.1)

    f = forme("croix_sommet")  # croix de fer rivetée, haubanée, sur un socle de pierre
    pierre_seche(f, (0, -1.6, 0), 1.5, 1.2, 3)
    pierre_seche(f, (0, -0.6, 0), 1.2, 1.35, 4)
    f.boite((0, 2.5, 0), (0.17, 4.6, 0.17), ACIER_NOIR, ch=0.03, neige=0.4)
    f.boite((0, 3.75, 0), (1.95, 0.16, 0.16), ACIER_NOIR, ch=0.03)
    for x, y, r in ((-1.02, 3.75, 0), (1.02, 3.75, 0), (0, 4.86, 0)):
        f.boite((x, y, 0), (0.24, 0.24, 0.12), ACIER, ch=0.05, r=rot("z", 45))
    for a in range(4):  # rayons entre les bras
        d = rot("z", 45 + a * 90) @ np.array((1, 0, 0))
        f.poutre((d[0] * 0.12, 3.75 + d[1] * 0.12, 0), (d[0] * 0.5, 3.75 + d[1] * 0.5, 0), 0.04, 0.05, ACIER)
    for a in (30, 150, 270):
        d = rot("y", a) @ np.array((0.98, 0, 0))  # ancrés dans le socle
        f.tube([(d[0], 0.3, d[2]), (0, 3.2, 0)], 0.01, 4, GALVA, neige=0)
    f.coussin((0, 3.82, 0), 1.9, 0.17, 0.1, 5, 1)
    f = forme("croix_bois")
    f.boite((0, 1.675, 0), (0.24, 4.35, 0.2), VIEUX, BARDAGE, ch=0.02)
    f.boite((0, 2.85, 0.04), (1.6, 0.22, 0.18), VIEUX, PLANCHES, ch=0.02)
    for s in (-1, 1):  # petit toit de protection
        f.boite((s * 0.42, 3.62, 0.03), (1.0, 0.05, 0.4), BOIS_NOIR, r=rot("z", -s * 38))
        f.poutre((s * 0.08, 3.12, 0.03), (s * 0.60, 3.465, 0.03), 0.07, 0.07, VIEUX, neige=0.2)
        f.coussin((s * 0.42, 3.65, 0.03), 1.02, 0.42, 0.14, 3, 1, r=rot("z", -s * 38))
    f.coussin((0, 2.96, 0.04), 1.5, 0.18, 0.1, 4, 1)
    pierre_seche(f, (0, -1.3, 0), 0.9, 1.0, 3)
    pierre_seche(f, (0, -0.4, 0), 0.7, 0.75, 3)

    f = forme("orientation")  # table d'orientation
    pierre_seche(f, (0, -1.3, 0), 0.85, 1.0, 3)
    pierre_seche(f, (0, -0.4, 0), 0.62, 1.2, 4)
    q = rot("x", 14)
    f.tour((0, 0.86, 0), [(0.74, -0.05), (0.78, 0), (0.78, 0.07), (0.72, 0.1)], 16, clair(PIERRE, 0.25), r=q)
    f.tour((0, 0.975, 0), [(0.66, 0), (0.66, 0.006)], 16, mele(P["YELLOW"], BOIS, 0.45), r=q, neige=0.2)
    for k in range(14):
        a = k * 0.45 - 0.2
        d = np.array((math.cos(a), 0, math.sin(a)))
        f.poutre(tuple(np.array((0, 0.975, 0)) + q @ (d * 0.16 + (0, 0.012, 0))), tuple(np.array((0, 0.975, 0)) + q @ (d * (0.46 + f.bruit(0.1)) + (0, 0.012, 0))), 0.012, 0.01, P["INK"], neige=0)
    f.coussin((-0.3, 0.95, -0.38), 0.75, 0.42, 0.12, 2, 1, r=q)
    f = forme("longue_vue")  # longue-vue à pièces sur sa fourche
    f.tube([(0, -0.6, 0), (0, 1.0, 0)], [0.085, 0.06], 12, UNI, TEINTE_B)
    f.tour((0, 0.98, 0), [(0.1, 0), (0.1, 0.05), (0.05, 0.08)], 16, ACIER_NOIR)
    for s in (-1, 1):
        f.poutre((0, 1.05, 0), (s * 0.16, 1.12, 0), 0.05, 0.035, ACIER_NOIR)
        f.poutre((s * 0.16, 1.1, 0), (s * 0.16, 1.36, 0), 0.06, 0.03, ACIER_NOIR)
        f.tube([(s * 0.12, 1.33, 0), (s * 0.19, 1.33, 0)], 0.035, 12, ACIER)
    q = rot("x", 84)
    lieu = lambda x, y, z: tuple(np.array((0, 1.33, 0)) + q @ np.array((x, y, z)))
    f.tour(lieu(0, -0.24, 0), [(0.075, 0), (0.12, 0.05), (0.13, 0.12), (0.13, 0.36), (0.105, 0.44), (0.105, 0.56), (0.12, 0.57), (0.12, 0.66), (0.10, 0.66), (0.095, 0.60)], 24, UNI, TEINTE_B, r=q, neige=0.6)
    f.tour(lieu(0, 0.35, 0), [(0.094, 0), (0.094, 0.004)], 20, VERRE, VITRE, r=q, neige=0)
    for s in (-1, 1):
        f.tour(lieu(s * 0.036, -0.33, 0), [(0.034, 0), (0.034, 0.03), (0.024, 0.04), (0.024, 0.12)], 12, GOMME, r=q, neige=0)
    f.boite((0, 1.17, 0.02), (0.13, 0.12, 0.12), ACIER, neige=0.3)  # monnayeur
    f.boite((0, 1.18, -0.043), (0.012, 0.045, 0.006), P["INK"], neige=0, ch=0)

    f = forme("oratoire")  # petit oratoire de pierre près d'une chapelle
    f.boite((0, 0.05, 0), (0.95, 2.5, 0.8), BLANC, PIERRE_M, ch=0.03)
    f.boite((0, 1.55, 0), (1.05, 0.6, 0.86), BLANC, ch=0.03)
    f.boite((0, 1.52, 0.42), (0.5, 0.46, 0.05), BOIS_NOIR)
    f.boite((0, 1.42, 0.45), (0.13, 0.2, 0.05), clair(JAUNE, 0.3), LAMPE)
    for s in (-1, 1):
        f.boite((s * 0.36, 2.05, 0), (0.92, 0.07, 1.1), VIEUX, PLANCHES, r=rot("z", -s * 40))
        f.coussin((s * 0.36, 2.09, 0), 0.95, 1.14, 0.2, 2, 2, r=rot("z", -s * 40))
    f.poutre((0, 2.3, 0.4), (0, 2.8, 0.4), 0.04, 0.04, ACIER_NOIR)
    f.poutre((-0.14, 2.62, 0.4), (0.14, 2.62, 0.4), 0.04, 0.04, ACIER_NOIR)

    f = forme("abri")  # abri de montagne en madriers, quand OSM ne donne pas le bâtiment
    f.boite((0, -0.85, 0), (5.2, 2.7, 4.0), PIERRE, PIERRE_M, ch=0.04)
    f.boite((0, 1.6, 0), (4.8, 2.3, 3.6), BOIS, PLANCHES)
    for x in (-2.4, 2.4):
        for z in (-1.8, 1.8):
            for k in range(8):
                f.boite((x, 0.6 + k * 0.28, z), (0.34, 0.2, 0.34), f.ton(BOIS, 0.12), ch=0.02)
    pig = [(-2.0, 0), (2.0, 0), (0, 1.35)]
    for x in (-2.4, 2.3):
        f.profil((x, 2.75, 0), pig, 0, 0.1, BOIS, PLANCHES, r=rot("y", 90))
    for s in (-1, 1):
        r = rot("x", s * 34)
        f.boite((0, 3.38, s * 1.22), (6.0, 0.12, 3.1), BOIS_NOIR, BARDAGE, r=r)
        f.coussin((0, 3.42, s * 1.22), 6.05, 3.15, 0.5, 6, 3, 0.2, r=r)
    f.boite((-1.0, 1.35, 1.84), (0.95, 1.9, 0.1), mele(BOIS, MIEL, 0.3), BARDAGE)
    f.boite((1.0, 1.6, 1.82), (0.95, 0.85, 0.08), BLANC)
    f.boite((1.0, 1.6, 1.85), (0.76, 0.66, 0.06), VERRE, VITRE)
    for s in (-1, 1):
        planche(f, (1.0 + s * 0.74, 1.6, 1.86), 0.42, 0.92, 0.05, UNI, TEINTE_B)
    f.boite((1.5, 4.1, -0.6), (0.6, 1.5, 0.6), PIERRE, PIERRE_M)
    f.coussin((1.5, 4.85, -0.6), 0.66, 0.66, 0.2, 1, 1)
    for k in range(3):  # bûches
        for i in range(7 - k):
            f.tour((2.55, 0.62 + k * 0.2, 1.2 - i * 0.21 - k * 0.1), [(0.1, 0), (0.1, 0.42)], 6, f.ton(MIEL, 0.15), r=rot("z", -90))


def neige_au_pied() -> None:
    """Une unité de côté : le jeu l'étire et la couche sur la pente."""
    f = forme("tas_pied")
    n = 14
    bords = [1 + 0.08 * math.sin(4 * k * math.pi / n + 1) + f.bruit(0.06) for k in range(n)]
    anneaux = [[(math.cos(a) * ray * b, y * (1 + f.bruit(0.02)), math.sin(a) * ray * b) for a, b in ((2 * math.pi * k / n, bords[k]) for k in range(n))]
               for ray, y in ((0.60, -0.7), (0.50, 0.03), (0.42, 0.40), (0.30, 0.78), (0.14, 1.0))]
    f.peau([[f.base(p) for p in a] for a in anneaux], NEIGE_COL, NEIGE)


# ------------------------------------------------------------------ jeu et ponts

def jeu() -> None:
    f = forme("porte")  # porte de slalom : deux couples de piquets et leurs toiles
    for s in (-1, 1):
        for d in (0.0, 0.72):
            x = s * (3.0 + d)
            f.tube([(x, -0.7, 0), (x, 1.85, 0)], 0.026, 6, UNI, TEINTE_B, neige=0)
            f.tour((x, 0.0, 0), [(0.05, 0), (0.05, 0.12)], 6, GOMME, neige=0)
        for a, b, y0, y1 in ((0.03, 0.69, 0.95, 1.55),):
            for k in range(3):
                x0, x1 = s * (3.0 + a + (b - a) * k / 3), s * (3.0 + a + (b - a) * (k + 1) / 3)
                z = [0, 0.05, 0.03, 0]
                f.quad((x0, y0, z[k]), (x1, y0, z[k + 1]), (x1, y1, z[k + 1]), (x0, y1, z[k]), UNI, TEINTE_B, 0)
            f.poutre((s * (3.0 + a), 1.25, 0.05), (s * (3.0 + b), 1.25, 0.05), 0.02, 0.1, BLANC, neige=0)
    f = forme("depart")  # portique de départ en charpente
    for s in (-1, 1):
        x = s * 5.0
        piquet(f, x, 0, 4.4, 0.3, BOIS, bas=-5.7, bonnet=False)
        for k in range(21):
            f.boite((x, -5.7 + k * 0.28, 0), (0.9, 0.25, 2.3) if k % 2 else (0.98, 0.25, 2.2), f.ton(BOIS, 0.12), BARDAGE, ch=0.03)
        f.poutre((x, 0.1, 1.0), (x, 2.2, 0.05), 0.14, 0.16, BOIS)
        f.poutre((x, 0.1, -1.0), (x, 2.2, -0.05), 0.14, 0.16, BOIS)
        f.poutre((x, 3.2, 0), (x - s * 1.1, 4.25, 0), 0.14, 0.16, BOIS)
        for k in range(3):
            f.boite((x, 0.2 + k * 0.3, 0), (0.62 - k * 0.03, 0.28, 0.62 - k * 0.03), (UNI, BLANC, UNI)[k], (TEINTE_B, FIXE, TEINTE_B)[k], ch=0.06)
    f.boite((0, 4.32, 0), (10.8, 0.24, 0.26), BOIS, PLANCHES)
    f.boite((0, 4.70, 0), (11.0, 0.14, 0.12), BOIS, PLANCHES, neige=0)  # faîtière, portée par des poinçons
    for x in (-5.0, -2.5, 0, 2.5, 5.0):
        f.boite((x, 4.55, 0), (0.14, 0.32, 0.14), BOIS, neige=0)
        for s in (-1, 1):
            f.poutre((x, 4.745, 0), (x, 4.375, s * 0.70), 0.08, 0.08, BOIS, neige=0)
            f.poutre((x, 4.42, s * 0.08), (x, 4.50, s * 0.42), 0.07, 0.07, BOIS, neige=0)
    f.boite((0, 3.7, 0.0), (7.2, 0.95, 0.06), UNI, TEINTE_B, neige=0.3)
    for i in range(7):  # sangles entre la poutre et la banderole
        f.boite((-3.3 + i * 1.1, 4.19, 0), (0.06, 0.12, 0.08), ACIER_NOIR, neige=0, ch=0)
    for i in range(24):  # damier sous la banderole
        for j in range(2):
            f.boite((-3.45 + i * 0.3, 3.095 - j * 0.13 + 0.06, 0.0), (0.3, 0.13, 0.05), (P["INK"], BLANC)[(i + j) % 2], neige=0)
    for s in (-1, 1):
        f.boite((0, 4.62, s * 0.38), (11.2, 0.07, 0.86), BOIS_NOIR, BARDAGE, r=rot("x", s * 28))
        f.coussin((0, 4.66, s * 0.38), 11.2, 0.88, 0.26, 10, 1, r=rot("x", s * 28))

    for k in range(3):
        f = forme(f"bonhomme_{'abc'[k]}")
        boule = lambda c, r0, h: f.tour(c, [(r0 * 0.7, 0), (r0 * 0.97, h * 0.2), (r0, h * 0.45), (r0 * 0.82, h * 0.75), (r0 * 0.42, h * 0.97)], 11, NEIGE_COL, NEIGE, irr=0.05, decale=k)
        f.tour((0, 0, 0), [(0.62, -0.5), (0.68, 0.02), (0.5, 0.1)], 11, NEIGE_COL, NEIGE, irr=0.05)
        boule((0, 0.0, 0), 0.78, 1.15)
        boule((0.03, 0.98, 0.02), 0.56, 0.86)
        boule((0.0, 1.7, 0.05), 0.4, 0.66)
        for s in (-1, 1):
            f.boite((s * 0.14, 2.1, 0.4), (0.07, 0.08, 0.06), P["INK"], ch=0.015, neige=0)
            a = np.array((s * 0.5, 1.5, 0))
            b = a + (s * 0.62, 0.35 + (0.25 if s == 1 and k == 1 else 0), 0.12)
            f.tube([a, (a + b) / 2 + (0, -0.05, 0), b], [0.035, 0.028, 0.015], 5, P["BARK"], neige=0.4)
            for d in ((0.18, 0.12, 0.05), (0.15, -0.05, 0.1), (0.02, 0.2, 0)):
                f.tube([b - (s * 0.06, 0.02, 0), b + np.array((s * d[0], d[1], d[2]))], [0.014, 0.006], 4, P["BARK"], neige=0.2)
        f.tube([(0, 1.98, 0.38), (0.02, 1.95, 0.6), (0.04, 1.96, 0.84)], [0.07, 0.05, 0.012], 7, ORANGE, neige=0)
        for i in range(5):
            a = (i - 2) * 0.24
            f.boite((math.sin(a) * 0.3, 1.86 - math.cos(a) * 0.05 + abs(i - 2) * 0.03, 0.42 - abs(i - 2) * 0.02), (0.045, 0.045, 0.04), P["INK"], neige=0)
        for i in range(3):
            f.boite((0, 1.2 + i * 0.2, 0.56 - abs(i - 0.6) * 0.04), (0.07, 0.07, 0.05), P["INK"], ch=0.015, neige=0)
        f.tour((0, 1.68, 0.03), [(0.4, 0), (0.47, 0.06), (0.45, 0.17), (0.36, 0.2)], 11, UNI, TEINTE_B, 0.1, irr=0.03)
        f.quad((0.18, 1.72, 0.42), (0.38, 1.72, 0.36), (0.44, 1.18, 0.46), (0.24, 1.14, 0.52), UNI, TEINTE_B, 0)
        if k == 0:  # chapeau haut
            f.tour((0, 2.28, 0.03), [(0.5, 0), (0.5, 0.05), (0.33, 0.06), (0.3, 0.5), (0.31, 0.52)], 12, P["INK"], r=rot("z", 6))
            f.tour((0, 2.33, 0.03), [(0.337, 0), (0.33, 0.1)], 12, UNI, TEINTE_B, r=rot("z", 6), neige=0, bouts=False)
        elif k == 1:  # bonnet à pompon
            f.tour((0, 2.17, 0.03), [(0.42, 0), (0.43, 0.13), (0.38, 0.14), (0.3, 0.38), (0.1, 0.55)], 11, [BLANC, BLANC, UNI, UNI], TEINTE_B, 0.6)
            f.tour((0, 2.68, 0.03), [(0.06, 0), (0.14, 0.09), (0.06, 0.2)], 7, BLANC, irr=0.12)
        else:  # seau
            f.tour((0, 2.24, 0.03), [(0.36, 0), (0.37, 0.04), (0.26, 0.42)], 11, GALVA, r=rot("z", -9))

    f = forme("pont_travee", (1, 1, 5))  # tablier large de 1 (étiré), longueur par travées
    for i in range(12):
        z = (i + 0.5) / 12 - 0.5
        a, b = (-0.5, 0, z, 0.0, -0.07, 0), (0.5, 0, z, 0.0, -0.07, 0)
        f.poutre(a, b, 0.38, 0.12, f.ton(MIEL, 0.12), neige=0.5)
    for x in (-0.38, -0.13, 0.13, 0.38):
        f.poutre((x, 0, -0.5, 0, -0.36, 0), (x, 0, 0.5, 0, -0.36, 0), 0.26, 0.46, BOIS_NOIR, neige=0.2)
    for s in (-1, 1):
        d = s * 0.12
        for z in (-0.5, 0.0):
            f.poutre((s * 0.5, 0, z, d, -0.5, 0.1), (s * 0.5, 0, z, d, 1.2, 0.1), 0.15, 0.15, BOIS)
        for y in (0.55, 1.12):
            f.poutre((s * 0.5, 0, -0.5, d, y, 0), (s * 0.5, 0, 0.5, d, y, 0), 0.11, 0.13, f.ton(BOIS, 0.1))
        f.poutre((s * 0.5, 0, -0.5, d, 0.05, 0.1), (s * 0.5, 0, 0, d, 1.05, 0.1), 0.09, 0.09, BOIS)
        f.poutre((s * 0.5, 0, 0.5, d, 0.05, 0.1), (s * 0.5, 0, 0, d, 1.05, 0.1), 0.09, 0.09, BOIS)
        for k in range(4):  # neige sur la lisse
            z0, z1 = -0.5 + k / 4, -0.5 + (k + 1) / 4
            h = 0.08 + f.r.random() * 0.05
            f.quad((s * 0.5, 0, z0, d - 0.08, 1.18, 0), (s * 0.5, 0, z1, d - 0.08, 1.18, 0), (s * 0.5, 0, z1, d, 1.18 + h, 0), (s * 0.5, 0, z0, d, 1.18 + h, 0), NEIGE_COL, NEIGE)
            f.quad((s * 0.5, 0, z0, d + 0.08, 1.18, 0), (s * 0.5, 0, z1, d + 0.08, 1.18, 0), (s * 0.5, 0, z1, d, 1.18 + h, 0), (s * 0.5, 0, z0, d, 1.18 + h, 0), NEIGE_COL, NEIGE)
    # tapis de neige tassée sur le tablier
    f.quad((-0.5, 0, -0.5, 0.05, 0.02, 0), (0.5, 0, -0.5, -0.05, 0.02, 0), (0.5, 0, 0.5, -0.05, 0.02, 0), (-0.5, 0, 0.5, 0.05, 0.02, 0), NEIGE_COL, NEIGE)
    f = forme("pont_culee", (1, 3, 1))  # massif de pierre, sommet à y = 0, descend de 1 unité
    c = [(-0.5, -0.35), (0.5, -0.35), (0.5, 0.75), (-0.5, 0.75)]
    haut_ = [(x, 0, 0, dx, -0.16, z) for (x, z), dx in zip(c, (-0.35, 0.35, 0.35, -0.35))]
    bas_ = [(x, -1, 0, dx * 2, 0, z * 1.6) for (x, z), dx in zip(c, (-0.35, 0.35, 0.35, -0.35))]
    for i in range(4):
        j = (i + 1) % 4
        f.quad(bas_[i], bas_[j], haut_[j], haut_[i], PIERRE, PIERRE_M)
    f.quad(*haut_, PIERRE)


panneaux()
bord()
machines()
terrasses()
montagne()
neige_au_pied()
jeu()
ecrire("objets/modules.glb", formes)
