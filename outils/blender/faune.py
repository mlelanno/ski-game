"""Animaux : volumes tendus sur une ossature, pattes animées par game/shaders/faune.gdshader.

blender --background --factory-startup --python outils/blender/faune.py

Tailles réelles, en mètres, tête vers -z. Le canal « neige » du sommet sert ici à la marche :
0 = corps, 0,33 et 0,66 = les deux paires de pattes en diagonale, 1 = tête et cou.
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from atelier import *  # noqa: E402,F403
from moulage import Forme, ecrire  # noqa: E402

CORPS, PAIRE_A, PAIRE_B, TETE = 0.0, 0.33, 0.66, 1.0
NOIR = mele(P["INK"], (0, 0, 0), 0.4)
CREME = mele(P["PAPER"], P["WOOD_NEW"], 0.14)
CORNE = mele(P["WOOD_OLD"], P["STONE"], 0.5)
BRUN = mele(P["WOOD_OLD"], P["WOOD_NEW"], 0.4)
formes: list[Forme] = []


def forme(nom) -> Forme:
    f = Forme(nom)
    formes.append(f)
    return f


def anneau(c, lx, ly, n=8, incl=0.0, ventre=1.0):
    """Section de corps ; `ventre` élargit le bas."""
    r = []
    for k in range(n):
        a = 2 * math.pi * (k + 0.5) / n
        x, y = math.cos(a), math.sin(a)
        r.append(np.array((c[0] + x * lx * (ventre if y < 0 else 1), c[1] + y * ly * math.cos(incl), c[2] + y * ly * math.sin(incl))))
    return r


def souple(sections, m=3):
    """Sections intermédiaires, pour un corps sans cassure."""
    q = [np.array((*c, lx, ly, i), float) for c, lx, ly, i in sections]
    r = []
    for k in range(len(q) - 1):
        a, b, c, d = q[max(k - 1, 0)], q[k], q[k + 1], q[min(k + 2, len(q) - 1)]
        for t in (i / m for i in range(m)):
            v = b + (c - a) * t / 2 + (2 * a - 5 * b + 4 * c - d) * t * t / 2 + (3 * b - a - 3 * c + d) * t ** 3 / 2
            r.append(v)
    return [(v[:3], max(v[3], 0.002), max(v[4], 0.002), v[5]) for v in [*r, q[-1]]]


def volume(f, sections, dos, ventre=None, marche=CORPS, n=8, fondu=None, m=3) -> None:
    """Peau entre des sections (centre, demi-largeur, demi-hauteur, inclinaison), dos et ventre de tons différents.
    `fondu` : teinte du départ, qui passe peu à peu à celle du volume."""
    n = 24
    A = [anneau(c, lx, ly, n, i) for c, lx, ly, i in souple(sections, m)]
    teintes = dos, ventre
    for rang, (a, b) in enumerate(zip(A, A[1:])):
        if fondu is not None:
            part = min(rang / (0.6 * (len(A) - 1)), 1.0)
            dos, ventre = (mele(fondu, c, part) for c in teintes)
        for k in range(n):
            j = (k + 1) % n
            y = math.sin(2 * math.pi * (k + 1) / n)
            bas = min(max((0.25 - y) / 1.0, 0), 1) if ventre is not None else 0  # le ventre se fond dans le flanc
            col = mele(dos, ventre, bas) if bas else fonce(dos, 0.10 * max(y - 0.5, 0) * 2)
            f.quad(f.base(a[k]), f.base(a[j]), f.base(b[j]), f.base(b[k]), col, neige=marche)
    for a in (A[0], A[-1]):
        m = f.base(sum(a) / n)
        for k in range(n):
            f.tri(m, f.base(a[k]), f.base(a[(k + 1) % n]), dos, neige=marche)


def membre(f, sections, haut, bas, seuil, paire, sabot=NOIR) -> None:
    """Membre d'un seul tenant, de la hanche au sabot : sections horizontales (centre, demi-largeur, demi-profondeur)."""
    n = 12
    q = [(c, lx, lz) for c, lx, lz, _ in souple([(*s, 0) for s in sections])]
    A = [[np.array((c[0] + math.cos(2 * math.pi * k / n) * lx, c[1], c[2] + math.sin(2 * math.pi * k / n) * lz)) for k in range(n)] for c, lx, lz in q]
    for a, b in zip(A, A[1:]):
        col = mele(haut, bas, min(max((seuil - a[0][1]) / (seuil * 0.28) + 0.5, 0), 1))
        for k in range(n):
            m = (k + 1) % n
            f.quad(f.base(a[k]), f.base(a[m]), f.base(b[m]), f.base(b[k]), col, neige=paire)
    c, lx, lz = q[-1]
    f.tour((c[0], -0.02, c[2] - lz * 0.25), [(lx * 1.45, 0), (lx * 1.35, 0.02), (lx * 1.0, c[1] + 0.03)], 10, sabot, neige=paire)


