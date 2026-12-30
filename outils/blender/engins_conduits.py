"""Engins conduits par le joueur, aux cotes publiées par les fabricants (sources : game/data/materiel.json).

Ski-Doo Summit X 850 E-TEC de 165 pouces : 3,299 m de long, 1,306 m de haut, skis écartés de 0,864 m, chenille
de 16 x 3 pouces. Voile Niviuk Kode 2 P 24 : 34 caissons, 24 m², 10,50 m d'envergure, corde de 2,79 m.
Sculptés à la main ; aucun fichier, dessin ou logo du constructeur n'est repris.
Avant vers +z. Moto : y = 0 à la neige. Voile : origine aux mousquetons de la sellette.
Pour la voile et les suspentes, l'alpha du sommet porte la place dans la corde (0 bord d'attaque, 1 bord de fuite)
ou le long de la suspente (0 mousqueton, 1 voile) : voir game/shaders/voile.gdshader.
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import LAMPE, P, VERRE, VITRE, rot  # noqa: E402
from engins import CAOUTCHOUC, CLAIR, NOIR, SOMBRE, _enveloppe, _roue  # noqa: E402
from moulage import GALVA_M, PEINT_M, TOILE_M, Forme, clair, de, ecrire, fonce  # noqa: E402

formes: list[Forme] = []
COTE = np.array(((0, 0, 1.0), (0, 1.0, 0), (1.0, 0, 0)))  # contour (z, y) épaissi selon x


def hexa(h: str, m: int):
    return de([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], m)


ORANGE = hexa("f07a1c", PEINT_M)
GRIS = hexa("8f8a80", GALVA_M)
CHENILLE = [(-1.585, 0.165, 0.135), (-1.35, 0.075, 0.055), (-0.42, 0.075, 0.055), (-0.12, 0.16, 0.055), (0.13, 0.42, 0.095), (-1.12, 0.45, 0.06)]


def forme(nom: str) -> Forme:
    f = Forme(nom)
    formes.append(f)
    return f


# ------------------------------------------------------------------ motoneige
def corps() -> None:
    f = forme("moto_corps")
    # tunnel court et marchepieds ajourés
    cote = [(-1.62, 0.63), (-1.66, 0.70), (0.10, 0.60), (0.18, 0.40), (-0.25, 0.42)]
    for s in (-1, 1):
        f.profil((s * 0.215, 0, 0), cote, -0.012, 0.012, ORANGE, neige=0, r=COTE)
        for k in range(8):   # barreaux du marchepied
            f.boite((s * 0.325, 0.375 + 0.003 * k, 0.12 - k * 0.13), (0.19, 0.014, 0.05), SOMBRE, neige=0)
        f.tube([(s * 0.23, 0.38, 0.22), (s * 0.43, 0.375, 0.16), (s * 0.435, 0.40, -0.72), (s * 0.40, 0.47, -0.98), (s * 0.23, 0.55, -1.12)], 0.016, 8, ORANGE, neige=0)
        # carter arrière relevé et poignées
        f.tube([(s * 0.21, 0.70, -1.45), (s * 0.24, 0.79, -1.62), (s * 0.20, 0.81, -1.70)], 0.013, 8, NOIR, neige=0)
        f.boite((s * 0.13, 0.675, -1.665), (0.13, 0.035, 0.014), P["VERMILION"], LAMPE, 0, ch=0)
    f.tube([(-0.20, 0.81, -1.70), (0.20, 0.81, -1.70)], 0.013, 8, NOIR, neige=0)
    f.quad((-0.215, 0.70, -1.66), (0.215, 0.70, -1.66), (0.215, 0.60, 0.10), (-0.215, 0.60, 0.10), ORANGE, neige=0)
    f.boite((0, 0.70, -1.25), (0.30, 0.03, 0.55), NOIR, neige=0, r=rot("x", 3))
    f.quad((-0.21, 0.66, -1.66), (0.21, 0.66, -1.66), (0.22, 0.40, -1.80), (-0.22, 0.40, -1.80), CAOUTCHOUC, neige=0)

    # selle compacte et réservoir
    def selle(z, l, bas, haut):
        return [np.array((x, y, z)) for x, y in ((-l, bas), (l, bas), (l * 1.02, haut - 0.06), (l * 0.70, haut), (0, haut + 0.012), (-l * 0.70, haut), (-l * 1.02, haut - 0.06))]
    f.peau([selle(-0.98, 0.10, 0.62, 0.74), selle(-0.90, 0.15, 0.62, 0.84), selle(-0.55, 0.165, 0.60, 0.865), selle(-0.22, 0.15, 0.58, 0.85), selle(-0.10, 0.12, 0.58, 0.84)], de(NOIR, TOILE_M), neige=0)
    f.peau([selle(-0.12, 0.15, 0.56, 0.87), selle(0.05, 0.22, 0.54, 0.94), selle(0.28, 0.27, 0.54, 1.02), selle(0.45, 0.24, 0.54, 1.04)], NOIR, neige=0)

    # flancs noirs, capot orange, nez : sections en travers (demi-largeurs basse, large, haute ; hauteurs)
    def coque(z, l0, l1, l2, y0, y1, y2):
        d = [(l0, y0), (l1, y0 + (y1 - y0) * 0.45), (l1, y1), (l2, y2), (l2 * 0.45, y2 + 0.022)]
        return [np.array((x, y, z)) for x, y in d] + [np.array((-x, y, z)) for x, y in d[::-1]]
    f.peau([coque(-0.02, 0.18, 0.25, 0.20, 0.40, 0.70, 0.84), coque(0.10, 0.24, 0.36, 0.25, 0.34, 0.78, 0.95), coque(0.34, 0.27, 0.41, 0.22, 0.30, 0.82, 0.99),
            coque(0.60, 0.25, 0.39, 0.19, 0.32, 0.72, 0.90), coque(0.74, 0.19, 0.28, 0.14, 0.40, 0.62, 0.78)], NOIR, neige=0)
    f.peau([coque(0.30, 0.25, 0.30, 0.17, 0.88, 0.99, 1.10), coque(0.46, 0.33, 0.345, 0.19, 0.80, 0.93, 1.125), coque(0.72, 0.30, 0.31, 0.19, 0.70, 0.83, 1.04),
            coque(0.94, 0.20, 0.235, 0.15, 0.64, 0.75, 0.90), coque(1.09, 0.09, 0.14, 0.09, 0.62, 0.69, 0.78), coque(1.16, 0.03, 0.06, 0.04, 0.635, 0.665, 0.70)], ORANGE, neige=0)
    f.peau([coque(0.40, 0.09, 0.12, 0.09, 1.09, 1.14, 1.175), coque(0.62, 0.10, 0.14, 0.11, 1.02, 1.10, 1.130), coque(0.80, 0.09, 0.12, 0.09, 0.94, 1.01, 1.035)], NOIR, neige=0)
    f.peau([coque(0.72, 0.12, 0.17, 0.14, 0.50, 0.58, 0.69), coque(1.00, 0.10, 0.15, 0.12, 0.52, 0.58, 0.64), coque(1.13, 0.06, 0.10, 0.08, 0.56, 0.60, 0.635)], NOIR, neige=0)
    f.tube([(-0.20, 0.60, 0.98), (-0.13, 0.615, 1.16), (0.13, 0.615, 1.16), (0.20, 0.60, 0.98)], 0.016, 8, NOIR, neige=0)
    for s in (-1, 1):   # optiques à diodes, ouïes, bandes
        f.boite((s * 0.155, 0.875, 0.905), (0.13, 0.05, 0.05), NOIR, neige=0, r=rot("y", s * 32) @ rot("x", 32))
        f.boite((s * 0.158, 0.886, 0.925), (0.105, 0.028, 0.03), clair(P["YELLOW"], 0.85), LAMPE, 0, r=rot("y", s * 32) @ rot("x", 32), ch=0.004)
        for i in range(5):
            f.boite((s * 0.402, 0.56 + i * 0.045, 0.42), (0.012, 0.016, 0.20 - i * 0.012), SOMBRE, neige=0, ch=0, r=rot("x", 8))
        f.profil((s * 0.415, 0, 0), [(0.10, 0.40), (0.17, 0.40), (0.24, 0.62), (0.17, 0.62)], -0.006, 0.006, ORANGE, neige=0, r=COTE)
    f.tour((0.0, 0.94, 0.10), [(0.045, 0), (0.05, 0.015), (0.04, 0.03)], 14, SOMBRE, neige=0)
    f.quad((-0.13, 1.165, 0.36), (0.13, 1.165, 0.36), (0.12, 1.235, 0.30), (-0.12, 1.235, 0.30), VERRE, VITRE, 0)  # écran
    # triangles avant, amortisseurs
    for s in (-1, 1):
        for y, z in ((0.27, 0.62), (0.27, 0.88), (0.42, 0.72)):
            f.tube([(s * 0.405, y - 0.02, 0.745), (s * 0.17, y + 0.16, z)], 0.014, 8, SOMBRE, neige=0)
        _ressort(f, np.array((s * 0.36, 0.27, 0.77)), np.array((s * 0.21, 0.70, 0.70)))
        f.poutre((s * 0.415, 0.13, 0.745), (s * 0.385, 0.44, 0.70), 0.045, 0.07, GRIS, neige=0)
    # suspension arrière : rails, bras, amortisseurs, roues
    for s in (-1, 1):
        rail = [(-1.52, 0.17), (-1.30, 0.115), (-0.42, 0.115), (-0.20, 0.20), (-0.17, 0.245), (-0.30, 0.215), (-0.50, 0.175), (-1.30, 0.175), (-1.50, 0.215)]
        f.profil((s * 0.10, 0, 0), rail, -0.012, 0.012, GRIS, neige=0, r=COTE)
        for z in (-1.30, -0.95, -0.62, -0.42):
            _roue(f, s * 0.135, 0.105, z, 0.05, 0.03)
        _roue(f, s * 0.11, 0.165, -1.585, 0.112, 0.035)
        f.tube([(s * 0.10, 0.19, -0.42), (s * 0.18, 0.50, -0.14)], 0.016, 8, SOMBRE, neige=0)
        f.tube([(s * 0.10, 0.19, -1.02), (s * 0.18, 0.56, -0.72)], 0.016, 8, SOMBRE, neige=0)
        _roue(f, s * 0.12, 0.44, -1.12, 0.045, 0.03)
    f.tube([(-0.12, 0.165, -1.585), (0.12, 0.165, -1.585)], 0.014, 8, SOMBRE, neige=0)
    f.tour((-0.12, 0.42, 0.13), [(0.08, 0), (0.08, 0.24)], 16, SOMBRE, r=rot("z", -90), neige=0)
    _ressort(f, np.array((0, 0.17, -1.05)), np.array((0, 0.50, -0.70)))
    _ressort(f, np.array((0, 0.19, -0.44)), np.array((0, 0.50, -0.22)))


def _ressort(f, a, b) -> None:
    d = b - a
    l = np.linalg.norm(d)
    d = d / l
    u = np.cross(d, (1.0, 0, 0))
    u /= np.linalg.norm(u)
    v = np.cross(d, u)
    f.tube([a, a + d * l * 0.55], 0.012, 8, CLAIR, neige=0)
    f.tube([a + d * l * 0.45, b], 0.022, 8, SOMBRE, neige=0)
    f.tube([a + d * l * (0.10 + 0.72 * t / 40) + (u * math.cos(t * 1.1) + v * math.sin(t * 1.1)) * 0.034 for t in range(41)], 0.0055, 6, ORANGE, neige=0)


def guidon() -> None:
    f = forme("moto_guidon")   # origine : axe de colonne, (0, 1.06, 0.33)
    f.tube([(0, -0.02, 0.0), (0, 0.17, -0.10)], 0.022, 10, NOIR, neige=0)
    f.tube([(-0.40, 0.165, -0.20), (-0.27, 0.185, -0.15), (-0.09, 0.17, -0.10), (0.09, 0.17, -0.10), (0.27, 0.185, -0.15), (0.40, 0.165, -0.20)], 0.012, 8, NOIR, neige=0)
    f.tube([(-0.055, 0.17, -0.10), (-0.05, 0.235, -0.12), (0, 0.255, -0.125), (0.05, 0.235, -0.12), (0.055, 0.17, -0.10)], 0.011, 8, NOIR, neige=0)
    f.boite((0, 0.165, -0.10), (0.16, 0.05, 0.05), NOIR, neige=0)
    for s in (-1, 1):
        f.tube([(s * 0.28, 0.184, -0.153), (s * 0.40, 0.165, -0.20)], 0.018, 8, CAOUTCHOUC, neige=0)
        f.tube([(s * 0.405, 0.164, -0.202), (s * 0.41, 0.15, -0.16), (s * 0.34, 0.15, -0.10), (s * 0.25, 0.17, -0.10)], 0.010, 6, NOIR, neige=0)
        f.boite((s * 0.35, 0.155, -0.112), (0.13, 0.07, 0.012), ORANGE, neige=0, r=rot("y", s * 18))
        f.tube([(s * 0.24, 0.18, -0.13), (s * 0.36, 0.16, -0.135)], 0.006, 6, SOMBRE, neige=0)


def ski() -> None:
    f = forme("moto_ski")   # origine : sous la jambe de force ; symétrique
    prof = [(-0.36, 0.055, 0.115), (-0.30, 0.035, 0.125), (-0.10, 0.03, 0.13), (0.25, 0.03, 0.135), (0.50, 0.045, 0.14), (0.66, 0.09, 0.13), (0.76, 0.155, 0.10), (0.815, 0.215, 0.05)]
    an = []
    for z, y, l in prof:
        an.append([np.array((x, y + h, z)) for x, h in ((-l, 0.022), (-l * 0.98, 0), (-0.05, 0), (0, -0.024), (0.05, 0), (l * 0.98, 0), (l, 0.022), (0.055, 0.016), (0.045, 0.04), (-0.045, 0.04), (-0.055, 0.016))])
    f.peau(an, NOIR, neige=0)
    f.tube([(0, 0.0, -0.15), (0, -0.002, 0.20)], 0.007, 6, CLAIR, neige=0)
    f.tube([(-0.07, 0.10, 0.52), (-0.065, 0.24, 0.60), (-0.035, 0.27, 0.72), (0.035, 0.27, 0.72), (0.065, 0.24, 0.60), (0.07, 0.10, 0.52)], 0.013, 8, ORANGE, neige=0)
    f.tube([(0, 0.27, 0.72), (0, 0.205, 0.80)], 0.013, 8, ORANGE, neige=0)
    for s in (-1, 1):
        f.profil((s * 0.042, 0, 0), [(-0.10, 0.05), (0.10, 0.05), (0.04, 0.13), (-0.04, 0.13)], -0.006, 0.006, GRIS, neige=0, r=COTE)


def chenille() -> None:
    """La bande lisse ; les 47 rangées de crampons tournent dans le jeu."""
    f = forme("moto_chenille")
    c = [np.array((float(p[0]), float(p[1]))) for p in _enveloppe(CHENILLE, 15)]
    m = sum(c) / len(c)
    dedans = [p + (m - p) / np.linalg.norm(m - p) * 0.018 for p in c]
    for i in range(len(c)):
        j = (i + 1) % len(c)
        for q in (c, dedans):
            f.quad((-0.203, q[i][1], q[i][0]), (0.203, q[i][1], q[i][0]), (0.203, q[j][1], q[j][0]), (-0.203, q[j][1], q[j][0]), CAOUTCHOUC, neige=0)
        for x in (-0.203, 0.203):
            f.quad((x, c[i][1], c[i][0]), (x, c[j][1], c[j][0]), (x, dedans[j][1], dedans[j][0]), (x, dedans[i][1], dedans[i][0]), CAOUTCHOUC, neige=0)
    f = forme("moto_crampon")   # y vers l'extérieur, z dans le sens de marche ; 3 pouces, en godet
    for x, h in ((-0.155, 0.066), (-0.05, 0.076), (0.05, 0.076), (0.155, 0.066)):
        f.boite((x, h / 2, 0), (0.088, h, 0.012), CAOUTCHOUC, neige=0, ch=0, r=rot("x", 6))
    f.boite((0, 0.006, 0), (0.40, 0.016, 0.035), CAOUTCHOUC, neige=0, ch=0)


# ------------------------------------------------------------------ parapente
CELLULES, DEMI, CORDE, HAUT = 34, 5.25, 2.79, 6.35
CARMIN, SARCELLE, ENCRE, BLANC = hexa("e8256f", TOILE_M), hexa("12a596", TOILE_M), hexa("15171b", TOILE_M), hexa("dfe9ea", TOILE_M)
# (place dans la corde, extrados, intrados) en part de corde
COUPE = [(0.0, 0.004, -0.004), (0.012, 0.034, -0.022), (0.05, 0.075, -0.040), (0.12, 0.112, -0.050), (0.22, 0.133, -0.052), (0.34, 0.134, -0.048),
         (0.48, 0.117, -0.040), (0.62, 0.090, -0.031), (0.76, 0.057, -0.021), (0.89, 0.025, -0.011), (1.0, 0.0, 0.0)]


def _voute() -> np.ndarray:
    """Arc vu de face : plat au centre, qui plonge aux bouts ; 8,86 m projetés pour 10,50 m à plat."""
    s = np.linspace(0, 1, 201)
    for k in np.linspace(0.6, 2.2, 161):
        a = k * s ** 1.45
        x = np.concatenate(([0], np.cumsum(np.cos((a[1:] + a[:-1]) / 2)))) * DEMI / 200
        if x[-1] <= 4.43:
            break
    y = -np.concatenate(([0], np.cumsum(np.sin((a[1:] + a[:-1]) / 2)))) * DEMI / 200
    return np.column_stack((x, y, a))


VOUTE = _voute()


def _corde(t: float) -> float:
    return CORDE * max(1 - abs(t * 0.955) ** 2.35, 0) ** 0.62


def point(t: float, u: float, dessus: float, gonfle=0.0) -> np.ndarray:
    """t : -1..1 en envergure ; u : 0..1 dans la corde ; dessus : hauteur dans le profil, en part de corde."""
    q = abs(t) * 200
    x, y, a = (float(np.interp(q, range(201), VOUTE[:, i])) for i in range(3))
    c = _corde(t)
    s = 1 if t >= 0 else -1
    n = np.array((s * math.sin(a), math.cos(a), 0))
    avant = 0.30 * CORDE + (c - CORDE) * 0.42   # bouts en retrait, bord d'attaque en arc
    return np.array((s * x, HAUT + y, 0)) + n * (dessus * c + gonfle) + np.array((0, 0, avant - u * c))


def _teinte(t: float, u: float):
    """Bande carmin qui file du bord d'attaque au bout et pan encre derrière, d'après la livrée « Teal »."""
    if abs(t) > 0.42 and abs(abs(t) - (0.90 - 0.42 * u)) < 0.045 + 0.09 * u:
        return CARMIN
    if 0.34 < u < 0.80 and abs(abs(t) - (0.60 - 0.30 * (u - 0.5))) < 0.085:
        return ENCRE
    return SARCELLE


def voile() -> None:
    f = forme("voile")
    aire = 0.0
    bombe = [0, 0.75, 1, 0.75, 0]
    for k in range(CELLULES):
        t0, t1 = -1 + 2 * k / CELLULES, -1 + 2 * (k + 1) / CELLULES
        ts = [t0 + (t1 - t0) * q for q in (0, 0.25, 0.5, 0.75, 1)]
        large = DEMI * (t1 - t0)
        aire += large * (_corde(t0) + _corde(t1)) / 2

        def g(u):
            return 0.085 * large * min(u * 14, 1) * (1 - u) ** 0.5
        for i, (u0, h0, b0) in enumerate(COUPE[:-1]):
            u1, h1, b1 = COUPE[i + 1]
            m = (u0 + u1) / 2
            for q in range(4):
                a, b = ts[q], ts[q + 1]
                f.quad(point(a, u0, h0, g(u0) * bombe[q]), point(b, u0, h0, g(u0) * bombe[q + 1]),
                       point(b, u1, h1, g(u1) * bombe[q + 1]), point(a, u1, h1, g(u1) * bombe[q]), _teinte((a + b) / 2, m), 2, m)
                if i in (1, 2) and abs(t0 + t1) < 1.7 and q in (1, 2):
                    continue   # bouches des caissons
                f.quad(point(a, u0, b0, -g(u0) * bombe[q] * 0.8), point(b, u0, b0, -g(u0) * bombe[q + 1] * 0.8),
                       point(b, u1, b1, -g(u1) * bombe[q + 1] * 0.8), point(a, u1, b1, -g(u1) * bombe[q] * 0.8), BLANC, 2, m)
        for i in range(1, len(COUPE) - 1):   # cloison
            u0, h0, b0 = COUPE[i]
            u1, h1, b1 = COUPE[i + 1]
            f.quad(point(t0, u0, h0), point(t0, u1, h1), point(t0, u1, b1), point(t0, u0, b0), fonce(BLANC, 0.25), 2, (u0 + u1) / 2)
    print(f"  voile : {aire:.1f} m² à plat, {2 * VOUTE[-1][0]:.2f} m d'envergure projetée")


def _bas(u: float) -> float:
    return float(np.interp(u, [c[0] for c in COUPE], [c[2] for c in COUPE]))


def suspentes() -> None:
    """Rangs A, B, C et freins, en cascade ; matière 0 : suit la voile, 3 : tirée par le frein."""
    f = forme("suspentes")
    couleurs = [hexa(h, TOILE_M) for h in ("d8343a", "e8c23c", "2f6fb0", "e07020")]

    def fil(a, b, col, m, l):
        d = b - a
        for axe in ((1.0, 0, 0), (0, 0, 1.0)):
            u = np.cross(d, axe)
            u *= l / np.linalg.norm(u)
            f.quad(a - u, a + u, b + u, b - u, col, m, 1.0)
    for s in (-1, 1):
        for r, (u, col) in enumerate(zip((0.10, 0.36, 0.64, 1.0), couleurs)):
            frein = r == 3
            bas = np.array((s * 0.30, 0.50, -0.10)) if frein else np.array((s * 0.21, 0.52, 0.03 - 0.03 * r))
            for t in ((0.42, 0.74) if frein else (0.10, 0.30, 0.52, 0.74)):
                but = point(s * t, u, _bas(u))
                noeud = bas + (but - bas) * 0.66
                fil(bas, noeud, col, 3 if frein else 0, 0.0026)
                for k in ((-0.16, -0.04, 0.10) if frein else (-0.06, 0.05)):
                    fil(noeud, point(s * (t + k), u, _bas(u)), col, 3 if frein else 0, 0.0018)
        fil(np.array((s * 0.21, 0.52, 0.0)), point(s * 0.955, 0.4, _bas(0.4)), couleurs[1], 0, 0.0022)


def sellette() -> None:
    f = forme("sellette")
    toile = hexa("24282e", TOILE_M)
    # assise et dossier : le bassin du pilote est à 0,42 m sous les mousquetons
    f.peau([[np.array((x, y, z)) for x, y in ((-0.17, b), (0.17, b), (0.20, b + 0.06), (0.17, b + 0.075), (-0.17, b + 0.075), (-0.20, b + 0.06))]
            for z, b in ((0.30, -0.50), (0.10, -0.555), (-0.12, -0.56), (-0.24, -0.50))], toile, neige=0)
    f.peau([[np.array((x, y, z)) for x, z in ((-0.17, d), (-0.12, d - 0.10), (0.12, d - 0.10), (0.17, d), (0.12, d + 0.02), (-0.12, d + 0.02))]
            for y, d in ((-0.54, -0.20), (-0.30, -0.24), (-0.05, -0.23), (0.10, -0.20))], toile, neige=0)
    for s in (-1, 1):
        for a in ((s * 0.19, -0.48, 0.16), (s * 0.17, -0.46, -0.20), (s * 0.15, 0.06, -0.20)):
            f.poutre(a, (s * 0.21, 0.0, 0.0), 0.030, 0.006, NOIR, neige=0)
        f.tube([(s * 0.21, -0.025, 0), (s * 0.215, 0.0, 0.018), (s * 0.21, 0.03, 0), (s * 0.205, 0.0, -0.018), (s * 0.21, -0.025, 0)], 0.005, 6, CLAIR, neige=0)
        for r in range(3):   # élévateurs de 0,50 m
            f.poutre((s * 0.21, 0.02, 0), (s * 0.21, 0.52, 0.03 - 0.03 * r), 0.014, 0.003, [CARMIN, NOIR, NOIR][r], neige=0)


corps()
guidon()
ski()
chenille()
voile()
suspentes()
sellette()
ecrire("engins/modules.glb", formes)
