"""Modules d'architecture des six stations.

blender --background --factory-startup --python outils/blender/bati.py

Travée : x le long du mur (ancre -0.5..0.5 = largeur), y vers le haut (0 = plancher), z vers la rue.
Toit   : ancres x, z -0.5..0.5 d'un égout à l'autre, y 0..1 de l'égout au faîte.
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from atelier import *  # noqa: E402,F403

PIERRE_M, PLANCHES, BARDAGE, TOLE, LAUZE = 7, 8, 9, 10, 11
BLANC = P["PAPER"]
GRES = mele(P["VERMILION"], P["PAPER"], 0.55)
GRES = fonce(mele(mele(GRES, P["STONE"], 0.35), P["WOOD_NEW"], 0.3), 0.12)
CEDRE = mele(P["WOOD_NEW"], P["STONE"], 0.55)
RONDIN = mele(mele(P["WOOD_NEW"], P["YELLOW"], 0.10), P["STONE"], 0.28)
NOIR = mele(mele(P["INK"], P["WOOD_OLD"], 0.45), P["STONE"], 0.12)
ACIER_NOIR = mele(mele(P["STEEL"], P["INK"], 0.6), P["WOOD_OLD"], 0.4)
formes: list[Forme] = []
SUFFIXE = ""  # "_m" : version allégée, vue entre 60 et 200 m


class Piece(Forme):
    """Pièce de façade : un point (x, y, z) est en mètres et ne s'étire jamais ; seule une ancre explicite suit la travée."""

    def base(self, p) -> np.ndarray:
        p = np.asarray(p, dtype=float)
        return p if p.size == 6 else pt((0, 0, 0), p)

    def boite(self, centre, taille, col, mat=FIXE, neige=1.0, ch=0.0, r=None, haut=1.0, dessus=None) -> None:
        """Arêtes abattues de 8 à 20 mm sur les pièces assez grosses pour qu'on les voie."""
        if not ch and not SUFFIXE and mat != LAMPE and min(taille) > 0.07 and max(taille) > 0.4:
            ch = min(0.02, 0.1 * min(taille))
        super().boite(centre, taille, col, mat, neige, ch, r, haut, dessus)


def forme(nom, taille=(1, 1, 1), ancre=False) -> Forme:
    """`ancre` : volume entièrement étiré (murs, toits), où un point (x, y, z) suit l'échelle."""
    f = (Forme if ancre else Piece)(nom + SUFFIXE, taille)
    formes.append(f)
    return f


def en_ancre(f) -> None:
    """Pièce agrandie d'un bloc : ses écarts deviennent des ancres et suivent l'échelle."""
    f.tris = [(*[pt(f.lieu(p)) for p in t[:3]], *t[3:]) for t in f.tris]


# ------------------------------------------------------------------ fenêtres