def oeil(f, x, y, z, t=0.016) -> None:
    for s in (-1, 1):
        f.boite((s * x, y, z), (t * 0.8, t, t * 1.3), NOIR, neige=TETE, ch=t * 0.2)


def oreille(f, base, bout, l, dehors, dedans) -> None:
    for s in (-1, 1):
        a = np.array((base[0] * s, base[1], base[2]))
        b = np.array((bout[0] * s, bout[1], bout[2]))
        m = a + (b - a) * 0.45
        d = np.array((l * s * 0.5, 0, 0.0))
        e = np.array((0, 0, l * 0.35))
        for p, q in ((m - d, a), (a, m + d)):
            f.tri(p, q, b, dedans, neige=TETE)
            f.tri(p + e, q + e, b, dehors, neige=TETE)


def quadrupede(nom, h, long, robe, ventre, bas, epais=1.0, cou=(0.30, 0.34), tete=0.27, queue=None, laine=0.0, crin=None, museau=1.0, pattes=1.0):
    """`h` : hauteur au garrot, `long` : longueur du tronc. Renvoie la forme et le haut du crâne."""
    f = forme(nom)
    r = h * 0.21 * epais
    L = long / 2
    y = h - r
    volume(f, [((0, y + r * 0.12, L), r * 0.30, r * 0.38, 0.2), ((0, y + r * 0.10, L * 0.90), r * 0.68, r * 0.82, 0.1), ((0, y + r * 0.08, L * 0.58), r * 0.86, r * 0.96, 0),
               ((0, y + r * 0.05, L * 0.15), r * 0.84, r * 0.91, 0), ((0, y - r * 0.07, -L * 0.30), r * 0.93, r * 1.08, 0), ((0, y - r * 0.02, -L * 0.70), r * 0.84, r * 1.15, 0),
               ((0, y + r * 0.05, -L * 0.96), r * 0.52, r * 0.78, 0), ((0, y + r * 0.08, -L * 1.06), r * 0.2, r * 0.34, 0)], robe, ventre)
    ep = h * 0.036 * (0.85 + 0.15 * epais) * pattes
    for s, (av, ar) in ((-1, (PAIRE_A, PAIRE_B)), (1, (PAIRE_B, PAIRE_A))):
        p = lambda x, yy, z: (s * r * x, yy, L * z)
        membre(f, [(p(0.45, y + r * 0.35, -0.66), r * 0.34, r * 0.50), (p(0.58, y - r * 0.25, -0.74), r * 0.36, r * 0.56), (p(0.57, y - r * 0.95, -0.72), ep * 1.6, ep * 2.4),
                   (p(0.55, h * 0.37, -0.75), ep * 1.05, ep * 1.25), (p(0.55, h * 0.31, -0.74), ep * 0.85, ep * 1.0), (p(0.55, h * 0.16, -0.74), ep * 0.68, ep * 0.8),
                   (p(0.55, h * 0.075, -0.75), ep * 0.86, ep * 1.0), (p(0.55, h * 0.035, -0.78), ep * 0.72, ep * 0.85)], robe, bas, h * 0.46, av)
        membre(f, [(p(0.42, y + r * 0.45, 0.64), r * 0.36, r * 0.62), (p(0.54, y - r * 0.15, 0.70), r * 0.40, r * 0.80), (p(0.58, y - r * 0.90, 0.68), r * 0.29, r * 0.52),
                   (p(0.57, h * 0.47, 0.82), ep * 1.15, ep * 1.7), (p(0.55, h * 0.36, 0.95), ep * 0.9, ep * 1.4), (p(0.55, h * 0.29, 0.94), ep * 0.8, ep * 1.05),
                   (p(0.55, h * 0.16, 0.89), ep * 0.70, ep * 0.82), (p(0.55, h * 0.075, 0.86), ep * 0.86, ep * 1.0), (p(0.55, h * 0.035, 0.83), ep * 0.72, ep * 0.85)], robe, bas, h * 0.46, ar)
    dy, dz = cou[0] * h, cou[1] * h
    nuque = np.array((0, y + r * 0.35 + dy, -L * 0.9 - dz))
    volume(f, [((0, y + r * 0.1, -L * 0.76), r * 0.74, r * 1.04, 0.5), ((0, y + r * 0.3 + dy * 0.5, -L * 0.88 - dz * 0.55), r * (0.46 + laine), r * (0.66 + laine), 0.8), (tuple(nuque), r * (0.40 + laine * 0.6), r * 0.5, 1.0)], crin or robe, fonce(crin, 0.1) if crin else mele(robe, ventre or robe, 0.5), TETE, 7, robe, 6)
    t = tete * h
    front = nuque + (0, t * 0.10, -t * 0.12)
    print("cou %-14s %.2f" % (nom, math.hypot(nuque[1] - 0.86 * h, nuque[2] + 0.42 * h) / h))
    gros = 1 + (1 - museau) * 1.1
    volume(f, [(tuple(front + (0, 0, t * 0.22)), t * 0.18, t * 0.22, 0.2), (tuple(front), t * 0.27, t * 0.31, 0.15), (tuple(front + (0, -t * 0.10, -t * 0.36)), t * 0.22, t * 0.25, 0.1),
               (tuple(front + (0, -t * 0.22, -t * 0.72 * museau)), t * 0.135 * gros, t * 0.16 * gros, 0), (tuple(front + (0, -t * 0.25, -t * 0.88 * museau)), t * 0.10 * gros, t * 0.115 * gros, 0)], robe, ventre or robe, TETE, 7)
    m = front + (0, -t * 0.20, -t * 0.90 * museau)
    f.boite(tuple(m), (t * 0.13, t * 0.10, t * 0.05), NOIR, neige=TETE, ch=t * 0.02)
    oeil(f, t * 0.235, front[1] + t * 0.05, front[2] - t * 0.17, t * 0.075)
    if queue:
        l, ep_q, col = queue
        f.tube([(0, y + r * 0.6, L * 0.96), (0, y + r * 0.35, L + l * 0.6), (0, y - r * 0.2, L + l)], [ep_q, ep_q * 1.1, ep_q * 0.3], 6, col, neige=CORPS)
    return f, front, t


def bois(f, front, t, h, n) -> None:
    """Ramure : merrain arqué et andouillers."""
    for s in (-1, 1):
        axe = [np.array((s * t * 0.13, front[1] + t * 0.24, front[2] + t * 0.06)),
               np.array((s * h * 0.17, front[1] + h * 0.17, front[2] + h * 0.14)),
               np.array((s * h * 0.29, front[1] + h * 0.36, front[2] + h * 0.17)),
               np.array((s * h * 0.25, front[1] + h * 0.55, front[2] + h * 0.05))]
        f.tube(axe, [h * 0.021, h * 0.018, h * 0.014, h * 0.004], 6, CORNE, neige=TETE)
        for i in range(n):
            u = (i + 0.35) / n * 2.9
            k = min(int(u), 2)
            p = axe[k] + (axe[k + 1] - axe[k]) * (u - k)
            l = h * (0.17 - 0.015 * i)
            b = p + np.array((s * l * 0.25, l * 0.55, -l * 0.9 + i * l * 0.12))
            f.tube([p, (p + b) / 2 + (0, -l * 0.12, 0), b], [h * 0.013, h * 0.010, h * 0.003], 5, clair(CORNE, 0.1 + 0.05 * i), neige=TETE)


def bouquetin() -> None:
    robe = mele(BRUN, P["STONE"], 0.45)
    f, front, t = quadrupede("ani_bouquetin", 0.88, 1.05, robe, CREME, fonce(robe, 0.45), 1.18, (0.20, 0.26), 0.26, (0.12, 0.03, fonce(robe, 0.5)), 0.12)
    for s in (-1, 1):  # grandes cornes annelées en arc
        q = []
        for i in range(9):
            a = i / 8
            q.append((s * (0.045 + 0.10 * a), front[1] + t * 0.2 + 0.56 * math.sin(a * 2.0), front[2] + 0.02 + 0.52 * (1 - math.cos(a * 1.9)) * 0.75))
        f.tube(q, [0.040 - 0.0042 * i for i in range(9)], 6, CORNE, neige=TETE)
        for i in range(1, 8):
            d = np.array(q[i])
            f.boite(tuple(d + (0, 0.008, -0.012)), (0.075 - i * 0.006, 0.022, 0.05 - i * 0.003), clair(CORNE, 0.15), neige=TETE, ch=0.006, r=rot("x", 25 * i / 2))
    oreille(f, (t * 0.24, front[1] + t * 0.12, front[2] + 0.03), (t * 0.58, front[1] + t * 0.16, front[2] + 0.06), 0.05, robe, CREME)
    f.tube([(0, front[1] - t * 0.42, front[2] - t * 0.6), (0, front[1] - t * 0.85, front[2] - t * 0.52)], [t * 0.09, 0.004], 5, fonce(robe, 0.3), neige=TETE)


def chamois() -> None:
    robe = fonce(mele(BRUN, NOIR, 0.35), 0.05)  # pelage d'hiver presque noir
    f, front, t = quadrupede("ani_chamois", 0.78, 0.92, robe, mele(robe, CREME, 0.3), fonce(robe, 0.4), 1.0, (0.28, 0.24), 0.27, (0.08, 0.025, NOIR), 0.05)
    volume(f, [(tuple(front + (0, -t * 0.05, -t * 0.25)), t * 0.24, t * 0.2, 0), (tuple(front + (0, -t * 0.2, -t * 0.73)), t * 0.145, t * 0.15, 0)], CREME, CREME, TETE, 7)
    for s in (-1, 1):
        f.boite((s * t * 0.215, front[1] - t * 0.02, front[2] - t * 0.28), (t * 0.08, t * 0.12, t * 0.55), NOIR, neige=TETE, ch=0.004, r=rot("x", -14))
        f.tube([(s * 0.03, front[1] + t * 0.24, front[2]), (s * 0.04, front[1] + t * 0.62, front[2] - 0.02), (s * 0.05, front[1] + t * 0.86, front[2] + 0.02), (s * 0.055, front[1] + t * 0.72, front[2] + 0.07)], [0.014, 0.012, 0.009, 0.003], 5, NOIR, neige=TETE)
    oreille(f, (t * 0.2, front[1] + t * 0.18, front[2] + 0.04), (t * 0.46, front[1] + t * 0.55, front[2] + 0.07), 0.05, robe, CREME)