def fenetre(f, x, y, l, h, nx=2, ny=2, cadre=BLANC, z=0.0, ep=0.10, appui=BOIS, montant=0.045) -> None:
    """Fenêtre complète : vitre, dormant en saillie, petits bois, appui et sa neige."""
    f.quad((0, 0, 0, x - l / 2, y, z + 0.02), (0, 0, 0, x + l / 2, y, z + 0.02),
           (0, 0, 0, x + l / 2, y + h, z + 0.02), (0, 0, 0, x - l / 2, y + h, z + 0.02), VERRE, VITRE)
    e = 0.09
    if SUFFIXE:
        plan = lambda x0, y0, w, k, zz, c: f.quad((0, 0, 0, x0 - w / 2, y0, zz), (0, 0, 0, x0 + w / 2, y0, zz), (0, 0, 0, x0 + w / 2, y0 + k, zz), (0, 0, 0, x0 - w / 2, y0 + k, zz), c)
        plan(x, y - e, l + 2 * e, h + 2 * e, z + 0.008, cadre)
        for i in range(1, nx):
            plan(x - l / 2 + l * i / nx, y, 0.07, h, z + 0.032, cadre)
        if appui:
            f.boite((x, y - 0.03, z + 0.10), (l + 0.34, 0.2, 0.26), appui)
        return
    for s in (-1, 1):
        f.boite((x + s * (l / 2 + e / 2 - 0.02), y + h / 2, z + 0.05), (e, h + e, 0.10 + ep * 0.5), cadre)
    f.boite((x, y + h + e / 2 - 0.02, z + 0.06), (l + e * 2, e, 0.12 + ep * 0.5), cadre)
    for i in range(1, nx):
        f.boite((x - l / 2 + l * i / nx, y + h / 2, z + 0.04), (montant * (1.6 if nx % 2 == 0 and i == nx // 2 else 1), h, 0.05), cadre)
    for j in range(1, ny):
        f.boite((x, y + h * j / ny, z + 0.035), (l, montant, 0.045), cadre)
    if appui:
        f.boite((x, y - 0.07, z + 0.10), (l + 0.34, 0.12, 0.26), appui, neige=0.4)
        f.boite((x + f.bruit(0.04), y + 0.045, z + 0.12), (l + 0.24, 0.13, 0.22), NEIGE_COL, NEIGE, haut=0.86)


def volets(f, x, y, l, h, lv=None, barres="z", col=(1, 1, 1), mat=TEINTE_B) -> None:
    lv = lv or l * 0.46
    if SUFFIXE:
        for s in (-1, 1):
            cx = x + s * (l / 2 + 0.10 + lv / 2)
            f.quad(*[(0, 0, 0, cx + a * lv / 2, y + b * h, 0.07 + 0.06 * a * s) for a, b in ((-1, 0), (1, 0), (1, 1), (-1, 1))], col, mat, 0)
        return
    for s in (-1, 1):
        cx = x + s * (l / 2 + 0.10 + lv / 2)
        a = s * f.r.uniform(4, 14)
        r = rot("y", a)
        c = np.array((cx, y + h / 2, 0.07 + abs(math.sin(math.radians(a))) * lv / 2))
        f.boite(c, (lv, h + 0.06, 0.045), f.ton(col, 0.05), mat, 0.2, r=r)
        for t in (0.22, 0.78):
            f.boite(c + r @ np.array((0, (t - 0.5) * h, 0.036)), (lv * 0.92, 0.09, 0.035), fonce(col, 0.22), mat, r=r)
        if barres == "z":
            p = [c + r @ np.array((-s * lv * 0.4, -0.24 * h, 0.031)), c + r @ np.array((s * lv * 0.4, 0.24 * h, 0.031))]
            f.poutre(p[0], p[1], 0.035, 0.08, fonce(col, 0.22), mat, neige=0, bouts=False)


def jardiniere(f, x, y, l) -> None:
    if SUFFIXE:
        f.boite((x, y + 0.05, 0.32), (l, 0.3, 0.22), BOIS)
        return
    f.boite((x, y, 0.32), (l, 0.2, 0.22), BOIS, haut=1.08)
    f.coussin((x, y + 0.1, 0.32), l * 1.02, 0.24, 0.13, 3, 1)


def porte(f, x, l, h, col, vitree=False, z=0.02, cadre=BOIS) -> None:
    f.boite((x, h / 2, z), (l + 0.04, h, 0.08), col)  # pris dans les montants
    if SUFFIXE:
        f.boite((x, h + 0.13, z + 0.06), (l + 0.5, 0.2, 0.26), cadre)
        return
    n = max(int(l / 0.2), 3)
    for i in range(n):
        f.boite((x - l / 2 + (i + 0.5) * l / n, h * (0.22 if vitree else 0.5), z + 0.05), (l / n * 0.86, h * (0.4 if vitree else 0.94), 0.03), f.ton(col, 0.12))
    if vitree:
        f.quad(*[(0, 0, 0, x + sx * l * 0.38, y, z + 0.055) for sx, y in ((-1, h * 0.48), (1, h * 0.48), (1, h * 0.92), (-1, h * 0.92))], VERRE, VITRE)
        f.boite((x, h * 0.7, z + 0.06), (0.05, h * 0.46, 0.03), col)
    for s in (-1, 1):
        f.boite((x + s * (l / 2 + 0.08), h / 2 + 0.05, z + 0.04), (0.16, h + 0.1, 0.2), cadre)
    f.boite((x, h + 0.13, z + 0.06), (l + 0.5, 0.2, 0.26), cadre)
    f.boite((x + l * 0.36, h * 0.48, z + 0.09), (0.05, 0.16, 0.05), ACIER_NOIR)
    f.boite((x, 0.05, 0.45), (l + 0.5, 0.16, 0.9), PIERRE, PIERRE_M)


def auvent(f, x, y, l, prof, col=BOIS, couv=BOIS_NOIR) -> None:
    f.poutre((x, y + 0.42, 0.02), (x, y, prof), l, 0.07, couv)
    if SUFFIXE:
        return
    f.coussin((x, y + 0.24, prof * 0.52), l * 1.02, prof * 1.02, 0.26, 3, 2, r=rot("x", math.degrees(math.atan2(0.42, prof))))
    for s in (-1, 1):
        f.poutre((x + s * l * 0.42, y - 0.55, 0.03), (x + s * l * 0.42, y - 0.02, prof * 0.8), 0.1, 0.1, col)


def lanterne(f, x, y, z=0.0) -> None:
    if SUFFIXE:
        return
    f.boite((x, y + 0.2, z + 0.12), (0.05, 0.05, 0.26), ACIER_NOIR)
    f.boite((x, y, z + 0.22), (0.15, 0.24, 0.15), mele(P["YELLOW"], P["PAPER"], 0.35), LAMPE, haut=1.2)
    f.tour((x, y + 0.13, z + 0.22), [(0.14, 0), (0.0, 0.12)], 4, ACIER_NOIR, decale=math.pi / 4)


# ------------------------------------------------------------------ balcons

def balcon(nom, prof=1.25, style="planches", col=BOIS, dalle=None, fixe=FIXE) -> Forme:
    """Un segment de balcon de la largeur d'une travée ; les segments s'enchaînent."""
    f = forme(nom, (3, 1, 1))
    g, d = (-0.5, 0, 0), (0.5, 0, 0)

    def lisse(y, z, h, e, c, neige=1.0):
        f.poutre((*g, 0, y, z), (*d, 0, y, z), e, h, c, fixe, neige, bouts=False)

    if dalle:
        lisse(-0.02, prof / 2, 0.2, prof + 0.06, dalle)
    else:
        lisse(0.0, prof / 2, 0.09, prof, BOIS)
        lisse(-0.1, prof - 0.05, 0.16, 0.12, BOIS_NOIR)
        for t in (-0.36, 0.36):
            f.poutre((t, 0, 0, 0, -0.14, 0), (t, 0, 0, 0, -0.14, prof + 0.12), 0.14, 0.18, BOIS_NOIR)
            f.poutre((t, 0, 0, 0, -0.85, 0.02), (t, 0, 0, 0, -0.2, prof * 0.68), 0.12, 0.12, BOIS_NOIR)
    z = prof - 0.05
    if SUFFIXE:
        f.tris.clear()
        lisse(-0.02, prof / 2, 0.2, prof, dalle or BOIS)
        lisse(1.08, z, 0.14, 0.14, NEIGE_COL if style != "verre" else col)
        if style in ("barreaux", "rondins"):  # quelques montants suffisent à lire un garde-corps ajouré
            n, w = (10, 0.05) if style == "barreaux" else (3, 0.16)
            for i in range(n):
                t = -0.5 + (i + 0.5) / n
                f.quad(*[(t, 0, 0, x, y, z) for x, y in ((-w / 2, 0), (w / 2, 0), (w / 2, 1.04), (-w / 2, 1.04))], col, FIXE, 0)
            if style == "rondins":
                for a, b, e in ((0.2, 0.96, z + 0.03), (0.96, 0.2, z - 0.03)):
                    f.quad((*g, 0, a - 0.06, e), (*d, 0, b - 0.06, e), (*d, 0, b + 0.06, e), (*g, 0, a + 0.06, e), col, FIXE, 0)
            return f
        mat = VITRE if style == "verre" else {"lames": PLANCHES}.get(style, BARDAGE)
        f.quad((*g, 0, 0.06, z), (*d, 0, 0.06, z), (*d, 0, 1.02, z), (*g, 0, 1.02, z), col, mat, 0)
        return f
    lisse(1.03, z, 0.09, 0.16, fonce(col, 0.12))
    # neige oubliée sur la main courante, par paquets
    for a, b in ((-0.48, -0.1), (-0.02, 0.3), (0.34, 0.49)):
        f.poutre((a, 0, 0, 0, 1.13, z), (b, 0, 0, 0, 1.12, z), 0.14, 0.12, NEIGE_COL, NEIGE)
    if style == "planches":  # planches chantournées
        lisse(0.16, z, 0.08, 0.08, fonce(col, 0.2))
        for t in (-0.47, 0, 0.47):  # montants, de la dalle à la main courante
            f.boite((t, 0, 0, 0, 0.51, z - 0.05), (0.08, 0.98, 0.08), fonce(col, 0.3))
        n = 13
        for i in range(n):
            t = -0.5 + (i + 0.5) / n
            c = f.ton(col, 0.12)
            w = 0.085
            prof_ = [(-w, 0.1), (w, 0.1), (w, 0.32), (w * 0.45, 0.42), (w, 0.55), (w * 0.8, 0.78), (w, 0.98), (-w, 0.98), (-w * 0.8, 0.78), (-w, 0.55), (-w * 0.45, 0.42), (-w, 0.32)]
            for q in (prof_[:4] + prof_[10:], prof_[3:6] + prof_[8:11], prof_[5:9]):
                f.face([(t, 0, 0, x, y, z + 0.02) for x, y in q], c, fixe)
    elif style == "lames":  # lames couchées
        for j in range(5):
            lisse(0.18 + j * 0.175, z, 0.13, 0.045, f.ton(col, 0.12), 0.25)
        for t in (-0.47, 0, 0.47):
            f.boite((t, 0, 0, 0, 0.55, z - 0.06), (0.08, 1.05, 0.08), fonce(col, 0.3))
    elif style == "debout":  # bardage vertical serré
        for i in range(15):
            t = -0.5 + (i + 0.5) / 15
            f.boite((t, 0, 0, 0, 0.53 + f.bruit(0.02), z), (0.155, 0.98, 0.04), f.ton(col, 0.14), fixe)
        lisse(0.3, z - 0.05, 0.08, 0.05, fonce(col, 0.3))
    elif style == "rondins":  # croisillons de rondins écorcés
        lisse(0.2, z, 0.12, 0.12, col)
        for t in (-0.5, 0.0):
            f.tube([(t, 0, 0, 0, 0, z), (t, 0, 0, 0, 1.2, z)], 0.09, 6, col)
        for a, b in ((-0.47, -0.03), (0.03, 0.47)):
            f.tube([(a, 0, 0, 0, 0.24, z), (b, 0, 0, 0, 0.96, z)], 0.05, 5, f.ton(col, 0.1), bouts=False)
            f.tube([(a, 0, 0, 0, 0.96, z), (b, 0, 0, 0, 0.24, z)], 0.05, 5, f.ton(col, 0.1), bouts=False)
    elif style == "barreaux":  # garde-corps fin métallique
        lisse(0.12, z, 0.05, 0.05, col)
        for i in range(17):
            t = -0.5 + (i + 0.5) / 17
            f.poutre((t, 0, 0, 0, 0.1, z), (t, 0, 0, 0, 1.02, z), 0.028, 0.028, col, bouts=False)
    elif style == "verre":
        f.quad((*g, 0, 0.12, z), (*d, 0, 0.12, z), (*d, 0, 0.98, z), (*g, 0, 0.98, z), clair(VERRE, 0.2), VITRE)
        for t in (-0.49, -0.16, 0.16, 0.49):
            f.boite((t, 0, 0, 0, 0.5, z), (0.05, 1.05, 0.07), col)
    f.coussin((0, 0, 0, 0, 0.05, prof * 0.5), 2.2, prof * 0.7, 0.14, 3, 1)
    return f


def joue(nom, prof, col, mat=FIXE, haut=1.05) -> None:
    """Retour de balcon, à chaque bout de file."""
    f = forme(nom)
    n = 5
    for i in range(n):
        f.boite((0, haut / 2, (i + 0.5) * prof / n), (0.05, haut, prof / n * 0.8), f.ton(col, 0.1), mat)
    f.boite((0, 0.12, prof / 2), (0.09, 0.1, prof), fonce(col, 0.2), mat)
    f.boite((0, haut + 0.02, prof / 2), (0.14, 0.09, prof + 0.05), fonce(col, 0.15), mat)


# ------------------------------------------------------------------ toits

def pente(points):
    return points


PROFILS = {
    "pignon": [(-0.5, 0), (0, 1), (0.5, 0)],
    "mansarde": [(-0.5, 0), (-0.36, 0.62), (0, 1), (0.36, 0.62), (0.5, 0)],
    "mono": [(-0.5, 0), (0.5, 1)],
    "papillon": [(-0.5, 1), (0.12, 0), (0.5, 0.72)],
    "plat": [(-0.5, 0.06), (0.5, 0)],
}
# croupes : (hauteur où commence la croupe, recul du faîte en fraction de longueur)
CROUPES = {"croupe": (0.55, 0.16), "quatre_pans": (0.0, 0.30)}


def haut_de(prof, z):
    for (a, ya), (b, yb) in zip(prof, prof[1:]):
        if a - 1e-9 <= z <= b + 1e-9:
            return ya + (yb - ya) * (z - a) / (b - a)
    return 0.0


def toit(nom, genre, couv, ep_neige=0.38, fin=True, reste=1.0) -> None:
    """Toit épais, sous-face en planches, pannes apparentes et manteau de neige irrégulier."""
    f = forme(nom, (12, 3, 10), True)
    prof = PROFILS["pignon" if genre in CROUPES else genre]
    y0, recul = CROUPES.get(genre, (2.0, 0.0))
    ep = 0.24

    def x_bord(z):
        return 0.5 - recul * max(0.0, (haut_de(prof, z) - y0) / (1 - y0) if y0 < 1 else 0.0)

    zs = [p[0] for p in prof]
    if 0 < y0 < 1:
        zs = sorted(set(zs + [-0.5 + 0.5 * y0, 0.5 - 0.5 * y0]))
    us = [-0.5, 0.0, 0.5]
    mat = {"lauze": LAUZE, "tole": TOLE, "bardeau": LAUZE}[couv]
    col = {"lauze": mele(PIERRE, P["INK"], 0.2), "tole": BLANC, "bardeau": BOIS}[couv]
    rive = BOIS_NOIR if couv != "tole" else ACIER_NOIR
    sommet = lambda u, z, dy=0.0: (2 * u * x_bord(z), haut_de(prof, z), z, 0, dy, 0)
    for a, b in zip(zs, zs[1:]):
        for u, w in zip(us, us[1:]):
            f.quad(sommet(u, a), sommet(w, a), sommet(w, b), sommet(u, b), col, mat, 0.9 if reste == 1 else 0.25)
            f.quad(sommet(u, a, -ep), sommet(w, a, -ep), sommet(w, b, -ep), sommet(u, b, -ep), BOIS, PLANCHES if fin else FIXE, 0)
        for u in (-0.5, 0.5):  # rives
            f.quad(sommet(u, a), sommet(u, b), sommet(u, b, -ep), sommet(u, a, -ep), rive, neige=0)
    for z in (-0.5, 0.5):  # égouts
        f.quad(sommet(-0.5, z), sommet(0.5, z), sommet(0.5, z, -ep), sommet(-0.5, z, -ep), rive, neige=0)
    if genre in CROUPES:
        za = -0.5 + 0.5 * y0
        for s in (-1, 1):
            f.tri(sommet(0.5 * s, za), sommet(0.5 * s, -za), sommet(0.5 * s, 0), col, mat, 0.9)
            f.tri(sommet(0.5 * s, za, -ep), sommet(0.5 * s, -za, -ep), sommet(0.5 * s, 0, -ep), BOIS, neige=0)
            f.quad(sommet(0.5 * s, za), sommet(0.5 * s, -za), sommet(0.5 * s, -za, -ep), sommet(0.5 * s, za, -ep), rive, neige=0)
    if fin and genre not in ("plat", "quatre_pans"):  # bouts de pannes et planches de rive
        for s in (-1, 1):
            for z in ([-0.42, -0.2, 0.0, 0.2, 0.42] if genre != "croupe" else [-0.42, -0.3, 0.3, 0.42]):
                y = haut_de(prof, z)
                f.poutre((0.5 * s, y, z, -s * 1.5, -ep - 0.12, 0), (0.5 * s, y, z, -s * 0.12, -ep - 0.12, 0), 0.2, 0.24, BOIS_NOIR)
            for a, b in zip(zs, zs[1:]):
                f.poutre((*sommet(0.5 * s, a)[:3], s * 0.05, -0.14, 0), (*sommet(0.5 * s, b)[:3], s * 0.05, -0.14, 0), 0.06, 0.36, rive, neige=0.3, bouts=False)
    # --- manteau de neige : bord roulé, dessus bosselé, surplomb à l'égout
    nu = 9 if fin else 1
    nv = 2 if fin else 1
    X = [(-0.5, -0.07, 0.0), (-0.5, 0.0, 0.75), (-0.5, 0.35, 1.0)] if fin else [(-0.5, -0.05, 0.0), (-0.5, 0.12, 1.0)]
    milieu = [(-0.5 + i / nu, 0.0, 1.0) for i in range(1, nu)]
    X = X + milieu + [(-a, -b, c) for a, b, c in reversed(X)]
    Z = [(-0.5, -0.1, 0.0), (-0.5, -0.13, 0.7), (-0.5, 0.3, 1.0)] if fin else [(-0.5, -0.08, 0.0), (-0.5, 0.1, 1.0)]
    Zm = []
    for a, b in zip(zs, zs[1:]):
        for j in range(1, nv + 1):
            z = a + (b - a) * j / nv
            if z < 0.499:
                Zm.append((z, 0.0, 1.0))
    Z = Z + Zm + [(-a, -b, c) for a, b, c in reversed(Z)]
    if reste < 1:  # la neige a glissé : bas de pente nu, bord déchiqueté
        Z = [(max(min(a, reste * 0.5), -reste * 0.5), b, c) for a, b, c in Z]
    g = []
    phase = f.r.uniform(0, 6)  # bord ondulé, sans dents
    decal = [-0.012 + 0.016 * math.sin(phase + 1.1 * i) + f.r.uniform(-0.006, 0.006) for i in range(len(X))]
    for i, (u, du, wu) in enumerate(X):
        l = []
        for z, dz, wz in Z:
            zz = z
            if reste < 1 and abs(abs(z) - reste * 0.5) < 1e-6:
                zz = math.copysign(abs(z) + decal[i] * 2.2, z)
            w = min(wu, wz)
            h = 0.0 if w == 0 else ep_neige * w * (1 + f.bruit(0.16 if fin else 0.05))
            interieur = wu == 1 and wz == 1
            jx = f.bruit(0.02) if interieur and fin and abs(u) < 0.49 else 0
            l.append((2 * u * x_bord(zz) + jx, haut_de(prof, zz), zz, du, h - (0.05 if w == 0 else 0), dz))
        g.append(l)
    for i in range(len(X) - 1):
        for j in range(len(Z) - 1):
            f.quad(g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1], NEIGE_COL, NEIGE)
    if genre in CROUPES:
        za = -0.5 + 0.5 * y0
        for s in (-1, 1):
            n = 4 if fin else 1
            rangs = []
            for j in range(n + 1):
                t = j / n
                z = za * (1 - t)
                k = max(int((1 - t) * 5), 1) if fin else 1
                rangs.append([(*sommet(0.5 * s, z)[:2], z * (1 - 2 * i / k), 0.0 if j else s * 0.12, ep_neige * (0.95 + f.bruit(0.12)), 0) for i in range(k + 1)])
            for a, b in zip(rangs, rangs[1:]):
                for i in range(len(a) - 1):
                    m = min(int(i * (len(b) - 1) / max(len(a) - 1, 1)), len(b) - 1)
                    m2 = min(int((i + 1) * (len(b) - 1) / max(len(a) - 1, 1)), len(b) - 1)
                    f.tri(a[i], a[i + 1], b[m2], NEIGE_COL, NEIGE)
                    if m != m2:
                        f.tri(a[i], b[m2], b[m], NEIGE_COL, NEIGE)
            a = rangs[0]
            for i in range(len(a) - 1):
                f.quad(a[i], a[i + 1], (*a[i + 1][:3], s * 0.06, -0.05, 0), (*a[i][:3], s * 0.06, -0.05, 0), NEIGE_COL, NEIGE)


def pignon(nom, genre, mat=TEINTE_A) -> None:
    """Pointe du mur sous le toit : plan x = 0, z -0.5..0.5, vers +x."""
    f = forme(nom, (1, 3, 10), True)
    prof = PROFILS["pignon" if genre in CROUPES else genre]
    y0 = CROUPES.get(genre, (2.0, 0))[0]
    pts = [(0, y, z) for z, y in prof]
    if y0 < 1:
        pts = [(0, 0, -0.5), (0, y0, -0.5 + 0.5 * y0), (0, y0, 0.5 - 0.5 * y0), (0, 0, 0.5)] if y0 > 0 else [(0, 0, -0.5), (0, 0.01, 0), (0, 0, 0.5)]
    if genre == "mono":
        pts = [(0, 0, -0.5), (0, 1, 0.5), (0, 0, 0.5)]
    if genre == "papillon":
        pts = [(0, 0, -0.5), (0, 1, -0.5), (0, 0, 0.12), (0, 0.72, 0.5), (0, 0, 0.5)]
        f.tri(pts[0], pts[1], pts[2], BLANC, mat)
        f.tri(pts[2], pts[3], pts[4], BLANC, mat)
        return
    f.face(pts, BLANC, mat)


# ------------------------------------------------------------------ corps

def corps() -> None:
    f = forme("corps", (12, 5.8, 10), True)
    A = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
    for i in range(4):
        (a, b), (c, d) = A[i], A[(i + 1) % 4]
        f.quad((a, 0, b), (c, 0, d), (c, 1, d), (a, 1, b), BLANC, TEINTE_A, 0)
    f.quad(*[(a, 1, b) for a, b in A], NEIGE_COL, NEIGE)
    f = forme("corps_loin", (12, 5.8, 10), True)
    for i in range(4):
        (a, b), (c, d) = A[i], A[(i + 1) % 4]
        f.quad((a, 0, b), (c, 0, d), (c, 1, d), (a, 1, b), (0.9, 0, 0), FACADE, 0)
    f.quad(*[(a, 1, b) for a, b in A], NEIGE_COL, NEIGE)
    for nom, mat, col in (("socle_mur", PIERRE_M, PIERRE), ("socle_beton", FIXE, BETON)):
        f = forme(nom, (12, 1.5, 10), True)
        e = 0.12
        bas = [(a, 0, b, math.copysign(e * 1.6, a), 0, math.copysign(e * 1.6, b)) for a, b in A]
        haut = [(a, 1, b, math.copysign(e, a), 0, math.copysign(e, b)) for a, b in A]
        mur = [(a, 1, b, 0, 0.09, 0) for a, b in A]
        for i in range(4):
            j = (i + 1) % 4
            f.quad(bas[i], bas[j], haut[j], haut[i], col, mat, 0.2)
            f.quad(haut[i], haut[j], mur[j], mur[i], clair(col, 0.1), FIXE, 1.0)
    # congère au pied du mur : une travée, bouts fermés, bord libre enfoncé sous la neige
    coupe = ((-0.5, 0.40), (0.0, 0.33), (0.5, 0.17), (1.1, 0.02), (1.9, -1.0))
    for k in range(3):
        f = forme(f"congere_{k}", (3, 1, 1))
        n = 6
        lignes = []
        for i in range(n + 1):
            b = 0 if i in (0, n) else 1
            k_ = 1 + b * f.bruit(0.25)
            lignes.append([(-0.5 + i / n, 0, 0, 0, y * k_ if y > 0 else y, z * (1 + b * f.bruit(0.06))) for z, y in coupe])
        for a, b in zip(lignes, lignes[1:]):
            for j in range(4):
                f.quad(a[j], a[j + 1], b[j + 1], b[j], NEIGE_COL, NEIGE)
        for l in (lignes[0], lignes[-1]):
            f.face([*l, (*l[0][:4], -1.0, l[0][5])], NEIGE_COL, NEIGE)
    f = forme("congere_coin")
    tours = [[(0, 0, 0, z * math.sin(a), y, z * math.cos(a)) for z, y in coupe[1:]] for a in (math.pi / 2 * i / 4 for i in range(5))]
    for a, b in zip(tours, tours[1:]):
        for j in range(3):
            f.quad(a[j], a[j + 1], b[j + 1], b[j], NEIGE_COL, NEIGE)
    # bloc de maçonnerie : perron, marche, assise d'annexe ; descend jusqu'au sol, neige dessus
    f = forme("dalle", (3, 1, 2), True)
    for i in range(4):
        (a, b), (c, d) = A[i], A[(i + 1) % 4]
        r = lambda a, b, y, e: (a, y, b, math.copysign(e, a), 0, math.copysign(e, b))
        f.quad(r(a, b, 0, 0), r(c, d, 0, 0), (*r(c, d, 1, 0)[:4], -0.05, 0), (*r(a, b, 1, 0)[:4], -0.05, 0), PIERRE, PIERRE_M, 0.2)
        f.quad((*r(a, b, 1, 0)[:4], -0.05, 0), (*r(c, d, 1, 0)[:4], -0.05, 0), r(c, d, 1, -0.05), r(a, b, 1, -0.05), clair(PIERRE, 0.1), FIXE, 0.2)
    f.quad(*[(a, 1, b, math.copysign(-0.05, a), 0, math.copysign(-0.05, b)) for a, b in A], clair(PIERRE, 0.12), FIXE, 0.35)


# ------------------------------------------------------------------ styles

def zermatt() -> None:
    noir = BOIS_NOIR
    f = forme("zer_fen_a", (3, 1, 1))
    fenetre(f, 0, 0.95, 0.95, 1.15, 2, 3, BLANC)
    volets(f, 0, 0.95, 0.95, 1.15)
    f = forme("zer_fen_b", (3, 1, 1))
    for x in (-0.55, 0.55):
        fenetre(f, x, 1.0, 0.8, 1.0, 2, 2, BLANC, appui=None)
    f.boite((0, 0.92, 0.12), (2.3, 0.13, 0.28), BOIS)
    jardiniere(f, 0, 0.82, 2.1)
    f = forme("zer_fen_c", (3, 1, 1))
    fenetre(f, 0, 1.05, 0.7, 0.8, 2, 2, BOIS)
    f.boite((0, 1.915, 0.08), (1.25, 0.16, 0.2), noir)
    f = forme("zer_baie", (3, 1, 1))  # hôtel : porte-fenêtre de balcon
    fenetre(f, 0, 0.12, 1.7, 2.1, 3, 1, BLANC, appui=None)
    f.boite((0, 2.4, 0.08), (2.5, 0.2, 0.2), noir)
    for s in (-1, 1):
        f.boite((1.18 * s, 1.35, 0.05), (0.16, 2.3, 0.14), noir)
    f = forme("zer_porte", (3, 1, 1))
    porte(f, 0, 1.05, 2.05, BOIS, True, cadre=noir)
    auvent(f, 0, 2.45, 2.0, 1.1)
    lanterne(f, 0.85, 1.75)
    # croisement des madriers à l'angle
    f = forme("zer_angle", ancre=True)
    for i in range(10):
        y = 0.145 + i * 0.29
        c = f.ton(clair(noir, 0.05), 0.1)
        if i % 2:
            f.boite((0.05 + f.bruit(0.03), y, -0.12), (0.44, 0.25, 0.2), c)
        else:
            f.boite((-0.12, y, 0.05 + f.bruit(0.03)), (0.2, 0.25, 0.44), c)
    # raccard : pilotis à disque de pierre
    f = forme("zer_pilotis", (5, 1, 4))
    for ax in (-0.42, 0.42):
        for az in (-0.42, 0.42):
            f.boite((ax, 0, az, 0, 0.35, 0), (0.42, 0.9, 0.42), f.ton(BOIS_NOIR, 0.15), haut=0.6)
            f.tour((ax, 0, az, 0, 0.82, 0), [(0.36, 0), (0.44, 0.07), (0.36, 0.15)], 9, PIERRE, decale=f.r.random(), irr=0.08)
            f.boite((ax, 0, az, 0, 1.02, 0), (0.24, 0.18, 0.24), BOIS_NOIR)
    for az in (-0.42, 0.42):
        f.poutre((-0.5, 0, az, -0.25, 1.2, 0), (0.5, 0, az, 0.25, 1.2, 0), 0.26, 0.26, BOIS_NOIR)
    f.poutre((-0.5, 0, -0.5, 0, 1.34, 0), (0.5, 0, -0.5, 0, 1.34, 0), 0.01, 0.05, BOIS)
    f.quad((-0.5, 0, -0.5, 0, 1.33, 0), (0.5, 0, -0.5, 0, 1.33, 0), (0.5, 0, 0.5, 0, 1.33, 0), (-0.5, 0, 0.5, 0, 1.33, 0), BOIS_NOIR)
    f = forme("zer_raccard_porte", (3, 1, 1))
    porte(f, 0, 0.9, 1.6, BOIS, cadre=noir)
    f = forme("zer_echelle", (1, 1.6, 1))  # du seuil (0) au sol (-1)
    n = 7
    for i in range(n):
        k = (i + 0.6) / n
        f.poutre((0, -k, 0, -0.28, 0, 0.12 + k * 0.75), (0, -k, 0, 0.28, 0, 0.12 + k * 0.75), 0.06, 0.05, BOIS)
    for s in (-0.3, 0.3):
        f.poutre((0, -1, 0, s, -0.25, 0.9), (0, 0, 0, s, 0.12, 0.1), 0.06, 0.09, BOIS)
    balcon("zer_balcon", 1.2, "planches", BOIS)
    balcon("zer_balcon_b", 1.2, "lames", mele(BOIS, P["WOOD_OLD"], 0.6))
    joue("zer_joue", 1.2, BOIS)


def tignes() -> None:
    creme = clair(BLANC, 0.1)
    bois = mele(P["WOOD_OLD"], P["WOOD_NEW"], 0.25)
    # grands ensembles : loggias entre refends
    for k, style in enumerate(("lames", "debout", "verre")):
        f = forme(f"tig_loggia_{k}", (3.2, 1, 1))
        fenetre(f, 0.25, 0.1, 1.9, 2.15, 2 if k else 3, 1, [BLANC, BOIS, ACIER_NOIR][k], appui=None)
        f.boite((-1.15, 1.2, 0.03), (0.75, 2.3, 0.06), [bois, creme, bois][k], BARDAGE)
        f.boite((-0.5, 0, 0, 0, 1.42, 0.64), (0.16, 2.96, 1.32), creme, TEINTE_A, 0.3)
        f.poutre((-0.5, 0, 0, 0, 2.5, 0.05), (0.5, 0, 0, 0, 2.5, 0.05), 0.12, 0.28, BETON)
    balcon("tig_balcon_0", 1.4, "lames", bois, BETON)
    balcon("tig_balcon_1", 1.4, "debout", bois, BETON)
    balcon("tig_balcon_2", 1.4, "verre", ACIER, BETON)
    balcon("tig_balcon_3", 1.4, "lames", mele(P["WOOD_NEW"], P["YELLOW"], 0.1), BETON)
    joue("tig_joue", 1.4, bois)
    f = forme("tig_fen_a", (3, 1, 1))
    fenetre(f, 0, 0.85, 1.25, 1.35, 2, 1, BLANC, appui=BETON)
    f.boite((-0.95, 1.52, 0.03), (0.55, 1.5, 0.06), bois, PLANCHES)
    f = forme("tig_fen_b", (3, 1, 1))
    fenetre(f, -0.5, 0.6, 0.65, 1.7, 1, 2, BOIS, appui=BETON)
    fenetre(f, 0.6, 1.4, 0.9, 0.9, 1, 1, BOIS, appui=BETON)
    f = forme("tig_fen_c", (3, 1, 1))  # chalet savoyard : volets pleins, linteau de bois
    fenetre(f, 0, 0.9, 1.0, 1.2, 2, 2, BOIS)
    f.boite((0, 2.25, 0.07), (1.5, 0.22, 0.2), BOIS_NOIR)
    volets(f, 0, 0.9, 1.0, 1.2, col=mele(BOIS, P["WOOD_NEW"], 0.4), mat=FIXE, barres="h")
    f = forme("tig_couronne", (3, 1, 1))  # couronnement métallique qui descend sur la façade
    for i in range(7):
        f.boite((-0.5 + (i + 0.5) / 7, 0, 0, 0, 1.45, 0.07), (0.06, 2.9, 0.08), BLANC, TEINTE_B)
    f.poutre((-0.5, 0, 0, 0, 1.45, 0.02), (0.5, 0, 0, 0, 1.45, 0.02), 0.06, 2.9, BLANC, TEINTE_B)
    fenetre(f, 0, 0.8, 1.1, 1.3, 1, 1, ACIER_NOIR, z=0.12, appui=ACIER_NOIR)
    f = forme("vitrine", (3, 1, 1))  # commerce de rez-de-chaussée
    fenetre(f, 0, 0.45, 2.5, 1.95, 3, 1, ACIER_NOIR, appui=BETON)
    f.boite((0, 2.62, 0.14), (2.8, 0.36, 0.16), BLANC, TEINTE_B)
    f.poutre((0, 2.42, 0.05), (0, 2.1, 1.15), 2.8, 0.05, BLANC, TEINTE_B)
    f.coussin((0, 2.29, 0.62), 2.7, 1.05, 0.12, 3, 1, r=rot("x", 16))
    f = forme("hall", (3, 1, 1))  # entrée d'immeuble
    porte(f, 0, 1.7, 2.15, ACIER_NOIR, True, cadre=BOIS)
    f.boite((0, 2.6, 0.8), (3.0, 0.22, 1.8), BETON)
    f.coussin((0, 2.7, 0.8), 3.0, 1.8, 0.3)
    for s in (-1.2, 1.2):
        f.boite((s, 1.25, 1.5), (0.3, 2.55, 0.3), PIERRE, PIERRE_M)
        lanterne(f, s, 1.9, 1.55)
    f = forme("tig_angle")
    for i in range(6):
        l = 0.55 if i % 2 else 0.36
        f.boite((0.05 - l / 2, 0.24 + i * 0.48, 0.0), (l, 0.44, 0.12), f.ton(PIERRE, 0.12))
        f.boite((0.0, 0.24 + i * 0.48, 0.05 - (0.91 - l) / 2), (0.12, 0.42, 0.91 - l), f.ton(PIERRE, 0.12))


def jackson() -> None:
    trim = mele(BOIS, P["WOOD_NEW"], 0.3)
    f = forme("jac_fen_a", (3, 1, 1))
    fenetre(f, 0, 0.8, 1.7, 1.5, 3, 1, mele(P["SPRUCE"], P["INK"], 0.3), appui=trim)
    f.boite((0, 2.46, 0.1), (2.3, 0.26, 0.24), trim, ch=0.03)
    for s in (-1, 1):
        f.boite((s * 1.0, 1.55, 0.07), (0.18, 1.6, 0.18), trim)
    f = forme("jac_fen_b", (3, 1, 1))
    for x in (-0.7, 0.7):
        fenetre(f, x, 0.75, 0.95, 1.6, 2, 3, BLANC, appui=trim)
    f.tube([(-1.45, 2.55, 0.12), (1.45, 2.55, 0.12)], 0.13, 7, RONDIN)
    f = forme("jac_fen_c", (3, 1, 1))
    fenetre(f, 0, 1.0, 1.0, 1.1, 2, 2, trim, appui=trim)
    volets(f, 0, 1.0, 1.0, 1.1, barres="h")
    f = forme("jac_baie", (3, 1, 1))
    fenetre(f, 0, 0.1, 2.3, 2.3, 3, 2, NOIR, appui=None)
    for s in (-1.36, 1.36):
        f.tube([(s, 0, 0.1), (s, 2.9, 0.1)], 0.15, 7, f.ton(RONDIN, 0.08), bouts=False)
    f = forme("jac_porte", (3, 1, 1))
    porte(f, 0, 1.3, 2.15, mele(P["SPRUCE"], P["INK"], 0.2), True, cadre=trim)
    for s in (-1.15, 1.15):  # porche de rondins sur piles de pierre
        f.boite((s, 0.4, 1.5), (0.62, 0.95, 0.62), PIERRE, PIERRE_M, haut=0.85)
        f.tube([(s, 0.85, 1.5), (s, 2.45, 1.5)], 0.14, 7, RONDIN)
        f.tube([(s, 1.9, 1.5), (s * 0.45, 2.5, 1.5)], 0.08, 6, RONDIN, bouts=False)
        lanterne(f, s * 0.8, 1.7)
    f.tube([(-1.6, 2.55, 1.5), (1.6, 2.55, 1.5)], 0.15, 7, RONDIN)
    f.tube([(0, 2.6, 1.55), (0, 3.45, 1.55)], 0.1, 6, RONDIN)
    for s in (-1, 1):
        f.poutre((0, 3.62, 0.95), (s * 1.95, 2.62, 0.95), 1.9, 0.12, BOIS_NOIR)
        f.coussin((s * 0.98, 3.2, 0.95), 2.2, 1.9, 0.32, 3, 2, r=rot("z", -s * 27.2))
        f.tube([(0, 3.4, 1.6), (s * 1.75, 2.6, 1.6)], 0.11, 6, RONDIN, bouts=False)
    f = forme("jac_angle")  # rondins croisés
    for i in range(8):
        y = 0.18 + i * 0.36
        c = f.ton(RONDIN, 0.12)
        if i % 2:
            f.tube([(-0.2, y, -0.14), (0.42 + f.bruit(0.06), y, -0.14)], 0.17, 7, c)
        else:
            f.tube([(-0.14, y, -0.2), (-0.14, y, 0.42 + f.bruit(0.06))], 0.17, 7, c)
    f = forme("jac_ferme", (1, 1, 1))  # ferme de charpente en pignon, plan x = 0
    f.tube([(0, 0, -0.42, 0.45, 0, 0), (0, 0, 0.42, 0.45, 0, 0)], 0.15, 7, RONDIN)
    f.tube([(0, 0, 0, 0.45, 0, 0), (0, 0.92, 0, 0.45, 0, 0)], 0.13, 7, RONDIN)
    for s in (-1, 1):
        f.tube([(0, 0.08, 0, 0.45, 0, 0), (0, 0.5, 0.22 * s, 0.45, 0, 0)], 0.10, 6, RONDIN, bouts=False)
    balcon("jac_balcon", 1.5, "rondins", RONDIN)
    joue("jac_joue", 1.5, RONDIN)


def poiana() -> None:
    chene = mele(P["WOOD_OLD"], P["WOOD_NEW"], 0.55)
    f = forme("poi_fen_a", (3, 1, 1))
    fenetre(f, 0, 0.85, 1.1, 1.35, 2, 2, chene)
    f.profil((0, 2.28, 0.02), [(-0.85, 0), (0.85, 0), (0.72, 0.16), (0.3, 0.3), (-0.3, 0.3), (-0.72, 0.16)], 0, 0.14, chene)
    jardiniere(f, 0, 0.72, 1.3)
    f = forme("poi_fen_b", (3, 1, 1))
    for x in (-0.68, 0.0, 0.68):
        fenetre(f, x, 0.8, 0.5, 1.5, 1, 2, chene, appui=None)
    f.boite((0, 0.72, 0.12), (2.2, 0.14, 0.26), chene)
    f.boite((0, 0.84, 0.13), (2.0, 0.12, 0.2), NEIGE_COL, NEIGE, haut=0.9)
    f = forme("poi_fen_c", (3, 1, 1))
    fenetre(f, 0, 0.95, 0.95, 1.2, 2, 2, BLANC)
    volets(f, 0, 0.95, 0.95, 1.2)
    f = forme("poi_baie", (3, 1, 1))  # hôtel : bandeau vitré
    fenetre(f, 0, 0.55, 2.55, 1.75, 4, 1, chene, appui=chene)
    f.boite((0, 0.24, 0.05), (2.9, 0.42, 0.1), chene, PLANCHES)
    f = forme("poi_porte", (3, 1, 1))
    porte(f, 0, 1.15, 2.1, chene, True, cadre=BOIS)
    auvent(f, 0, 2.5, 2.3, 1.4, chene, mele(P["VERMILION"], P["WOOD_OLD"], 0.6))
    for s in (-1, 1):  # poteaux sculptés du pridvor
        f.tour((s * 1.0, 0, 1.25), [(0.13, 0), (0.13, 0.35), (0.08, 0.5), (0.12, 0.9), (0.07, 1.25), (0.12, 1.6), (0.08, 1.9), (0.13, 2.1), (0.13, 2.4)], 6, chene)
    lanterne(f, 0.85, 1.8)
    f = forme("poi_angle")
    for i in range(6):
        f.boite((0.02, 0.24 + i * 0.48, 0.02), (0.36 + 0.14 * (i % 2), 0.44, 0.36 + 0.14 * ((i + 1) % 2)), f.ton(mele(PIERRE, BLANC, 0.3), 0.1), ch=0.02)
    balcon("poi_balcon", 1.3, "planches", chene)
    balcon("poi_balcon_b", 1.4, "barreaux", ACIER_NOIR, BETON)
    joue("poi_joue", 1.3, chene)


def niseko() -> None:
    f = forme("nis_fen_a", (3, 1, 1))
    fenetre(f, 0, 0.7, 2.0, 1.55, 2, 1, NOIR, appui=NOIR)
    f = forme("nis_fen_b", (3, 1, 1))
    fenetre(f, -0.75, 0.5, 0.6, 1.9, 1, 1, NOIR, appui=NOIR)
    fenetre(f, 0.65, 1.25, 1.1, 0.85, 2, 1, NOIR, appui=NOIR)
    f = forme("nis_fen_c", (3, 1, 1))  # petite maison : double châssis et caisson de volet roulant
    fenetre(f, 0, 0.95, 1.6, 1.1, 2, 1, mele(ACIER, BLANC, 0.6), appui=ACIER)
    f.boite((0, 2.22, 0.12), (1.95, 0.24, 0.26), mele(ACIER, BLANC, 0.4))
    f = forme("nis_baie", (3, 1, 1))
    fenetre(f, 0, 0.08, 2.6, 2.55, 3, 1, NOIR, appui=None)
    for i in range(9):  # brise-vue de cèdre
        f.boite((0.78 + i * 0.075, 1.36, 0.3), (0.035, 2.5, 0.09), f.ton(CEDRE, 0.1))
    for y in (0.14, 2.58):  # traverses qui tiennent les lames au mur
        f.boite((1.08, y, 0.16), (0.72, 0.07, 0.34), NOIR)
    f = forme("nis_porte", (3, 1, 1))  # sas d'entrée contre la neige
    r = [(-1.05, 0), (1.05, 0), (1.05, 2.3), (0, 2.75), (-1.05, 2.3)]
    f.profil((0, 0, 0), r, 0, 1.5, CEDRE, BARDAGE, flanc=CEDRE)
    fenetre(f, 0, 0.15, 1.5, 1.95, 2, 1, NOIR, z=1.5, appui=None)
    for s in (-1, 1):
        f.poutre((0, 2.85, 0.8), (s * 1.35, 2.27, 0.8), 1.9, 0.07, BLANC, TEINTE_B)
        f.coussin((s * 0.64, 2.62, 0.8), 1.45, 1.9, 0.42, 2, 2, r=rot("z", -s * 23.5))
    lanterne(f, 1.0, 1.9, 1.5)
    f = forme("nis_angle")
    f.boite((-0.02, 1.45, -0.02), (0.18, 2.9, 0.18), NOIR)
    f = forme("nis_escalier", (1, 1, 1))  # échelle à neige et cuve à fioul
    f.boite((0, 0.85, 0.55), (1.3, 0.85, 0.6), mele(ACIER, BLANC, 0.5), ch=0.12)
    f.coussin((0, 1.2, 0.55), 1.2, 0.56, 0.28)
    for s in (-0.5, 0.5):
        f.boite((s, 0.2, 0.55), (0.07, 0.6, 0.5), ACIER_NOIR)
    f.tube([(0.5, 0.6, 0.3), (0.8, 0.5, 0.1), (0.8, 2.4, 0.08)], 0.04, 5, ACIER_NOIR)
    balcon("nis_balcon", 1.5, "barreaux", NOIR, CEDRE)
    balcon("nis_balcon_b", 1.5, "lames", CEDRE, NOIR)
    joue("nis_joue", 1.5, NOIR)


def markstein() -> None:
    f = forme("mar_fen_a", (3, 1, 1))  # encadrement de grès
    fenetre(f, 0, 0.9, 0.95, 1.3, 2, 3, BLANC, z=0.02, appui=None)
    f.boite((0, 0.8, 0.08), (1.5, 0.2, 0.22), GRES, ch=0.02)
    f.boite((0, 2.32, 0.07), (1.5, 0.24, 0.18), f.ton(GRES), ch=0.02)
    for s in (-1, 1):
        for j in range(3):
            f.boite((s * (0.6 + 0.04 * (j % 2)), 1.12 + j * 0.44, 0.06), (0.22 + 0.08 * (j % 2), 0.41, 0.16), f.ton(GRES, 0.1))
    f.boite((0, 0.95, 0.1), (1.25, 0.12, 0.16), NEIGE_COL, NEIGE)
    volets(f, 0, 0.9, 1.3, 1.3, 0.5)
    f = forme("mar_fen_b", (3, 1, 1))
    fenetre(f, 0, 1.05, 0.7, 0.75, 2, 2, BLANC, appui=GRES)
    f.boite((0, 1.98, 0.07), (1.15, 0.2, 0.18), GRES, ch=0.02)
    f = forme("mar_fen_c", (3, 1, 1))
    for x in (-0.55, 0.55):
        fenetre(f, x, 0.95, 0.75, 1.2, 2, 2, BOIS, appui=None)
    f.boite((0, 0.86, 0.1), (2.1, 0.16, 0.24), GRES)
    f.boite((0, 2.28, 0.1), (2.1, 0.2, 0.2), BOIS_NOIR)
    f = forme("mar_porte", (3, 1, 1))
    porte(f, 0, 1.1, 2.05, BOIS, True, cadre=GRES)
    auvent(f, 0, 2.5, 1.9, 1.0)
    lanterne(f, 0.85, 1.7)
    f = forme("mar_grange", (3.2, 1, 1))  # porte charretière cintrée
    arc = [(-1.2, 0), (1.2, 0), (1.2, 1.7)] + [(1.2 * math.cos(t), 1.7 + 0.8 * math.sin(t)) for t in (0.5, 1.05, 1.57, 2.09, 2.64)] + [(-1.2, 1.7)]
    f.profil((0, 0, 0), arc, 0.0, 0.06, BOIS, BARDAGE)
    for s, a in ((-1, 0.2), (1, 0.2)):
        f.poutre((s * 1.1, a, 0.09), (s * 0.1, 1.5, 0.09), 0.05, 0.12, BOIS_NOIR)
        for j in range(4):
            f.boite((s * 1.36, 0.25 + j * 0.45, 0.07), (0.3, 0.42, 0.2), f.ton(GRES, 0.1))
    for i in range(7):
        t = 0.22 + i * 0.45
        f.boite((1.36 * math.cos(t), 1.72 + 0.93 * math.sin(t), 0.075), (0.3, 0.46, 0.2), f.ton(GRES, 0.1), r=rot("z", math.degrees(t)))
    f = forme("mar_angle")
    for i in range(6):
        l = 0.62 if i % 2 else 0.38
        f.boite((0.06 - l / 2, 0.24 + i * 0.48, 0.01), (l, 0.45, 0.13), f.ton(GRES, 0.1))
        f.boite((0.01, 0.24 + i * 0.48, 0.06 - (1.0 - l) / 2), (0.13, 0.43, 1.0 - l), f.ton(GRES, 0.1))
    balcon("mar_balcon", 1.1, "debout", BOIS)
    joue("mar_joue", 1.1, BOIS)


def cintre(l, h, n=7):
    """Contour d'une baie en plein cintre, pied à y = 0."""
    return [(-l / 2, 0), (l / 2, 0)] + [(l / 2 * math.cos(math.pi * i / n), h - l / 2 + l / 2 * math.sin(math.pi * i / n)) for i in range(n + 1)]


def eglise() -> None:
    for nom, y0, l, h in (("egl_fen_a", 1.3, 1.0, 3.2), ("egl_fen_b", 0.95, 0.75, 1.5)):
        f = forme(nom, (3, 1, 1))
        f.profil((0, y0 - 0.14, 0), cintre(l + 0.32, h + 0.3), 0.0, 0.07, PIERRE)
        f.face([(0, 0, 0, x, y + y0, 0.08) for x, y in cintre(l, h)], VERRE, VITRE)
        if not SUFFIXE:
            f.boite((0, y0 + h / 2, 0.09), (0.05, h, 0.05), ACIER_NOIR)
            for j in range(1, 4):
                f.boite((0, y0 + h * j / 4.4, 0.09), (l, 0.04, 0.05), ACIER_NOIR)
        f.boite((0, y0 - 0.12, 0.12), (l + 0.5, 0.14, 0.26), PIERRE, ch=0.02)
    f = forme("egl_porte", (3, 1, 1))
    f.profil((0, 0, 0), cintre(2.1, 3.0), 0.0, 0.12, PIERRE)
    f.profil((0, -0.02, 0), cintre(1.5, 2.67), 0.05, 0.17, BOIS, BARDAGE)
    if not SUFFIXE:
        f.boite((0, 1.3, 0.18), (0.05, 2.5, 0.04), BOIS_NOIR)
        for s in (-1, 1):
            f.boite((s * 0.12, 1.15, 0.2), (0.05, 0.22, 0.05), ACIER_NOIR)
            for y in (0.5, 1.7):
                f.boite((s * 0.42, y, 0.18), (0.6, 0.06, 0.03), ACIER_NOIR)
    f = forme("porte_simple", (3, 1, 1))
    porte(f, 0, 0.95, 1.95, BOIS, cadre=BOIS_NOIR)


def cheminee_simple(nom, l, h, z, col, mat, tete) -> None:
    f = forme(nom)
    f.boite((0, h / 2 - 1.1, 0), (l, h, z), col, mat)
    f.boite((0, h - 1.05, 0), (l * 1.2, 0.14, z * 1.2), tete)
    f.boite((0, h - 0.86, 0), (l * 1.1, 0.26, z * 1.1), NEIGE_COL, NEIGE, haut=0.7)


def communs() -> None:
    cheminee_simple("chem_pierre_m", 0.95, 2.95, 0.78, PIERRE, FIXE, PIERRE)
    cheminee_simple("chem_enduit_m", 0.75, 2.5, 0.62, BLANC, TEINTE_A, BETON)
    cheminee_simple("chem_tole_m", 0.6, 2.7, 0.6, ACIER, FIXE, ACIER)
    cheminee_simple("chem_chapeau_m", 1.05, 2.6, 0.8, PIERRE, FIXE, ACIER)
    # --- cheminées, origine sur le toit, prolongées dessous
    f = forme("chem_pierre")
    f.boite((0, 0.15, 0), (0.95, 2.5, 0.75), PIERRE, PIERRE_M, haut=0.88)
    f.boite((0, 1.45, 0), (1.1, 0.14, 0.92), clair(PIERRE, 0.1))
    for s in (-0.38, 0.38):
        f.boite((s, 1.64, 0), (0.14, 0.26, 0.6), PIERRE)
    f.boite((0, 1.81, 0), (1.15, 0.1, 0.95), PIERRE, r=rot("z", 3))
    f.coussin((0, 1.86, 0), 1.1, 0.9, 0.28)
    f = forme("chem_enduit")
    f.boite((0, 0.1, 0), (0.75, 2.4, 0.62), BLANC, TEINTE_A)
    f.boite((0, 1.34, 0), (0.9, 0.12, 0.76), BETON)
    for s in (-0.18, 0.18):
        f.tour((s, 1.38, 0), [(0.12, 0), (0.10, 0.36)], 7, mele(P["VERMILION"], P["WOOD_OLD"], 0.55))
    f.coussin((0, 1.4, 0.26), 0.8, 0.2, 0.12, 2, 1)
    f = forme("chem_tole")
    f.boite((0, 0.05, 0), (0.62, 2.1, 0.62), ACIER, haut=0.95)
    f.tour((0, 1.08, 0), [(0.16, 0), (0.16, 0.8)], 8, mele(ACIER, BLANC, 0.3))
    f.tour((0, 1.86, 0), [(0.30, 0), (0.02, 0.2)], 8, ACIER)
    f = forme("chem_chapeau")  # souche trapue et chapeau de tôle à la vosgienne
    f.boite((0, 0.1, 0), (1.05, 2.0, 0.8), PIERRE, PIERRE_M)
    for a in (-1, 1):
        for b in (-1, 1):
            f.boite((a * 0.42, 1.31, b * 0.3), (0.06, 0.5, 0.06), ACIER_NOIR)
    for s in (-1, 1):
        f.poutre((0, 1.78, 0), (s * 0.68, 1.42, 0), 1.0, 0.04, ACIER)
        f.coussin((s * 0.33, 1.66, 0), 0.7, 0.95, 0.16, 2, 1, r=rot("z", -s * 28))
    # --- lucarnes : face vers +z, comble derrière
    for nom, cadre, vert in (("lucarne_bois", BLANC, False), ("lucarne_tole", NOIR, True)):
        f = forme(nom)
        f.profil((0, 0, 0), [(-0.85, -0.4), (0.85, -0.4), (0.85, 1.35), (0, 2.0), (-0.85, 1.35)], -2.6, 0.0, BOIS if not vert else CEDRE, BARDAGE)
        fenetre(f, 0, 0.15, 1.0, 1.1, 2, 2 if not vert else 1, cadre)
        for s in (-1, 1):
            f.poutre((0, 2.16, -1.15), (s * 1.15, 1.28, -1.15), 3.1, 0.1, BOIS_NOIR if not vert else BLANC, FIXE if not vert else TEINTE_B)
            f.coussin((s * 0.55, 1.79, -1.15), 1.42, 3.1, 0.3, 2, 3, r=rot("z", -s * 37.4))
    f = forme("lucarne_rampante")  # chien-assis à toit fuyant
    f.boite((0, 0.45, -1.2), (2.7, 1.7, 2.4), BOIS, BARDAGE)
    for s in (-1, 1):  # joues montées jusqu'au rampant
        f.face([(s * 1.352, 1.1, 0), (s * 1.352, 1.3, 0), (s * 1.352, 1.7, -2.4), (s * 1.352, 1.1, -2.4)], BOIS, BARDAGE)
    f.face([(-1.35, 1.1, -2.402), (1.35, 1.1, -2.402), (1.35, 1.7, -2.402), (-1.35, 1.7, -2.402)], BOIS, BARDAGE)
    for x in (-0.65, 0.65):
        fenetre(f, x, 0.15, 0.95, 0.9, 2, 1, BLANC)
    f.poutre((0, 1.25, 0.35), (0, 1.75, -2.6), 3.1, 0.12, BOIS_NOIR)
    f.coussin((0, 1.56, -1.12), 3.05, 3.0, 0.34, 3, 3, r=rot("x", 9.6))
    # --- bois empilé : bûches fendues visibles en bout
    for k, larg in enumerate((2.6, 1.5)):
        f = forme(f"bois_{k}")
        n = int(larg / 0.2)
        for j in range(6):
            for i in range(n):
                x = -larg / 2 + (i + 0.5 + 0.5 * (j % 2)) * 0.2
                if x > larg / 2 - 0.05:
                    continue
                ray = 0.10 + f.bruit(0.015)
                c = f.ton(mele(P["WOOD_NEW"], P["YELLOW"], 0.18), 0.16)
                a0 = f.r.random() * 6
                b = [(0, 0, 0, x + ray * math.cos(a0 + 2 * math.pi * m / 5), 0.1 + j * 0.18 + ray * math.sin(a0 + 2 * math.pi * m / 5), 0.62 + f.bruit(0.02)) for m in range(5)]
                f.face(b, c)
        f.boite((0, 0.55, 0.32), (larg, 1.08, 0.52), BOIS_NOIR)
        f.boite((0, 0.02, 0.35), (larg + 0.1, 0.1, 0.6), BOIS_NOIR)
        for s in (-1, 1):
            f.boite((s * (larg / 2 + 0.05), 0.7, 0.35), (0.09, 1.45, 0.09), BOIS)
        f.poutre((0, 1.55, 0.0), (0, 1.32, 0.85), larg + 0.4, 0.06, BOIS_NOIR)
        f.coussin((0, 1.47, 0.42), larg + 0.4, 0.88, 0.28, 4, 1, r=rot("x", 15))
    # --- glaçons d'égout, une travée
    for k in range(2):
        f = forme(f"glacons_{k}", (3, 1, 1))
        for i in range(17):
            x = -0.5 + (i + 0.5 + f.bruit(0.3)) / 17
            l = f.r.uniform(0.08, 0.3) * (2.4 if f.r.random() < 0.2 else 1)
            f.tour((x, 0, 0, 0, 0, 0), [(0.035 + l * 0.04, 0), (0.004, -l)], 4, clair(P["SNOW_HALF"], 0.25), bouts=False)
    # --- enseigne en potence, panneau sans texte (motif)
    f = forme("enseigne")
    f.tube([(0, 0.55, 0), (0, 0.6, 1.0)], 0.03, 5, ACIER_NOIR)
    f.tube([(0, 0.1, 0), (0, 0.35, 0.45), (0, 0.58, 0.8)], 0.02, 5, ACIER_NOIR)
    f.profil((0, 0, 0.62), [(-0.38, -0.35), (0.38, -0.35), (0.38, 0.3), (0, 0.45), (-0.38, 0.3)], -0.03, 0.03, BLANC, TEINTE_B, r=rot("y", 90))
    f.profil((0, 0, 0.62), [(-0.28, -0.22), (0.28, -0.22), (0.05, 0.2), (-0.08, 0.02), (-0.14, 0.1)], -0.045, 0.045, BLANC, r=rot("y", 90))
    f = forme("terrasson", (12, 1, 10))  # acrotère et neige d'un toit plat
    A = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
    for i in range(4):
        a, b = A[i], A[(i + 1) % 4]
        f.poutre((a[0], 0, a[1], 0, 0.2, 0), (b[0], 0, b[1], 0, 0.2, 0), 0.34, 0.7, ACIER, bouts=True)
    f.coussin((0, 0, 0, 0, 0.1, 0), 1, 1, 0.3)
    f.tris = [t for t in f.tris if t[4] != NEIGE]
    g = [[(x, 0, z, 0, 0.42 + f.bruit(0.08) if abs(x) < 0.5 and abs(z) < 0.5 else 0.3, 0) for z in (-0.5, -0.25, 0, 0.25, 0.5)] for x in (-0.5, -0.3, -0.1, 0.1, 0.3, 0.5)]
    for i in range(5):
        for j in range(4):
            f.quad(g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1], NEIGE_COL, NEIGE)
    f = forme("technique")  # édicule de toiture
    f.boite((0, 0.9, 0), (3.2, 2.2, 2.6), BLANC, TEINTE_A)
    f.boite((0, 2.05, 0), (3.5, 0.16, 2.9), ACIER)
    f.coussin((0, 2.12, 0), 3.5, 2.9, 0.34)
    for j in range(4):
        f.boite((0, 0.6 + j * 0.24, 1.33), (1.5, 0.1, 0.08), ACIER_NOIR)
    # --- clocher
    f = forme("clocher")
    f.boite((0, 6, 0), (4.2, 14, 4.2), BLANC, TEINTE_A)
    f.boite((0, 9.6, 0), (4.36, 0.22, 4.36), PIERRE, ch=0.05)
    f.boite((0, 13.1, 0), (4.6, 0.3, 4.6), PIERRE)
    for r in (0, 90, 180, 270):
        q = rot("y", r)
        f.boite(q @ np.array((0, 10.9, 2.12)), (1.3, 2.4, 0.1), BOIS_NOIR, r=q)
        for j in range(6):
            f.boite(q @ np.array((0, 9.95 + j * 0.38, 2.2)), (1.2, 0.08, 0.14), BOIS, r=q)
        f.tour(q @ np.array((0, 8.4, 2.05)), [(0.98, 0), (0.98, 0.14), (0.84, 0.14), (0.84, 0.10)], 24, NOIR, r=q @ rot("x", 90))
        f.tour(q @ np.array((0, 8.4, 2.07)), [(0.85, 0), (0.85, 0.09)], 24, clair(BLANC, 0.2), r=q @ rot("x", 90))
        for h in range(12):  # douze repères, les quarts plus longs
            u = rot("z", 30 * h)
            l = 0.2 if h % 3 == 0 else 0.11
            f.boite(q @ (np.array((0, 8.4, 2.17)) + u @ np.array((0, 0.79 - l / 2, 0))), (0.05, l, 0.02), NOIR, r=q @ u)
        f.boite(q @ np.array((0, 8.68, 2.2)), (0.06, 0.64, 0.03), NOIR, r=q)
        f.boite(q @ np.array((0.19, 8.4, 2.2)), (0.44, 0.08, 0.03), NOIR, r=q)
    f.tour((0, 13.2, 0), [(3.5, 0), (2.6, 1.0), (1.3, 5.0), (0.05, 11.5)], 8, mele(ACIER, P["INK"], 0.35), decale=math.pi / 8)
    f.boite((0, 25.4, 0), (0.09, 1.6, 0.09), P["YELLOW"])
    f.boite((0, 25.6, 0), (0.7, 0.09, 0.09), P["YELLOW"])
    en_ancre(f)
    f = forme("clocheton")  # chapelle : petit campanile de bois à cheval sur le faîte
    f.boite((0, 0.1, 0), (1.25, 1.6, 1.25), BOIS, BARDAGE)
    for a in (-1, 1):
        for b in (-1, 1):
            f.boite((a * 0.5, 1.4, b * 0.5), (0.13, 1.1, 0.13), BOIS_NOIR)
    f.tour((0, 1.12, 0), [(0.3, 0), (0.24, 0.12), (0.16, 0.42), (0.05, 0.5)], 10, mele(P["YELLOW"], P["WOOD_OLD"], 0.5))
    f.boite((0, 1.78, 0), (1.05, 0.12, 0.12), BOIS_NOIR)  # mouton de la cloche, porté par deux traverses
    for a in (-1, 1):
        f.boite((a * 0.5, 1.78, 0), (0.1, 0.1, 1.0), BOIS_NOIR)
    f.boite((0, 1.67, 0), (0.07, 0.16, 0.07), ACIER_NOIR)
    f.tour((0, 1.9, 0), [(1.05, 0), (0.62, 0.5), (0.03, 2.1)], 4, mele(ACIER, P["INK"], 0.35), decale=math.pi / 4)
    f.boite((0, 4.35, 0), (0.05, 0.8, 0.05), ACIER_NOIR)
    f.boite((0, 4.45, 0), (0.36, 0.05, 0.05), ACIER_NOIR)
    # --- petit abri à skis et bac
    f = forme("ratelier")
    for s in (-1, 1):
        f.poutre((s * 1.2, 0, 0.7), (s * 1.2, 1.05, 0.4), 0.09, 0.09, BOIS)
        f.poutre((s * 1.2, 0, 0.15), (s * 1.2, 1.05, 0.4), 0.09, 0.09, BOIS)
    f.poutre((-1.35, 1.0, 0.42), (1.35, 1.0, 0.42), 0.1, 0.1, BOIS)
    f.poutre((-1.35, 0.35, 0.6), (1.35, 0.35, 0.6), 0.08, 0.08, BOIS)
    for i, c in enumerate((P["VERMILION"], P["YELLOW"], P["SPRUCE_LIT"], P["SNOW_SHADE"], P["INK"])):
        x = -0.95 + i * 0.45 + f.bruit(0.08)
        for d in (0, 0.13):
            f.poutre((x + d, 0.0, 0.78), (x + d + f.bruit(0.03), 1.75, 0.36), 0.09, 0.025, f.ton(c), neige=0.2)


def tout() -> None:
    global SUFFIXE
    corps()
    communs()
    for SUFFIXE in ("", "_m"):
        for station in (zermatt, tignes, jackson, poiana, niseko, markstein, eglise):
            station()
    SUFFIXE = ""
    # rien à alléger dans ces pièces : absentes à mi-distance ou déjà légères
    garde = ("angle", "joue", "ferme", "escalier", "echelle")
    formes[:] = [f for f in formes if not (f.nom.endswith("_m") and any(g in f.nom for g in garde))]
    for genre in [*PROFILS, *CROUPES]:
        toit(f"toit_{genre}_lauze", genre, "lauze", 0.42)
        toit(f"toit_{genre}_tole", genre, "tole", 0.36, reste=1.0 if genre == "plat" else 0.74)
        toit(f"toit_{genre}_epais", genre, "tole", 0.62)
        toit(f"toit_{genre}_loin", genre, "lauze", 0.4, fin=False)
        if genre != "plat":
            pignon(f"pointe_{genre}", genre)
    ecrire("bati/modules.glb", formes, lisse=56)


tout()