def cervides() -> None:
    robe = mele(BRUN, P["WOOD_NEW"], 0.35)
    f, front, t = quadrupede("ani_wapiti", 1.45, 1.75, mele(robe, CREME, 0.22), robe, fonce(robe, 0.4), 1.05, (0.26, 0.24), 0.26, (0.1, 0.05, CREME), 0.10, fonce(robe, 0.45))
    bois(f, front, t, 1.45, 6)
    oreille(f, (t * 0.24, front[1] + t * 0.12, front[2] + 0.05), (t * 0.66, front[1] + t * 0.34, front[2] + 0.1), 0.09, robe, CREME)
    robe = mele(P["WOOD_OLD"], P["STONE"], 0.22)
    f, front, t = quadrupede("ani_cerf", 1.0, 1.15, robe, mele(robe, CREME, 0.3), fonce(robe, 0.3), 1.05, (0.26, 0.22), 0.27, (0.12, 0.05, CREME), 0.08)
    volume(f, [((0, 0.80, 0.52), 0.162, 0.192, 0.1), ((0, 0.80, 0.56), 0.135, 0.165, 0.2), ((0, 0.80, 0.592), 0.08, 0.11, 0.2)], P["PAPER"])  # croupe blanche du cerf sika
    bois(f, front, t, 0.95, 4)
    oreille(f, (t * 0.24, front[1] + t * 0.12, front[2] + 0.04), (t * 0.62, front[1] + t * 0.36, front[2] + 0.08), 0.075, robe, CREME)
    robe = mele(BRUN, P["STONE"], 0.35)
    f, front, t = quadrupede("ani_chevreuil", 0.70, 0.86, robe, mele(robe, CREME, 0.35), fonce(robe, 0.15), 0.95, (0.34, 0.20), 0.29)
    volume(f, [((0, 0.574, 0.385), 0.100, 0.120, 0.1), ((0, 0.574, 0.42), 0.080, 0.098, 0.2), ((0, 0.574, 0.446), 0.045, 0.06, 0.2)], P["PAPER"])
    for s in (-1, 1):
        f.tube([(s * 0.025, front[1] + t * 0.24, front[2] + 0.01), (s * 0.05, front[1] + 0.19, front[2] + 0.03)], [0.011, 0.004], 5, CORNE, neige=TETE)
        f.tube([(s * 0.038, front[1] + 0.13, front[2] + 0.02), (s * 0.045, front[1] + 0.17, front[2] - 0.04)], [0.007, 0.002], 4, CORNE, neige=TETE)
    oreille(f, (t * 0.2, front[1] + t * 0.16, front[2] + 0.03), (t * 0.55, front[1] + t * 0.62, front[2] + 0.06), 0.065, robe, CREME)


def renard(nom="ani_renard", robe=None) -> None:
    robe = robe or mele(P["ITINERAIRE"], P["VERMILION"], 0.35)
    f, front, t = quadrupede(nom, 0.38, 0.49, robe, P["PAPER"], mele(NOIR, BRUN, 0.3), 1.08, (0.07, 0.13), 0.48, None, 0.18, museau=0.80, pattes=1.35)
    volume(f, [((0, 0.305, 0.155), 0.050, 0.055, 0), ((0, 0.310, 0.245), 0.046, 0.050, 0), ((0, 0.275, 0.345), 0.062, 0.064, 0), ((0, 0.22, 0.485), 0.076, 0.072, 0), ((0, 0.20, 0.575), 0.047, 0.047, 0)], robe, robe, CORPS)
    volume(f, [((0, 0.202, 0.557), 0.053, 0.053, 0), ((0, 0.19, 0.65), 0.012, 0.012, 0)], P["PAPER"], None, CORPS)
    oreille(f, (t * 0.18, front[1] + t * 0.2, front[2] + 0.01), (t * 0.27, front[1] + t * 0.56, front[2] + 0.015), 0.052, NOIR, mele(robe, CREME, 0.45))
    for s in (-1, 1):  # joues blanches
        f.boite((s * t * 0.19, front[1] - t * 0.17, front[2] - t * 0.22), (t * 0.12, t * 0.13, t * 0.4), P["PAPER"], neige=TETE, ch=0.008, r=rot("y", s * 12))


def lievre(nom="ani_lievre", robe=None, ventre=None) -> None:
    robe = robe or P["PAPER"]
    f = forme(nom)
    volume(f, [((0, 0.17, 0.22), 0.05, 0.06, 0), ((0, 0.19, 0.13), 0.105, 0.13, 0), ((0, 0.19, -0.02), 0.09, 0.11, 0), ((0, 0.20, -0.15), 0.065, 0.085, 0), ((0, 0.23, -0.20), 0.045, 0.06, 0)], robe, ventre or robe)
    volume(f, [((0, 0.225, -0.12), 0.050, 0.055, 0), ((0, 0.27, -0.17), 0.047, 0.052, 0), ((0, 0.31, -0.23), 0.052, 0.056, 0), ((0, 0.29, -0.31), 0.036, 0.040, 0), ((0, 0.28, -0.345), 0.018, 0.02, 0)], robe, robe, TETE)
    f.boite((0, 0.288, -0.352), (0.016, 0.012, 0.01), mele(P["VERMILION"], P["PAPER"], 0.6), neige=TETE)
    oeil(f, 0.049, 0.32, -0.255, 0.016)
    for s in (-1, 1):
        o = [np.array((s * 0.018, 0.35, -0.21)), np.array((s * 0.035, 0.44, -0.19)), np.array((s * 0.042, 0.52, -0.16))]
        f.tube(o[:2], [0.012, 0.020], 5, robe, neige=TETE)
        f.tube(o[1:], [0.020, 0.013], 5, robe, neige=TETE)
        f.tube([o[2] - (0, 0.012, 0.003), o[2] + (s * 0.002, 0.018, 0.006)], [0.0145, 0.003], 5, NOIR, neige=TETE)
        paire = PAIRE_A if s > 0 else PAIRE_B
        membre(f, [((s * 0.046, 0.19, -0.12), 0.030, 0.048), ((s * 0.047, 0.12, -0.145), 0.024, 0.032), ((s * 0.046, 0.06, -0.165), 0.015, 0.018), ((s * 0.045, 0.018, -0.175), 0.014, 0.018)], robe, robe, 0.1, paire, robe)
        volume(f, [((s * 0.066, 0.13, 0.205), 0.02, 0.03, 0), ((s * 0.074, 0.128, 0.15), 0.055, 0.095, 0), ((s * 0.080, 0.115, 0.07), 0.05, 0.085, 0), ((s * 0.084, 0.085, 0.0), 0.022, 0.035, 0)], robe, robe)
        volume(f, [((s * 0.080, 0.062, 0.185), 0.014, 0.022, 0), ((s * 0.084, 0.040, 0.15), 0.020, 0.030, 0), ((s * 0.088, 0.022, 0.07), 0.021, 0.022, 0), ((s * 0.090, 0.018, -0.02), 0.024, 0.018, 0), ((s * 0.090, 0.015, -0.055), 0.012, 0.011, 0)], robe, robe, PAIRE_A)
    f.tour((0, 0.18, 0.24), [(0.02, -0.03), (0.036, 0.0), (0.02, 0.035)], 7, robe, neige=CORPS)


def lagopede() -> None:
    robe = P["PAPER"]
    f = forme("ani_lagopede")
    volume(f, [((0, 0.16, 0.13), 0.035, 0.03, 0.3), ((0, 0.145, 0.07), 0.075, 0.065, 0.2), ((0, 0.14, -0.02), 0.088, 0.085, 0), ((0, 0.146, -0.085), 0.066, 0.068, 0), ((0, 0.146, -0.120), 0.036, 0.040, 0)], robe, robe)
    volume(f, [((0, 0.160, -0.065), 0.056, 0.060, 0.3), ((0, 0.19, -0.10), 0.043, 0.048, 0.4), ((0, 0.235, -0.12), 0.037, 0.038, 0), ((0, 0.235, -0.155), 0.022, 0.022, 0)], robe, robe, TETE)
    f.tube([(0, 0.232, -0.155), (0, 0.222, -0.185)], [0.011, 0.002], 5, NOIR, neige=TETE)
    oeil(f, 0.034, 0.242, -0.135, 0.012)
    for s in (-1, 1):
        f.boite((s * 0.0325, 0.2525, -0.134), (0.005, 0.004, 0.014), P["VERMILION"], neige=TETE)
        a, b, c = (s * 0.075, 0.175, -0.05), (s * 0.092, 0.125, 0.0), (s * 0.055, 0.16, 0.13)
        f.tri(a, b, c, f.ton(robe, 0.08), neige=CORPS)
        f.tube([(s * 0.035, 0.08, -0.01), (s * 0.035, 0.0, -0.02)], [0.024, 0.014], 5, robe, neige=PAIRE_A if s > 0 else PAIRE_B)
        for d in (-0.012, 0.012):
            f.poutre((s * 0.035 + d, 0.006, -0.0), (s * 0.035 + d * 1.6, 0.004, -0.05), 0.012, 0.01, robe, neige=PAIRE_A if s > 0 else PAIRE_B)
    for d in (-0.4, -0.13, 0.13, 0.4):  # rectrices noires
        f.quad((d * 0.06, 0.165, 0.11), (d * 0.06 + 0.012, 0.165, 0.11), (d * 0.16 + 0.018, 0.15, 0.205), (d * 0.16 - 0.006, 0.15, 0.205), NOIR if abs(d) > 0.2 else robe, neige=CORPS)


def cornes(f, front, t, pts, ep, col=CORNE) -> None:
    """Paire de cornes ; `pts` en parts de tête (écart, hauteur, recul) depuis le front."""
    for s in (-1, 1):
        q = [(s * a * t, front[1] + b * t, front[2] + c * t) for a, b, c in pts]
        f.tube(q, [ep * (1 - 0.88 * i / (len(q) - 1)) for i in range(len(q))], 7, col, neige=TETE)


def oreilles(f, front, t, haut, l, robe, dedans=CREME) -> None:
    oreille(f, (t * 0.22, front[1] + t * 0.14, front[2] + 0.04), (t * (0.75 - haut * 0.5), front[1] + t * haut, front[2] + 0.07), l, robe, dedans)


def orignal() -> None:
    """Orignal d'hiver : les mâles ont perdu leurs bois."""
    robe = fonce(mele(BRUN, NOIR, 0.45), 0.05)
    f, front, t = quadrupede("ani_orignal", 1.85, 1.75, robe, fonce(robe, 0.15), mele(P["STONE"], CREME, 0.3), 0.92, (0.05, 0.20), 0.33, (0.06, 0.05, robe), 0.05)
    volume(f, [((0, 1.62, 0.15), 0.12, 0.16, 0), ((0, 1.74, -0.35), 0.17, 0.22, 0), ((0, 1.70, -0.75), 0.13, 0.17, 0), ((0, 1.60, -0.98), 0.05, 0.08, 0)], robe, robe)  # bosse du garrot
    m = front + (0, -t * 0.24, -t * 0.78)
    volume(f, [(tuple(m + (0, t * 0.07, t * 0.40)), t * 0.16, t * 0.17, 0), (tuple(m), t * 0.17, t * 0.19, 0), (tuple(m + (0, -t * 0.06, -t * 0.17)), t * 0.14, t * 0.16, 0), (tuple(m + (0, -t * 0.08, -t * 0.25)), t * 0.06, t * 0.08, 0)], fonce(robe, 0.1), mele(robe, P["STONE"], 0.35), TETE)  # mufle
    f.tube([(0, front[1] - t * 0.34, front[2] - t * 0.12), (0, front[1] - t * 0.62, front[2] - t * 0.10), (0, front[1] - t * 0.86, front[2] - t * 0.06)], [t * 0.07, t * 0.055, 0.01], 6, robe, neige=TETE)
    oreilles(f, front, t, 0.55, 0.15, robe)


def renne() -> None:
    robe = mele(P["STONE"], BRUN, 0.42)
    f, front, t = quadrupede("ani_renne", 1.08, 1.30, robe, mele(robe, CREME, 0.45), fonce(robe, 0.35), 1.12, (0.08, 0.26), 0.30, (0.08, 0.05, CREME), 0.16, mele(robe, CREME, 0.62))
    for s in (-1, 1):  # bois en arc, palette au-dessus du front ; les femelles les gardent l'hiver
        a = [np.array((s * x * 1.08, front[1] + y * 1.08, front[2] + z * 1.08)) for x, y, z in ((0.03, 0.07, 0.03), (0.13, 0.16, 0.17), (0.24, 0.36, 0.22), (0.25, 0.56, 0.08))]
        f.tube(a, [0.019, 0.016, 0.013, 0.004], 6, CORNE, neige=TETE)
        for p, b in ((a[0], (s * 0.03, 0.10, -0.20)), (a[1], (s * 0.05, 0.13, -0.16)), (a[2], (s * 0.02, 0.15, 0.10)), (a[2], (s * 0.03, 0.14, -0.07))):
            f.tube([p, p + np.array(b) * 0.55 + (0, -0.02, 0), p + np.array(b)], [0.012, 0.010, 0.003], 5, clair(CORNE, 0.1), neige=TETE)
    oreilles(f, front, t, 0.24, 0.07, robe)


def chevres() -> None:
    robe = mele(BRUN, P["STONE"], 0.25)
    f, front, t = quadrupede("ani_mouflon", 0.95, 1.12, robe, mele(robe, CREME, 0.35), fonce(robe, 0.3), 1.12, (0.24, 0.22), 0.28, (0.07, 0.03, NOIR), 0.08)
    volume(f, [((0, 0.76, 0.50), 0.150, 0.180, 0.1), ((0, 0.76, 0.555), 0.120, 0.150, 0.2), ((0, 0.76, 0.585), 0.07, 0.09, 0.2)], P["PAPER"], P["PAPER"])
    cornes(f, front, t, [(0.13 + 0.26 * i / 10 + 0.10 * math.sin(i * 0.55), 0.02 + 0.46 * math.sin(0.65 + i * 0.52), 0.42 - 0.50 * math.cos(0.65 + i * 0.52)) for i in range(11)], t * 0.155, clair(CORNE, 0.12))
    oreilles(f, front, t, 0.02, 0.05, robe)
    robe = mele(P["PAPER"], CREME, 0.45)  # chèvre des Rocheuses
    f, front, t = quadrupede("ani_chevre", 0.95, 1.10, robe, CREME, mele(CREME, P["STONE"], 0.15), 1.25, (0.10, 0.24), 0.28, (0.08, 0.035, robe), 0.24)
    cornes(f, front, t, [(0.12, 0.22, 0.02), (0.15, 0.55, 0.08), (0.17, 0.85, 0.22), (0.18, 1.02, 0.36)], t * 0.075, NOIR)
    f.tube([(0, front[1] - t * 0.36, front[2] - t * 0.5), (0, front[1] - t * 0.85, front[2] - t * 0.42)], [t * 0.14, 0.006], 6, robe, neige=TETE)
    oreilles(f, front, t, 0.25, 0.055, robe)
    robe = mele(P["STONE"], NOIR, 0.35)  # serow du Japon
    f, front, t = quadrupede("ani_serow", 0.72, 0.92, robe, mele(robe, CREME, 0.25), fonce(robe, 0.45), 1.22, (0.14, 0.22), 0.31, (0.08, 0.03, robe), 0.24, mele(robe, CREME, 0.45))
    cornes(f, front, t, [(0.10, 0.22, 0.05), (0.12, 0.44, 0.13), (0.13, 0.60, 0.26)], t * 0.07, NOIR)
    oreilles(f, front, t, 0.36, 0.065, robe)
    robe = mele(P["STONE"], BRUN, 0.35)  # rhebok gris : cornes droites, longues oreilles
    f, front, t = quadrupede("ani_rhebok", 0.75, 0.88, robe, P["PAPER"], fonce(robe, 0.15), 0.98, (0.32, 0.20), 0.26, (0.10, 0.03, P["PAPER"]), 0.05)
    cornes(f, front, t, [(0.13, 0.22, 0.02), (0.14, 0.60, 0.04), (0.15, 1.02, 0.02)], t * 0.06, NOIR)
    oreilles(f, front, t, 0.66, 0.055, robe)


def guanaco() -> None:
    robe = mele(P["WOOD_NEW"], BRUN, 0.45)
    f, front, t = quadrupede("ani_guanaco", 1.10, 1.12, robe, P["PAPER"], mele(robe, CREME, 0.4), 1.05, (0.50, 0.14), 0.25, (0.16, 0.06, robe), 0.06)
    gris = mele(P["STONE"], NOIR, 0.35)
    volume(f, [(tuple(front + (0, 0, t * 0.05)), t * 0.275, t * 0.32, 0), (tuple(front + (0, -t * 0.11, -t * 0.36)), t * 0.23, t * 0.26, 0), (tuple(front + (0, -t * 0.22, -t * 0.72)), t * 0.145, t * 0.17, 0)], gris, mele(P["STONE"], CREME, 0.4), TETE)
    oreille(f, (t * 0.14, front[1] + t * 0.24, front[2] + 0.03), (t * 0.22, front[1] + t * 0.78, front[2] + 0.05), 0.055, gris, CREME)


def rapace(nom, envergure, corde, corps, dessus, dessous, tete, queue, doigts, bec=NOIR, coin=False, collier=None, bande=None) -> None:
    """Oiseau en vol plané, ailes étendues, tête vers -z ; faune.gdshader bat les ailes selon l'écart au corps."""
    f = forme(nom)
    r, L = corps * 0.13, corps * 0.5
    volume(f, [((0, 0, L * 0.72), r * 0.35, r * 0.3, 0), ((0, 0, L * 0.35), r * 0.75, r * 0.65, 0), ((0, 0, -L * 0.15), r, r * 0.95, 0), ((0, 0.01, -L * 0.52), r * 0.72, r * 0.72, 0), ((0, 0.02, -L * 0.68), r * 0.5, r * 0.5, 0)], dessus, dessous)
    volume(f, [((0, 0.02, -L * 0.62), r * 0.52, r * 0.52, 0), ((0, 0.03, -L * 0.82), r * 0.46, r * 0.46, 0), ((0, 0.025, -L * 0.94), r * 0.26, r * 0.28, 0)], tete, tete)
    if collier:
        volume(f, [((0, 0.02, -L * 0.56), r * 0.6, r * 0.6, 0), ((0, 0.02, -L * 0.63), r * 0.66, r * 0.66, 0), ((0, 0.02, -L * 0.69), r * 0.5, r * 0.5, 0)], collier, collier)
    f.tube([(0, 0.025, -L * 0.92), (0, 0.018, -L * 1.03), (0, -r * 0.25, -L * 1.07)], [r * 0.2, r * 0.13, 0.002], 6, bec)
    half, n = envergure / 2, 9
    for s in (-1, 1):
        A = []
        for i in range(n + 1):
            u = i / n
            av = -corde * (0.50 + 0.16 * math.sin(min(u * 1.6, 1) * math.pi) - 0.10 * u) + (0 if doigts else corde * 0.75 * u ** 2.2)
            c = corde * ((1.0 + 0.10 * math.sin(u * math.pi) - 0.22 * u) if doigts else (1.0 - 0.86 * u ** 1.7))
            A.append((s * u * half * (0.80 if doigts else 1.0), 0.035 * corps * (1 - u), av, av + c, max(0.022 * corps * (1 - u), 0.004)))
        for (x0, y0, a0, b0, e0), (x1, y1, a1, b1, e1) in zip(A, A[1:]):
            for c0, c1, plume in ((0.0, 0.42, False), (0.42, 1.0, True)):
                for sens in (1, -1):
                    h = lambda e, c: sens * e * (1 - abs(c - 0.25) * 1.3)
                    if sens > 0:
                        col = (bande if bande and abs(x0) > half * 0.12 else fonce(dessus, 0.35)) if plume else dessus
                    else:
                        col = mele(fonce(dessous, 0.35), P["STONE"], 0.25) if plume else dessous
                    f.quad((x0, y0 + h(e0, c0), a0 + (b0 - a0) * c0), (x1, y1 + h(e1, c0), a1 + (b1 - a1) * c0), (x1, y1 + h(e1, c1), a1 + (b1 - a1) * c1), (x0, y0 + h(e0, c1), a0 + (b0 - a0) * c1), col)
        x, y, a, b, _ = A[-1]
        for k in range(doigts):  # rémiges écartées
            g = (k + 0.5) / doigts
            l, w = half * 0.20 * (1.05 - 0.35 * abs(g - 0.35)), (b - a) / doigts * 0.46
            d = np.array((s * math.cos(0.75 * g - 0.12), 0.10, math.sin(0.75 * g - 0.12)))
            o = np.array((x, y, a + (b - a) * g))
            m, e = o + d * l * 0.55, o + d * l
            f.quad(tuple(o + (0, 0, -w * 1.1)), tuple(m + (0, 0, -w)), tuple(m + (0, 0, w)), tuple(o + (0, 0, w * 1.1)), fonce(dessus, 0.5))
            f.tri(tuple(m + (0, 0, -w)), tuple(e), tuple(m + (0, 0, w)), fonce(dessus, 0.5))
    z0, z1, w = L * 0.55, L * 0.55 + corps * queue, corps * queue * (0.42 if coin else 0.62)
    for s in (-1, 1):
        zc = z0 + (z1 - z0) * 0.62 if coin else z1 - corps * 0.03  # losange du gypaète, éventail des autres
        f.quad((0, 0, z0), (s * r * 0.5, 0, z0), (s * w, 0, zc), (0, 0, z1), fonce(dessus, 0.2))


def rapaces() -> None:
    brun = mele(BRUN, NOIR, 0.35)
    rapace("ani_aigle", 2.10, 0.46, 0.85, brun, fonce(brun, 0.1), mele(BRUN, P["WOOD_NEW"], 0.6), 0.36, 6)
    rapace("ani_gypaete", 2.70, 0.48, 1.12, mele(P["STONE"], NOIR, 0.55), mele(P["WOOD_NEW"], CREME, 0.45), CREME, 0.42, 0, coin=True)
    rapace("ani_condor", 3.00, 0.66, 1.15, mele(NOIR, P["STONE"], 0.08), mele(NOIR, P["STONE"], 0.15), mele(P["VERMILION"], P["STONE"], 0.6), 0.27, 7, bec=CREME, collier=P["PAPER"], bande=mele(P["PAPER"], P["STONE"], 0.2))
    rapace("ani_vautour", 2.55, 0.62, 1.02, mele(P["WOOD_NEW"], P["STONE"], 0.45), mele(P["WOOD_NEW"], BRUN, 0.4), CREME, 0.22, 7, collier=CREME)
    rapace("ani_pygargue", 2.10, 0.50, 0.88, mele(NOIR, BRUN, 0.35), mele(NOIR, BRUN, 0.3), P["PAPER"], 0.30, 6, bec=P["WOOD_NEW"])


bouquetin()
chamois()
cervides()
renard()
lievre()
lievre("ani_lievre_brun", mele(BRUN, P["STONE"], 0.35), CREME)  # ne blanchit pas l'hiver
lagopede()
orignal()
renne()
chevres()
guanaco()
renard("ani_culpeo", mele(P["STONE"], P["ITINERAIRE"], 0.35))
rapaces()
ecrire("faune/modules.glb", formes)
