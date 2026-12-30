"""Remontées mécaniques : pylônes, gares, sièges, cabines, tapis et voies.

blender --background --factory-startup --python outils/blender/remontees.py

Repère : la ligne part vers -z ; y = 0 au niveau du câble pour têtes, gares et véhicules,
au niveau de la neige pour tapis, voies et cabanes. Suffixe « _m » : version vue de loin.
"""
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from atelier import *  # noqa: E402,F403

PIERRE_M, PLANCHES, BARDAGE, TOLE = 7, 8, 9, 10
BLANC = P["PAPER"]
GOMME = (0.17, 0.17, 0.18)
GALVA = (0.76, 0.78, 0.80)
ACIER = (0.55, 0.57, 0.60)
ACIER_NOIR = (0.24, 0.25, 0.27)
CUIR = (0.20, 0.20, 0.22)
BETON = (0.70, 0.69, 0.66)
UNI = (1, 1, 1)  # la teinte vient de l'instance
formes: list[Forme] = []


def forme(nom, taille=(1, 1, 1)) -> Forme:
    f = Forme(nom, taille)
    formes.append(f)
    return f


# classe physique lue par game/shaders/appareils.gdshaderinc, rangée avec la matière : matière + 16 * classe
CLASSES = {GALVA: 1, ACIER: 4, ACIER_NOIR: 4, GOMME: 3, CUIR: 3, BETON: 5, BOIS: 0, BOIS_NOIR: 0, PIERRE: 0, (0.02, 0.02, 0.02): 3}


def physique(formes) -> None:
    proches = np.array(list(CLASSES), float)
    for f in formes:
        for i, (a, b, c, col, mat, neige) in enumerate(f.tris):
            classe = 0
            if mat in (TEINTE_A, TEINTE_B, TOLE):
                classe = 2
            elif mat == FIXE:   # les pièces d'une couleur inconnue sont laquées
                e = np.abs(proches - np.array(col)).max(1)
                classe = list(CLASSES.values())[int(e.argmin())] if e.min() < 0.05 else 2
            f.tris[i] = (a, b, c, col, mat + 16 * classe, neige)


def lisser(chemin, angle=38.0) -> None:
    """Arrondit les normales des tubes dans le .glb écrit : l'angle entre facettes voisines décide."""
    import json
    import struct
    brut = bytearray(chemin.read_bytes())
    n_json = struct.unpack_from("<I", brut, 12)[0]
    doc = json.loads(brut[20:20 + n_json])
    debut = 28 + n_json

    def vue(i, nb):
        a = doc["accessors"][i]
        o = debut + doc["bufferViews"][a["bufferView"]]["byteOffset"]
        return np.frombuffer(brut, "<f4", a["count"] * nb, o).reshape(-1, nb)
    seuil = math.cos(math.radians(angle))
    for m in doc["meshes"]:
        at = m["primitives"][0]["attributes"]
        pos, nor, u0, u1 = vue(at["POSITION"], 3), vue(at["NORMAL"], 3), vue(at["TEXCOORD_0"], 2), vue(at["TEXCOORD_1"], 2)
        cle = np.round(np.column_stack((pos, u0, u1)), 4)
        _, groupe = np.unique(cle, axis=0, return_inverse=True)
        groupe = groupe.ravel()
        ordre = np.argsort(groupe, kind="stable")
        neuf = nor.copy()
        for g in np.split(ordre, np.flatnonzero(np.diff(groupe[ordre])) + 1):
            if len(g) < 2:
                continue
            d = nor[g] @ nor[g].T
            s = np.where(np.abs(d) > seuil, np.sign(d), 0) @ nor[g]
            neuf[g] = s / np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
        a = doc["accessors"][at["NORMAL"]]
        o = debut + doc["bufferViews"][a["bufferView"]]["byteOffset"]
        brut[o:o + neuf.nbytes] = neuf.astype("<f4").tobytes()
    chemin.write_bytes(brut)


def miroir(f) -> None:
    """Ajoute le symétrique gauche-droite de tout ce qui est déjà sculpté."""
    for a, b, c, col, mat, neige in list(f.tris):
        q = []
        for p in (a, b, c):
            p = p.copy()
            p[0] *= -1
            p[3] *= -1
            q.append(p)
        f.tris.append((*q, col, mat, neige))


def roue(f, c, ray, ep, n=10, col=GOMME, moyeu=GALVA) -> None:
    """Galet d'axe x : bandage de caoutchouc et flasque clair."""
    q = rot("z", 90)
    f.tour(np.array(c) + (ep / 2, 0, 0), [(ray * 0.9, 0), (ray, ep * 0.2), (ray, ep * 0.8), (ray * 0.9, ep)], n, col, r=q, neige=0)
    f.tour(np.array(c) + (ep / 2 + 0.012, 0, 0), [(ray * 0.62, 0), (ray * 0.62, ep + 0.024)], n, moyeu, r=q, neige=0)


def poulie(f, y, ray, n=24, rayons=6, col=UNI, mat=TEINTE_B) -> None:
    """Grande roue horizontale de retour."""
    e, h = 0.30, 0.22
    f.tour((0, y, 0), [(ray - e, -h * 0.7), (ray, -h), (ray, h), (ray - e, h * 0.7), (ray - e, -h * 0.7)], n, col, mat, bouts=False)
    f.tour((0, y, 0), [(ray + 0.01, -0.07), (ray + 0.01, 0.07)], n, GOMME, bouts=False)
    f.tour((0, y, 0), [(0.42, -0.32), (0.42, 0.32)], 10, ACIER_NOIR)
    for i in range(rayons):
        a = 2 * math.pi * i / rayons
        d = np.array((math.cos(a), 0, math.sin(a)))
        f.poutre(d * 0.3 + (0, y, 0), d * (ray - e * 0.6) + (0, y, 0), 0.2, 0.26, col, mat, bouts=False)


def echelle(f, bas, haut, ancre=False, x=0.0, z=0.0, n=14, attache=0.0) -> None:
    """Échelle à crinoline ; `ancre` : barreaux répartis sur la hauteur du fût."""
    g = lambda y, dx: ((0, y, 0, x + dx, 0, z) if ancre else (x + dx, y, z))
    for dx in (-0.2, 0.2):
        f.poutre(g(bas, dx), g(haut, dx), 0.035, 0.035, GALVA, bouts=False)
    for i in range(n):
        y = bas + (haut - bas) * (i + 0.5) / n
        f.poutre(g(y, -0.2), g(y, 0.2), 0.03, 0.03, GALVA, neige=0.2, bouts=False)
        if attache and i % 4 == 1:  # pattes jusqu'au fût
            for dx in (-0.2, 0.2):
                p = np.array(g(y, dx), float)
                q = p.copy()
                q[-1] -= attache
                f.poutre(p, q, 0.04, 0.04, GALVA, neige=0.2, bouts=False)


# ------------------------------------------------------------------ pylônes

def futs() -> None:
    for nom, r0, r1, n in (("fut_tube", 0.42, 0.30, 12), ("fut_gros", 0.72, 0.50, 14), ("fut_teleski", 0.19, 0.14, 8)):
        f = forme(nom, (1, 11, 1))
        cran = [0.0, 0.34, 0.67, 1.0]
        for a, b in zip(cran, cran[1:]):
            ra, rb = r0 + (r1 - r0) * a, r0 + (r1 - r0) * b
            f.tube([(0, a, 0, 0, 0, 0), (0, b, 0, 0, 0, 0)], [ra, rb], n, GALVA if nom != "fut_teleski" else mele(GALVA, ACIER, 0.4), neige=0.4, bouts=False)
            if a and nom != "fut_teleski":  # brides boulonnées
                f.tour((0, a, 0, 0, -0.05, 0), [(ra + 0.10, 0), (ra + 0.10, 0.1)], n, ACIER)
        if nom != "fut_teleski":
            f.tour((0, 0, 0, 0, 0.0, 0), [(r0 + 0.26, 0), (r0 + 0.26, 0.10), (r0 + 0.10, 0.10)], n, ACIER)  # platine
            for i in range(n):  # tiges d'ancrage et goussets
                a = 2 * math.pi * i / n
                f.tour((0, 0, 0, math.cos(a) * (r0 + 0.19), 0.10, math.sin(a) * (r0 + 0.19)), [(0.035, 0), (0.035, 0.12)], 6, GALVA)
                if i % 2 == 0:
                    f.poutre((0, 0, 0, math.cos(a) * (r0 + 0.16), 0.12, math.sin(a) * (r0 + 0.16)), (0, 0, 0, math.cos(a) * (r0 - 0.02), 0.42, math.sin(a) * (r0 - 0.02)), 0.03, 0.12, ACIER)
            echelle(f, 0.18, 0.99, True, 0.0, r0 + 0.16, 24, 0.34)
        f = forme(nom + "_m", (1, 11, 1))
        f.tube([(0, 0, 0, 0, 0, 0), (0, 1, 0, 0, 0, 0)], [r0, r1], 5, GALVA, neige=0.4, bouts=False)

    # treillis de téléphérique : quatre membrures et croisillons
    for suffixe, pan in (("", 9), ("_m", 4)):
        f = forme("fut_treillis" + suffixe, (1, 28, 1))
        membrure = lambda t, sx, sz: (sx * (3.6 - 2.3 * t), t, sz * (3.0 - 1.9 * t), 0, 0, 0)
        ep = 1.0 if not suffixe else 1.25
        for sx in (-1, 1):
            for sz in (-1, 1):
                f.poutre(membrure(0, sx, sz), membrure(1, sx, sz), 0.34 * ep, 0.34 * ep, UNI, TEINTE_A, neige=0.3, bouts=False)
                if not suffixe:  # platine boulonnée sur le massif, posé à part
                    f.boite((sx * 3.6, 0, sz * 3.0, 0, 0.09, 0), (0.9, 0.08, 0.9), ACIER)
        for i in range(pan):
            t0, t1 = 1 - (1 - i / pan) ** 0.85, 1 - (1 - (i + 1) / pan) ** 0.85
            for (ax, az), (bx, bz) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
                f.poutre(membrure(t0, ax, az), membrure(t1, bx, bz), 0.15 * ep, 0.15 * ep, UNI, TEINTE_A, neige=0.2, bouts=False)
                if not suffixe:
                    f.poutre(membrure(t0, bx, bz), membrure(t1, ax, az), 0.15, 0.15, UNI, TEINTE_A, neige=0.2, bouts=False)
                f.poutre(membrure(t1, ax, az), membrure(t1, bx, bz), 0.18 * ep, 0.18 * ep, UNI, TEINTE_A, neige=0.8, bouts=False)
        if not suffixe:
            echelle(f, 0.03, 0.98, True, 0.0, 0.9, 40)


def massif(nom, col, mat, ch) -> None:
    """Fondation étirable : ancre 0..1 en y, ±0,5 en plan, arête haute abattue."""
    f = forme(nom, (2.0, 1.6, 2.0))
    coin = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    an = [[(sx * 0.5, y, sz * 0.5, -sx * d, e, -sz * d) for sx, sz in coin] for y, d, e in ((0, 0, 0), (1, 0, -ch), (1, ch, 0))]
    for a, b in zip(an, an[1:]):
        for i in range(4):
            j = (i + 1) % 4
            f.quad(a[i], a[j], b[j], b[i], col, mat, 0.3)
    f.quad(*an[-1], col, mat, 0.8)


def balancier(f, x, n, ray, pas, leger) -> None:
    """Train de galets d'un côté de la ligne, sous le câble (y = 0)."""
    l = n * pas
    dedans = x - 0.2
    f.boite((dedans, -ray - 0.05, 0), (0.12, 0.26, l * 0.94), UNI, TEINTE_B)
    if leger:
        f.boite((x, -ray, 0), (0.14, ray * 1.6, l), GOMME, neige=0.2)
        return
    for i in range(n):
        roue(f, (x, -ray, (i - (n - 1) / 2) * pas), ray, 0.13)
    for i in range(n // 2):  # petits balanciers par paires
        z = (i * 2 + 0.5 - (n - 1) / 2) * pas
        f.boite((dedans + 0.085, -ray, z), (0.06, 0.14, pas * 1.5), ACIER)
    for s in (-1, 1):  # rattrape-câble
        f.boite((x - 0.11, -ray - 0.02, s * l * 0.46), (0.05, 0.34, 0.24), P["YELLOW"])


def garde_corps(f, a, b, h=1.0, col=P["YELLOW"], montants=3) -> None:
    a, b = np.array(a, float), np.array(b, float)
    for t in (0.55, 1.0):
        f.poutre(a + (0, h * t, 0), b + (0, h * t, 0), 0.045, 0.045, col, neige=0.6, bouts=False)
    for i in range(montants):
        p = a + (b - a) * i / (montants - 1)
        f.poutre(p, p + (0, h, 0), 0.05, 0.05, col, neige=0.2, bouts=False)


def tetes() -> None:
    for nom, cote, n, ray, pas, ep in (("tete_siege", 2.7, 8, 0.23, 0.52, 0.34), ("tete_cabine", 3.0, 12, 0.25, 0.56, 0.44)):
        for leger in (False, True):
            f = forme(nom + ("_m" if leger else ""))
            for s in (-1, 1):
                balancier(f, cote, n, ray, pas, leger)
                f.poutre((cote - 0.34, 1.0, 0), (cote - 0.26, -0.3, 0), 0.5, 0.16, UNI, TEINTE_B)
                if not leger:
                    l = n * pas
                    f.boite((cote - 0.82, -0.62, 0), (0.6, 0.06, l), GALVA, neige=0.5)  # passerelle d'entretien
                    garde_corps(f, (cote - 1.12, -0.6, -l / 2), (cote - 1.12, -0.6, l / 2))
                    for z in (-l * 0.3, l * 0.3):
                        f.poutre((cote - 0.3, -0.3, z), (cote - 1.1, -0.62, z), 0.07, 0.07, ACIER)
                if s < 0:
                    miroir(f)
                    break
            f.boite((0, 1.05, 0), (cote * 2 + 0.7, ep, ep), UNI, TEINTE_B, ch=0.04)
            if leger:
                continue
            f.boite((0, 0.86, 0), (1.3, 0.5, 0.9), ACIER, ch=0.06)
            for s in (-1, 1):  # potence de levage
                f.poutre((s * (cote - 0.4), 1.2, 0), (s * (cote - 0.4), 2.1, 0), 0.12, 0.12, GALVA)
                f.poutre((s * (cote - 1.0), 2.1, 0), (s * (cote + 0.4), 2.1, 0), 0.12, 0.14, GALVA)
            f.coussin((0, 1.05 + ep / 2 - 0.02, 0), cote * 1.4, ep * 0.95, 0.14, 5, 1)
    # téléphérique et trois câbles : la suspente contourne la console par l'extérieur
    for nom, c, dx0, yh, leger in (("tete_tram", 5.0, 0.4, -0.45, False), ("tete_tram", 5.0, 0.4, -0.45, True), ("tete_3s", 3.0, 0.2, -0.15, False), ("tete_3s", 3.0, 0.2, -0.15, True)):
        f = forme(nom + ("_m" if leger else ""))
        yb = yh - 0.5
        f.boite((0, yb, 0), (c * 2 + (1.0 if c > 4 else 0.7), 0.7, 1.4), UNI, TEINTE_B, ch=0.06)
        f.boite((0, -1.6, 0), (3.2, 0.9, 2.6), UNI, TEINTE_A)
        for s in (-1, 1):
            for dx in (-dx0, dx0) if not leger else (0,):
                pts = [(s * c + dx, 0.0 - (z / 3.4) ** 2 * 0.5, z) for z in (-3.4, -2, -0.7, 0.7, 2, 3.4)]
                for a, b in zip(pts, pts[1:]):
                    f.poutre(np.array(a) - (0, 0.17, 0), np.array(b) - (0, 0.17, 0), 0.16 if not leger else 0.7, 0.28, ACIER, bouts=False)
                if not leger:
                    for z in (-2.7, -1.5, 1.5, 2.7):
                        f.poutre((s * c + dx, -0.2 - (z / 3.4) ** 2 * 0.5, z), (s * c, yb - 0.1, z), 0.1, 0.16, GALVA)
            if leger:
                continue
            f.boite((s * c, yb - 0.1, 0), (0.2, 0.2, 6.0), UNI, TEINTE_B)
            for z in (-2.3, -1.7, -1.1, 1.1, 1.7, 2.3):  # galets du câble tracteur
                roue(f, (s * c, yh - 0.2, z), 0.2, 0.1)
            f.boite((s * (c - 1.4), yb + 0.41, 0), (1.6, 0.06, 5.0), GALVA)
            for z in (-1.9, 1.9):
                f.poutre((s * c, yb - 0.1, z), (s * (c - 2.1), yb + 0.33, z), 0.1, 0.1, GALVA)
            garde_corps(f, (s * (c - 2.15), yb + 0.4, -2.5), (s * (c - 2.15), yb + 0.4, 2.5), 1.1)
        if not leger:
            f.poutre((0, yb, 0), (0, 3.2, 0), 0.18, 0.18, GALVA)
            f.poutre((0, 3.1, 0), (0, 3.1, -1.6), 0.1, 0.1, GALVA)
    # téléski : bras léger et deux paires de galets
    for leger in (False, True):
        f = forme("tete_teleski" + ("_m" if leger else ""))
        f.boite((0, 0.42, 0), (3.1, 0.16, 0.16), UNI, TEINTE_B)
        for s in (-1, 1):
            f.poutre((s * 1.15, 0.4, 0), (s * 1.15, -0.2, 0), 0.08, 0.12, UNI, TEINTE_B)
            if leger:
                f.boite((s * 1.3, -0.16, 0), (0.08, 0.2, 0.8), GOMME)
            else:
                for z in (-0.28, 0.28):
                    roue(f, (s * 1.3, -0.17, z), 0.17, 0.08, 9)
                f.boite((s * 1.2, -0.17, 0), (0.05, 0.1, 0.8), ACIER)
        if not leger:
            f.coussin((0, 0.49, 0), 2.6, 0.18, 0.09, 4, 1)
    f = forme("matelas", (1, 1, 1))  # protection au bord d'une piste
    f.tour((0, -1.6, 0), [(0.70, 0), (0.70, 1.66)], 10, BLANC)
    for i in range(3):
        f.tour((0, 0.05 + i * 0.68, 0), [(0.62, 0), (0.72, 0.06), (0.72, 0.6), (0.62, 0.66)], 10, UNI if i % 2 == 0 else BLANC, TEINTE_B if i % 2 == 0 else FIXE)
    for y in (0.4, 1.7):
        f.tour((0, y, 0), [(0.735, 0), (0.735, 0.06)], 10, ACIER_NOIR, bouts=False)
    f.coussin((0, 2.05, 0), 0.9, 0.9, 0.16, 2, 2)


# ------------------------------------------------------------------ sièges

def pince(f, debrayable, leger=False) -> None:
    f.boite((0, 0.07, 0), (0.16, 0.18, 0.42 if debrayable else 0.24), ACIER_NOIR)
    if leger:
        return
    if debrayable:
        for z in (-0.2, 0.2):
            roue(f, (0.16, 0.20, z), 0.09, 0.07, 8)
        f.tour((-0.14, 0.10, -0.18), [(0.06, 0), (0.06, 0.36)], 7, P["YELLOW"], r=rot("x", 90))


def siege(places, debrayable, bulle=False, leger=False) -> None:
    f = forme(f"siege_{places}{'b' if bulle else ('d' if debrayable else '')}{'_m' if leger else ''}")
    l = places * 0.52 + 0.1
    pince(f, debrayable, leger)
    ray = 0.045 if debrayable else 0.035
    # suspente cintrée qui passe derrière le dossier
    pts = [(0, 0.05, 0), (0.18, 0.05, 0), (0.21, -0.10, 0), (0.21, -0.62, 0.06), (0.05, -1.10, 0.42), (0, -1.75, 0.58)]
    if places == 1:
        pts = [(0, 0.05, 0), (0.18, 0.05, 0), (0.21, -0.10, 0), (0.24, -0.6, 0.06), (0.42, -1.0, 0.16), (0.42, -2.75, 0.34), (0.36, -3.08, 0.26), (-0.18, -3.09, 0.10)]
    f.tube(pts, ray * 1.35, 4 if leger else 7, GALVA, bouts=False)
    h = -1.75
    if places > 1:
        f.poutre((-l / 2, h, 0.58), (l / 2, h, 0.58), 0.09, 0.09, UNI if debrayable else GALVA, TEINTE_B if debrayable else FIXE)
        for s in (-1, 1):
            if leger:
                f.poutre((s * l / 2, h, 0.58), (s * l / 2, -3.0, 0.4), 0.08, 0.08, GALVA, bouts=False)
            else:
                f.tube([(s * l / 2, h, 0.58), (s * l / 2, -2.5, 0.56), (s * l / 2, -3.04, 0.40), (s * l / 2, -3.08, -0.3)], ray, 6, GALVA)
                f.tube([(s * l / 2, -2.52, 0.52), (s * l / 2, -2.62, 0.0), (s * l / 2, -2.98, -0.24)], ray * 0.8, 5, GALVA, bouts=False)
    if leger:
        f.boite((0, -3.04, 0.03), (l, 0.14, 0.62), CUIR)
        f.boite((0, -2.62, 0.42), (l, 0.72, 0.1), UNI, TEINTE_B, r=rot("x", 12))
        if bulle:
            f.boite((0, -1.35, 0.42), (l + 0.1, 0.12, 1.0), UNI, TEINTE_B, r=rot("x", -25))
        return
    for i in range(places):
        x = (i - (places - 1) / 2) * 0.52
        if debrayable:  # coques rembourrées
            f.boite((x, -3.04, 0.02), (0.47, 0.13, 0.62), CUIR, ch=0.04, r=rot("x", -4))
            f.boite((x, -2.60, 0.44), (0.47, 0.74, 0.11), CUIR, ch=0.04, r=rot("x", 12), haut=0.92)
            f.boite((x, -2.58, 0.51), (0.49, 0.78, 0.05), UNI, TEINTE_B, ch=0.02, r=rot("x", 12), haut=0.9)
        else:  # lattes
            for k in range(4):
                f.boite((x, -3.02, -0.24 + k * 0.17), (0.5, 0.04, 0.13), f.ton(UNI, 0.08), TEINTE_B)
            for k in range(3):
                f.boite((x, -2.76 + k * 0.17, 0.40 + k * 0.035), (0.5, 0.13, 0.04), f.ton(UNI, 0.08), TEINTE_B)
    f.coussin((-l * 0.18, -2.97, 0.05), min(l * 0.5, 0.9), 0.5, 0.07, 2, 1)
    # garde-corps relevé, avec repose-skis
    if places > 1:
        for s in (-1, 1):
            f.tube([(s * l * 0.49, -2.25, 0.5), (s * l * 0.49, -1.75, -0.05), (s * l * 0.49, -1.5, -0.42)], 0.03, 5, UNI, TEINTE_B, bouts=False)
        f.tube([(-l * 0.49, -1.5, -0.42), (l * 0.49, -1.5, -0.42)], 0.035, 5, CUIR)
        for i in range(places // 2 + places % 2):
            x = (i - (places // 2 + places % 2 - 1) / 2) * 1.04
            f.tube([(x, -1.5, -0.42), (x, -1.1, -0.86)], 0.025, 5, GALVA, bouts=False)
            f.tube([(x - 0.34, -1.1, -0.86), (x + 0.34, -1.1, -0.86)], 0.03, 5, GALVA)
    if bulle:  # bulle ouverte, basculée au-dessus du dossier
        n = 5
        arc = [(-1.02 - 0.30 * math.cos(math.radians(a)) * 1.6 + 0.42, 0.40 - math.sin(math.radians(a)) * 0.9) for a in np.linspace(-38, 62, n)]
        fumee = mele(P["SNOW_DEEP"], P["YELLOW"], 0.35)
        for (y0, z0), (y1, z1) in zip(arc, arc[1:]):
            f.quad((-l / 2 - 0.08, y0, z0), (l / 2 + 0.08, y0, z0), (l / 2 + 0.08, y1, z1), (-l / 2 - 0.08, y1, z1), fumee, VITRE, 0.3)
        for x in (-l / 2 - 0.08, 0.0, l / 2 + 0.08):
            f.tube([(x, y, z) for y, z in arc], 0.03, 5, UNI, TEINTE_B, bouts=False)
        for s in (-1, 1):
            f.poutre((s * (l / 2 + 0.05), -1.75, 0.55), (s * (l / 2 + 0.05), arc[1][0], arc[1][1]), 0.05, 0.07, GALVA)


# ------------------------------------------------------------------ cabines

def coque(f, niveaux, coupe, vitres, n_vitres=(1, 1), bas=UNI, toit=BLANC, leger=False, montant=0.07) -> None:
    """Caisse à pans : `niveaux` [(y, demi-x, demi-z)] ; la bande `vitres` est vitrée entre montants."""
    def anneau(y, a, b):
        c = coupe * min(a, b)
        return [np.array(p, float) for p in ((a, y, -b + c), (a, y, b - c), (a - c, y, b), (-a + c, y, b), (-a, y, b - c), (-a, y, -b + c), (-a + c, y, -b), (a - c, y, -b))]
    R = [anneau(*n) for n in niveaux]
    for i in range(len(R) - 1):
        for k in range(8):
            j = (k + 1) % 8
            q = (R[i][k], R[i][j], R[i + 1][j], R[i + 1][k])
            if i != vitres:
                haut = i > vitres
                f.quad(*q, toit if haut else bas, FIXE if haut else TEINTE_B, 0.9 if haut else 0.25)
                continue
            f.quad(*q, VERRE, VITRE, 0.1)
            if leger:
                continue
            c = sum(q) / 4
            dehors = np.array((c[0], 0, c[2]))
            dehors = dehors / np.linalg.norm(dehors) * 0.018
            nb = {0: n_vitres[0], 4: n_vitres[0], 2: n_vitres[1], 6: n_vitres[1]}.get(k, 1)
            for m in range(nb + 1):  # montants
                t = m / nb
                f.poutre(q[0] + (q[1] - q[0]) * t + dehors, q[3] + (q[2] - q[3]) * t + dehors, montant, 0.05, bas, TEINTE_B, 0.1, bouts=False)
            for a, b in ((q[0], q[1]), (q[3], q[2])):
                f.poutre(a + dehors, b + dehors, montant, montant, bas, TEINTE_B, 0.3, bouts=False)
    f.face(R[0], ACIER_NOIR)
    f.face(R[-1], toit)


def suspente(f, bas, prof, leger=False) -> None:
    """Bras de cabine : pince en haut, étrier au ras du toit."""
    f.tube([(0, 0.05, 0), (0.17, 0.05, 0), (0.23, -0.12, 0), (0.23, -0.7, 0.0), (0.02, bas + 0.62, 0), (0, bas + 0.3, 0.0)], 0.07, 4 if leger else 8, GALVA, bouts=False)
    f.boite((0, bas + 0.22, 0), (0.3, 0.3, prof), ACIER, ch=0.03 if not leger else 0)
    if not leger:
        for z in (-prof * 0.42, prof * 0.42):
            f.tour((0, bas - 0.02, z), [(0.09, 0), (0.09, 0.16)], 8, GOMME)


def cabines() -> None:
    for leger in (False, True):
        m = "_m" if leger else ""
        f = forme("cabine_8" + m)  # caisse moderne à grandes vitres
        pince(f, True, leger)
        suspente(f, -1.62, 1.5, leger)
        coque(f, [(-4.05, 0.72, 0.80), (-3.86, 0.96, 1.06), (-3.20, 1.03, 1.14), (-2.08, 0.99, 1.09), (-1.78, 0.80, 0.90), (-1.68, 0.55, 0.62)], 0.42, 2, (2, 1), leger=leger)
        f.coussin((0, -1.70, 0), 1.35, 1.6, 0.2, 2 if leger else 3, 2)
        if not leger:
            f.poutre((1.05, -3.84, 0), (1.03, -2.1, 0), 0.03, 0.05, ACIER_NOIR, neige=0)  # joint des portes
            for z in (-0.52, 0.52):  # porte-skis des deux vantaux
                f.boite((1.13, -3.42, z), (0.16, 0.10, 0.62), ACIER)
                f.boite((1.11, -2.70, z), (0.09, 0.06, 0.62), ACIER)
                for k in range(3):
                    f.boite((1.19, -3.36, z - 0.2 + k * 0.2), (0.05, 0.12, 0.04), GALVA)
            f.boite((0, -3.62, -1.12), (0.9, 0.12, 0.05), BLANC)
            f.boite((0, -3.62, 1.12), (0.9, 0.12, 0.05), BLANC)
        f = forme("cabine_oeuf" + m)  # vieille cabine bulle à quatre ou six places
        pince(f, True, leger)
        suspente(f, -1.86, 0.9, leger)
        coque(f, [(-3.95, 0.42, 0.48), (-3.76, 0.72, 0.80), (-3.25, 0.90, 0.98), (-2.40, 0.86, 0.94), (-2.02, 0.58, 0.64), (-1.92, 0.3, 0.34)], 0.55, 2, (1, 1), leger=leger, montant=0.09)
        f.coussin((0, -1.98, 0), 0.9, 1.0, 0.16, 2, 2)
        if not leger:
            f.boite((0.98, -3.3, -0.35), (0.2, 0.5, 0.3), ACIER)
            f.boite((0.98, -3.3, 0.35), (0.2, 0.5, 0.3), ACIER)
        f = forme("cabine_28" + m)  # trois câbles : chariot à galets et grande caisse
        for x in (-0.42, 0.42):
            f.boite((x, 0.16, 0), (0.12, 0.34, 2.7), UNI, TEINTE_B)
            for k in range(4 if not leger else 0):
                roue(f, (x * 0.72, 0.14, (k - 1.5) * 0.66), 0.17, 0.1, 9)
        f.boite((0, 0.28, 0), (0.95, 0.22, 0.7), ACIER)
        f.tube([(0, 0.34, 0), (0.70, 0.34, 0), (0.86, 0.15, 0), (0.86, -0.72, 0), (0.55, -1.02, 0), (0, -1.10, 0)], 0.085, 4 if leger else 9, GALVA, bouts=False)
        f.boite((0, -1.16, 0), (0.34, 0.22, 2.4), ACIER)
        for z in (-0.95, 0.95):
            f.boite((0, -1.32, z), (0.5, 0.14, 0.24), GOMME)
        coque(f, [(-4.05, 1.25, 1.55), (-3.84, 1.52, 1.86), (-3.05, 1.58, 1.94), (-1.78, 1.52, 1.86), (-1.46, 1.3, 1.62), (-1.36, 0.95, 1.2)], 0.30, 2, (3, 2), leger=leger)
        f.coussin((0, -1.40, 0), 2.3, 2.9, 0.24, 3, 3)
        if not leger:
            f.poutre((1.6, -3.82, 0), (1.56, -1.8, 0), 0.04, 0.06, ACIER_NOIR, neige=0)
        for nom, a, b, vz in (("tram_petit", 1.55, 2.4, 4), ("tram_grand", 1.95, 3.5, 6)):
            f = forme(nom + m)
            for x in (-0.4, 0.4):
                f.boite((x, 0.3, 0), (0.14, 0.42, 4.2), UNI, TEINTE_B)
                for k in range(8 if not leger else 0):
                    roue(f, (x, 0.17, (k - 3.5) * 0.52), 0.18, 0.12, 9)
            f.boite((0, 0.42, 0), (1.1, 0.3, 0.9), ACIER)
            f.tube([(0, 0.58, 0), (0.86, 0.58, 0), (1.06, 0.35, 0), (1.06, -1.30, 0), (0.70, -1.75, 0), (0, -1.95, 0)], 0.13, 5 if leger else 10, GALVA, bouts=False)
            f.boite((0, -1.98, 0), (0.44, 0.44, 0.5), ACIER)
            for z in (-1, 1):  # grand étrier
                f.poutre((0, -2.0, 0), (0, -3.38, z * b * 0.62), 0.24, 0.2, GALVA)
            f.poutre((0, -2.8, -b * 0.36), (0, -2.8, b * 0.36), 0.16, 0.16, GALVA)
            coque(f, [(-6.65, a - 0.25, b - 0.3), (-6.45, a, b), (-5.45, a + 0.04, b + 0.04), (-3.85, a, b), (-3.45, a - 0.18, b - 0.22), (-3.35, a - 0.45, b - 0.55)], 0.24, 2, (vz, 2), leger=leger)
            f.coussin((0, -3.42, 0), (a - 0.4) * 2, (b - 0.5) * 2, 0.26, 3, 4)
            if not leger:
                f.boite((0, -5.95, 0), (a * 2 + 0.12, 0.16, b * 2 - 0.8), BLANC)
                for s in (-1, 1):
                    f.boite((s * (a + 0.05), -5.1, 0), (0.05, 2.6, 0.06), ACIER_NOIR)
                    for z in (-b * 0.6, b * 0.6):  # échelle de toit
                        f.boite((s * a * 0.5, -3.1, z), (0.05, 0.3, 0.05), GALVA)
                f.boite((0, -3.05, -b * 0.5), (0.7, 0.35, 0.5), ACIER, ch=0.04)
    for nom in ("perche_t", "perche_ronde"):
        f = forme(nom)
        f.boite((0, 0, 0), (0.1, 0.18, 0.2), ACIER_NOIR)
        if nom == "perche_t":  # enrouleur, suspente et archet en T
            f.tour((0.13, -0.60, 0), [(0.17, 0), (0.19, 0.03), (0.19, 0.23), (0.17, 0.26)], 14, UNI, TEINTE_B, r=rot("z", 90))
            f.tube([(0, 0.03, 0), (0.09, 0.03, 0), (0.11, -0.08, 0), (0.11, -0.38, 0), (0.0, -0.45, 0)], 0.022, 6, GALVA)
            f.poutre((0, -0.7, 0), (0, -2.7, 0), 0.02, 0.02, GOMME, bouts=False)
            f.tube([(0, -2.7, 0), (0, -3.45, 0)], 0.028, 5, GALVA)
            f.tube([(-0.55, -3.5, 0), (-0.2, -3.44, 0), (0.2, -3.44, 0), (0.55, -3.5, 0)], 0.045, 6, f.ton(BOIS))
        else:  # perche télescopique et rondelle
            f.tube([(0, 0.03, 0), (0.09, 0.03, 0), (0.11, -0.08, 0), (0.11, -0.42, 0.01), (0.02, -0.8, 0.02), (0.02, -1.5, 0.05)], 0.032, 6, UNI, TEINTE_B)
            f.tube([(0.02, -1.5, 0.05), (0.0, -3.30, -0.22), (0.0, -3.41, -0.12), (0.0, -3.40, 0.04), (0.0, -3.34, 0.13)], 0.018, 5, GALVA, neige=0.0)  # coudée : passe entre les jambes
            f.tour((0, -3.34, 0.14), [(0.03, -0.03), (0.115, -0.02), (0.115, 0.02), (0.04, 0.04)], 12, GOMME, neige=0.0, r=rot("x", -70))


# ------------------------------------------------------------------ gares

def gare_debrayable(nom, cote, z0, z1, hautr, leger=False) -> None:
    """Gare moderne carénée, posée sur deux massifs. L'origine est au centre de la poulie, au niveau du câble."""
    f = forme(nom)
    w = cote + 1.35
    coupes = [(z0, w * 0.66, 0.75, 1.25), (z0 + 1.6, w * 0.93, 0.60, 2.1), (z0 * 0.4, w, 0.55, hautr), (z1 - 3.2, w, 0.55, hautr), (z1 - 1.1, w * 0.88, 0.60, hautr - 0.4), (z1, w * 0.58, 0.75, 1.5)]
    A = []
    for z, l, yb, yt in coupes:
        d = yt - yb
        A.append([np.array(p, float) for p in ((-l * 0.94, yb, z), (l * 0.94, yb, z), (l, yb + d * 0.16, z), (l * 1.0, yb + d * 0.42, z), (l * 0.93, yb + d * 0.76, z), (l * 0.70, yt, z), (-l * 0.70, yt, z), (-l * 0.93, yb + d * 0.76, z), (-l, yb + d * 0.42, z), (-l, yb + d * 0.16, z))])
    habit = [(ACIER_NOIR, FIXE), (UNI, TEINTE_B), (UNI, TEINTE_B), (VERRE, VITRE), (UNI, TEINTE_A), (UNI, TEINTE_A), (UNI, TEINTE_A), (VERRE, VITRE), (UNI, TEINTE_B), (UNI, TEINTE_B)]
    for i in range(len(A) - 1):
        for k in range(10):
            j = (k + 1) % 10
            col, mat = habit[k]
            f.quad(A[i][k], A[i][j], A[i + 1][j], A[i + 1][k], col, mat, 0.4 if k in (4, 6) else 0.1)
        for s in (0, 1):  # montants entre vitres
            a, b = (A[i + 1][3], A[i + 1][4]) if s == 0 else (A[i + 1][8], A[i + 1][7])
            if i < len(A) - 2:
                f.poutre(a, b, 0.14, 0.08, UNI, TEINTE_A, 0.2, bouts=False)
    f.face(A[0], UNI, TEINTE_B, 0.1)
    f.face(A[-1], UNI, TEINTE_B, 0.1)
    # manteau de neige du capot, vraie tranche en bordure
    haut = [(z, l * 0.74, yt) for z, l, yb, yt in coupes[1:-1]]
    haut[0] = (haut[0][0] - 0.2, haut[0][1], haut[0][2])
    U = [-1, -0.93, -0.4, 0.1, 0.5, 0.93, 1]
    g = []
    for i, (z, l, y) in enumerate(haut):
        ep = 0.42 if 0 < i < len(haut) - 1 else 0.30
        g.append([(u * l, y - 0.03 + (0 if abs(u) == 1 else ep * f.r.uniform(0.85, 1.15)) - (0.06 if abs(u) == 1 else 0), z) for u in U])
    for a, b in zip(g, g[1:]):
        for k in range(len(U) - 1):
            f.quad(a[k], a[k + 1], b[k + 1], b[k], NEIGE_COL, NEIGE)
    for bout, dz in ((g[0], -0.12), (g[-1], 0.12)):
        for k in range(len(U) - 1):
            p, q = np.array(bout[k]), np.array(bout[k + 1])
            f.quad(p, q, (q[0], g[0][0][1] if bout is g[0] else g[-1][0][1], q[2] + dz), (p[0], g[0][0][1] if bout is g[0] else g[-1][0][1], p[2] + dz), NEIGE_COL, NEIGE)
    for z in (z0 * 0.52, 0.0):  # massifs centraux et portiques
        f.boite((0, -4.2, z), (1.0, 9.6, 1.3), BETON if z == 0 else GALVA, ch=0.1, haut=0.9)
        f.boite((0, 0.42, z), (w * 1.75, 0.33, 0.5), ACIER)
    if leger:
        f.tour((0, 0, 0), [(cote, -0.18), (cote, 0.18)], 14, UNI, TEINTE_B)
        return
    poulie(f, 0.0, cote - 0.02)
    # rail de lancement et pneus d'entraînement
    for s in (-1, 1):
        f.poutre((s * (cote - 0.12), 0.40, z0 + 0.8), (s * (cote - 0.12), 0.40, 0.4), 0.10, 0.16, GALVA, bouts=False)
        nb = int((-z0 - 1.2) / 0.5)
        for i in range(nb):
            roue(f, (s * (cote + 0.12), 0.34, z0 + 1.1 + i * 0.5), 0.2, 0.12, 9, col=GOMME)
    arc = [(math.cos(a) * (cote + 0.05), 0.40, math.sin(a) * (cote + 0.05)) for a in np.linspace(0, math.pi, 13)]
    f.tube(arc, 0.07, 5, GALVA, bouts=False)
    for a in np.linspace(0.15, math.pi - 0.15, 12):
        p = np.array((math.cos(a) * (cote + 0.35), 0.34, math.sin(a) * (cote + 0.35)))
        f.tour(p - (0, 0.02, 0), [(0.17, -0.1), (0.17, 0.1)], 8, GOMME, r=rot("z", 90) @ rot("x", 0))
    for x in (-w * 0.5, w * 0.5):  # projecteurs sous capot
        for z in (z0 * 0.6, -0.6):
            f.boite((x, 0.5, z), (0.5, 0.08, 0.22), mele(P["YELLOW"], P["PAPER"], 0.5), LAMPE)
    f.poutre((w * 0.4, hautr, z1 - 2.6), (w * 0.4, hautr + 2.2, z1 - 2.6), 0.07, 0.07, GALVA)  # anémomètre
    f.poutre((w * 0.4 - 0.4, hautr + 2.1, z1 - 2.6), (w * 0.4 + 0.4, hautr + 2.1, z1 - 2.6), 0.05, 0.05, GALVA)
    for s in (-1, 1):
        f.tour((w * 0.4 + s * 0.4, hautr + 2.1, z1 - 2.6), [(0.09, 0), (0.05, 0.14)], 6, P["VERMILION"])


def pignon(f, x, ep, z0, z1, bas, y0, y1, col, mat=FIXE) -> None:
    """Mur latéral qui monte jusque dans la pente du toit : y0 en z0, y1 en z1."""
    p = [(bas, z0), (bas, z1), (y1, z1), (y0, z0)]
    for dx in (-ep / 2, ep / 2):
        f.quad(*[(x + dx, y, z) for y, z in p], col, mat)
    for (ya, za), (yb, zb) in ((p[1], p[2]), (p[2], p[3]), (p[3], p[0])):
        f.quad((x - ep / 2, ya, za), (x + ep / 2, ya, za), (x + ep / 2, yb, zb), (x - ep / 2, yb, zb), col, mat)


def gares() -> None:
    gare_debrayable("gare_siege", 2.7, -10.0, 6.2, 3.1)
    gare_debrayable("gare_siege_m", 2.7, -10.0, 6.2, 3.1, True)
    gare_debrayable("gare_ouverte", 3.0, -10.5, 6.6, 3.4)  # gare intermédiaire de télécabine
    gare_debrayable("gare_ouverte_m", 3.0, -10.5, 6.6, 3.4, True)
    # pince fixe : poulie à l'air libre, moteur perché, contrefiches
    for leger in (False, True):
        f = forme("gare_fixe" + ("_m" if leger else ""))
        f.boite((0, -4.2, 0.0), (0.95, 9.4, 0.95), GALVA, ch=0.08 if not leger else 0)
        f.boite((0, -4.6, 0.0), (1.9, 2.2, 1.9), BETON, ch=0.08 if not leger else 0)
        for s in (-1, 1):
            f.poutre((s * 0.3, 0.3, -0.4), (s * 0.85, -8.5, -4.2), 0.30, 0.30, UNI, TEINTE_B)  # entre les deux brins, hors du demi-tour
        f.boite((0, 0.66, 0.2), (2.6, 0.24, 4.4), UNI, TEINTE_B)
        f.boite((0, 1.42, 1.0), (1.9, 1.3, 2.3), UNI, TEINTE_A, ch=0.06 if not leger else 0)
        f.poutre((0, 2.26, -0.4), (0, 2.12, 2.6), 2.5, 0.12, UNI, TEINTE_B)
        f.coussin((0, 2.22, 1.1), 2.5, 3.0, 0.34, 3, 3)
        if leger:
            f.tour((0, 0, 0), [(2.7, -0.15), (2.7, 0.15)], 14, UNI, TEINTE_B)
            continue
        poulie(f, 0.0, 2.68, rayons=8)
        for j in range(4):
            f.boite((0.97, 1.1 + j * 0.2, 1.1), (0.05, 0.1, 1.2), ACIER_NOIR)
        f.boite((0, 0.8, -1.5), (2.5, 0.05, 1.4), GALVA, neige=0.6)
        garde_corps(f, (-1.25, 0.8, -2.2), (1.25, 0.8, -2.2))
        for s in (-1, 1):
            garde_corps(f, (s * 1.25, 0.8, -2.2), (s * 1.25, 0.8, -0.2), montants=2)
        echelle(f, -5.0, 0.8, z=0.62, n=18, attache=0.2)
        f.tour((0, 0.55, 0), [(0.5, 0), (0.7, -0.3)], 10, ACIER)
        for s in (-1, 1):
            balancier(f, s * 2.7 + (0.4 if s < 0 else 0), 4, 0.23, 0.52, False)
            f.poutre((0, 0.55, -1.8), (s * 2.5, 0.0, -0.6), 0.16, 0.2, UNI, TEINTE_B)
    # télécabine : halle bois et verre ouverte sur la ligne
    for leger in (False, True):
        f = forme("gare_cabine" + ("_m" if leger else ""))
        w, a, b, sol, h = 6.8, -9.5, 8.5, -4.6, 3.0
        for s in (-1, 1):
            f.boite((s * w, sol - 1.2, (a + b) / 2), (0.5, 5.0, b - a), PIERRE, PIERRE_M)
            f.boite((s * w, sol + 1.95, (a + b) / 2), (0.3, 1.4, b - a), UNI, TEINTE_A)
            f.boite((s * w, 0.3, (a + b) / 2), (0.10, 3.8, b - a - 0.2), VERRE, VITRE)
            pignon(f, s * w, 0.36, a, b, h - 1.0, h + 0.62, h + 1.85, UNI, TEINTE_A)
            n = 7 if not leger else 3
            for i in range(n + 1):
                f.boite((s * w, -0.6, a + (b - a) * i / n), (0.44, h * 2 + 1.6, 0.30), BOIS)
        f.boite((0, -1.26, b), (w * 2, 12.16, 0.36), UNI, TEINTE_A)
        f.boite((0, h - 0.6, b + 0.02), (w * 1.5, 1.8, 0.42), VERRE, VITRE)
        f.boite((0, sol - 1.0, (a + b) / 2 + 1), (w * 2, 1.9, b - a - 2), BETON)
        f.boite((0, h - 0.15, a), (w * 2 + 0.6, 1.5, 0.5), UNI, TEINTE_B)  # bandeau d'enseigne
        p0, p1 = (0, h + 0.55, a - 2.0), (0, h + 1.9, b + 1.0)
        f.poutre(p0, p1, w * 2 + 2.6, 0.34, BOIS)
        ang = math.degrees(math.atan2(1.35, b + 3.0 - a))
        f.coussin((0, h + 1.38, (a + b) / 2 - 0.5), w * 2 + 2.6, b - a + 3.0, 0.52, 3 if leger else 7, 3 if leger else 6, r=rot("x", -ang))
        if leger:
            continue
        for i in range(7):
            f.poutre((-w - 1.0 + i * (w + 1.0) / 3, h + 0.26, a - 1.6), (-w - 1.0 + i * (w + 1.0) / 3, h + 1.5, b + 0.6), 0.2, 0.34, BOIS_NOIR)
        poulie(f, 0.0, 2.98)
        for s in (-1, 1):
            f.poutre((s * 2.9, 0.42, a), (s * 2.9, 0.42, 0), 0.14, 0.2, GALVA)
            for i in range(17):
                roue(f, (s * 3.12, 0.35, a + 0.6 + i * 0.52), 0.2, 0.12, 8)
            f.boite((s * 4.9, 1.6, a + 3.0), (0.6, 0.1, 0.3), mele(P["YELLOW"], P["PAPER"], 0.5), LAMPE)
            f.boite((s * 4.9, 1.6, a + 9.0), (0.6, 0.1, 0.3), mele(P["YELLOW"], P["PAPER"], 0.5), LAMPE)
        for z in (a + 2.5, 0.0, 5.0):
            f.boite((0, 0.72, z), (w * 1.9, 0.4, 0.4), ACIER)
            f.boite((0, sol / 2, z), (0.7, -sol + 1.2, 0.8), GALVA, ch=0.06)
        f.boite((0, sol + 0.05, a + 0.5), (1.6, 0.3, 1.6), BETON)
        for x in (-4.6, -1.6, 1.6, 4.6):  # façade arrière : portes vitrées et poteaux
            f.boite((x, sol + 1.35, b + 0.16), (2.1, 2.5, 0.12), VERRE, VITRE)
            f.boite((x, sol + 1.35, b + 0.24), (0.10, 2.5, 0.08), UNI, TEINTE_B)
            for dx in (-1.12, 1.12):
                f.boite((x + dx, sol + 1.35, b + 0.22), (0.16, 2.7, 0.16), UNI, TEINTE_B)
        f.boite((0, sol + 2.95, b + 0.9), (12.4, 0.16, 1.7), BOIS)
        f.coussin((0, sol + 3.02, b + 0.9), 12.4, 1.7, 0.3, 7, 2)
    # téléphérique : quai de béton, tour de bois, deux portes hautes
    for leger in (False, True):
        f = forme("gare_tram" + ("_m" if leger else ""))
        w, a, b = 9.2, -5.5, 12.0
        for s in (-1, 1):
            f.boite((s * w, -7.0, (a + b) / 2), (0.9, 10.1, b - a - 0.1), BETON)
            pignon(f, s * w, 0.7, a, b, -2.1, 5.35, 6.4, UNI, TEINTE_A)
            for i in range(5 if not leger else 0):
                f.boite((s * (w + 0.1), -0.2, a + 2.2 + i * 3.2), (0.7, 2.8, 1.9), VERRE, VITRE)
                f.boite((s * (w + 0.3), -1.7, a + 2.2 + i * 3.2), (0.5, 0.16, 2.3), BOIS_NOIR)
        f.boite((0, -4.0, a + 2.5), (1.5, 18.0, 5.0), BETON, ch=0.12 if not leger else 0)
        f.boite((0, -2.8, b), (w * 2 + 0.96, 18.4, 0.8), UNI, TEINTE_A)
        f.boite((0, -9.4, (a + b) / 2 + 2.45), (w * 2, 5.4, b - a - 5), BETON)
        f.boite((0, 4.0, a), (w * 2 + 1.0, 2.7, 0.8), UNI, TEINTE_B)
        f.poutre((0, 5.3, a - 2.8), (0, 6.6, b + 1.2), w * 2 + 3.2, 0.44, BOIS)
        f.coussin((0, 6.1, (a + b) / 2 - 0.8), w * 2 + 3.2, b - a + 4.0, 0.62, 3 if leger else 7, 3 if leger else 6, r=rot("x", -math.degrees(math.atan2(1.3, b - a + 4))))
        if leger:
            continue
        for x in (-6.6, -2.2, 2.2, 6.6):  # façade arrière
            f.boite((x, 0.6, b + 0.42), (2.9, 4.2, 0.1), VERRE, VITRE)
            f.boite((x, 0.6, b + 0.5), (0.14, 4.2, 0.1), BOIS_NOIR)
            f.boite((x, 1.3, b + 0.5), (2.9, 0.14, 0.1), BOIS_NOIR)
            f.boite((x, -1.62, b + 0.55), (3.3, 0.22, 0.5), BOIS_NOIR)
            f.boite((x, 2.85, b + 0.5), (3.2, 0.24, 0.3), BOIS_NOIR)
        f.boite((0, -5.3, b + 0.45), (5.0, 2.9, 0.14), VERRE, VITRE)
        for x in (-2.6, -1.3, 0.0, 1.3, 2.6):
            f.boite((x, -5.3, b + 0.55), (0.16, 3.0, 0.16), UNI, TEINTE_B)
        f.boite((0, -3.55, b + 1.5), (7.6, 0.24, 2.6), UNI, TEINTE_B)
        f.coussin((0, -3.45, b + 1.5), 7.6, 2.6, 0.4, 5, 2)
        for s in (-1, 1):
            for x in (s * 5 - 0.4, s * 5 + 0.4):
                f.poutre((x, -0.02, a - 0.6), (x, 0.7, b - 0.5), 0.22, 0.3, ACIER)
            f.boite((s * 8.1, -7.2, a + 5.0), (1.5, 0.5, 9.0), GALVA)
            garde_corps(f, (s * 7.4, -6.95, a + 0.6), (s * 7.4, -6.95, a + 4.0), 1.1)
            f.boite((s * 5.0, 2.4, a + 1.2), (1.2, 0.14, 0.4), mele(P["YELLOW"], P["PAPER"], 0.5), LAMPE)
            for i in range(4):
                f.poutre((s * (2.2 + i * 2.2), 4.9, a - 2.4), (s * (2.2 + i * 2.2), 5.5, b * 0.4), 0.26, 0.4, BOIS_NOIR)
    # téléski : potence motrice et retour
    f = forme("gare_teleski")
    f.boite((0, -2.6, 0), (0.5, 7.0, 0.5), UNI, TEINTE_B, ch=0.05)
    f.boite((0, -5.25, 0), (1.5, 1.8, 1.5), BETON, ch=0.08)
    poulie(f, 0.0, 1.28, 18, 5)
    f.boite((0, 0.62, 0.1), (1.0, 0.7, 1.7), UNI, TEINTE_A, ch=0.06)
    f.coussin((0, 0.95, 0.1), 1.1, 1.8, 0.26, 2, 2)
    f.poutre((0, 0.2, -0.2), (0, -5.6, -3.0), 0.22, 0.22, UNI, TEINTE_B)
    f.boite((0, -5.35, -2.6), (0.9, 1.8, 1.1), BETON, ch=0.06)
    echelle(f, -4.4, 0.4, z=0.42, n=14, attache=0.2)
    f.boite((0.40, -2.6, 0), (0.35, 0.6, 0.4), ACIER, ch=0.03)
    f = forme("retour_teleski")
    f.boite((0, -2.6, 0), (0.36, 6.0, 0.36), UNI, TEINTE_B, ch=0.04)
    f.boite((0, -5.25, 0), (1.4, 1.7, 1.4), BETON, ch=0.08)
    f.boite((0, -5.35, -2.3), (0.9, 1.8, 1.1), BETON, ch=0.06)
    f.poutre((0, -5.6, -2.6), (0, -0.3, -0.1), 0.18, 0.18, GALVA)
    f.boite((0, 0.22, 0), (0.6, 0.3, 0.6), UNI, TEINTE_B, ch=0.04)
    poulie(f, 0.0, 1.28, 18, 5)
    f.coussin((0, 0.36, 0), 0.7, 0.7, 0.16, 2, 1)
    # funiculaire : portail de pierre et quai couvert
    f = forme("gare_funi")
    for s in (-1, 1):
        f.boite((s * 3.4, 1.0, 1.0), (0.9, 6.0, 12.0), PIERRE, PIERRE_M)
        f.boite((s * 3.45, 4.7, 1.0), (0.7, 1.6, 12.0), VERRE, VITRE)
        for i in range(6):
            f.boite((s * 3.45, 4.7, -4.6 + i * 2.24), (0.8, 1.58, 0.24), BOIS_NOIR)
    f.boite((0, 2.0, 7.0), (7.4, 8.0, 0.6), PIERRE, PIERRE_M)
    f.boite((0, 5.4, -5.1), (8.4, 1.1, 0.5), UNI, TEINTE_B)
    for s in (-1, 1):
        f.poutre((0, 8.0, 1.0), (s * 5.0, 5.5, 1.0), 14.6, 0.26, BOIS)
        f.coussin((s * 2.55, 6.92, 1.0), 5.5, 14.6, 0.5, 3, 7, r=rot("z", -s * 26.6))
        for z in (-4.95, 6.9):
            f.tri((0, 7.8, z), (s * 3.6, 5.9, z), (0, 5.9, z), UNI, TEINTE_A)
    f.boite((2.2, -0.2, 1.0), (1.8, 1.4, 11.5), BETON)
    for x in (-1.0, 1.0):  # façade arrière : entrée des voyageurs, marquise et vitrage
        f.boite((x, 1.2, 7.32), (1.7, 2.5, 0.12), VERRE, VITRE)
        f.boite((x, 1.2, 7.4), (0.1, 2.5, 0.08), UNI, TEINTE_B)
        for y in (0.0, 2.45):
            f.boite((x, y, 7.4), (1.9, 0.14, 0.12), UNI, TEINTE_B)
    for x in (-1.98, 0.0, 1.98):
        f.boite((x, 1.2, 7.4), (0.16, 2.6, 0.16), UNI, TEINTE_B)
    f.boite((0, -1.2, 8.0), (4.8, 2.3, 1.6), PIERRE, PIERRE_M)
    f.boite((0, 2.95, 8.1), (5.2, 0.2, 1.7), BOIS_NOIR)
    f.coussin((0, 3.04, 8.1), 5.2, 1.7, 0.3, 5, 2)
    for x in (-2.4, 2.4):
        f.poutre((x, 1.9, 7.3), (x, 2.9, 8.7), 0.14, 0.14, BOIS_NOIR)
    f.boite((0, 4.4, 7.32), (3.4, 1.3, 0.12), VERRE, VITRE)
    for x in (-1.7, -0.57, 0.57, 1.7):
        f.boite((x, 4.4, 7.4), (0.14, 1.5, 0.14), BOIS_NOIR)
    for y in (3.7, 5.1):
        f.boite((0, y, 7.4), (3.7, 0.16, 0.2), BOIS_NOIR)
    f = forme("wagon")
    coque(f, [(0.55, 1.1, 5.6), (0.8, 1.3, 6.0), (1.75, 1.36, 6.15), (2.9, 1.3, 6.0), (3.3, 1.1, 5.7), (3.4, 0.8, 5.2)], 0.3, 2, (9, 2))
    f.coussin((0, 3.35, 0), 1.9, 10.8, 0.24, 2, 6)
    f.boite((0, 0.4, 0), (1.7, 0.5, 9.6), ACIER_NOIR)
    f.boite((0, 1.42, 0), (2.8, 0.14, 11.6), BLANC)
    for z in (-3.6, -2.8, 2.8, 3.6):
        for x in (-0.6, 0.6):
            roue(f, (x, 0.34, z), 0.32, 0.14, 10, col=ACIER)
    f = forme("portail")  # bouche de tunnel au ras de la voie, sous une butte qui redescend vers -z
    n = 13
    arc = [(2.3, -1.0)] + [(math.cos(a) * 2.3, 2.0 + math.sin(a) * 2.3) for a in np.linspace(0, math.pi, n)] + [(-2.3, -1.0)]
    bord = [(4.6, -5.0), (4.6, 2.6), (4.55, 3.9), (4.3, 4.9), (3.4, 5.5), (2.2, 5.75), (1.0, 5.8), (0.0, 5.8)]
    bord += [(-x, y) for x, y in bord[-2::-1]]
    fil = [(0.0, 1.0, 0.0), (-0.9, 1.0, 0.0), (-3.6, 0.99, 0.10), (-7.0, 0.92, 0.42), (-10.5, 0.8, 0.78), (-14.0, 0.62, 1.25)]
    coupe = [[(x * l, y if y < 0 else y * (1 - k), z) for x, y in bord] for z, l, k in fil]
    for i in range(len(arc) - 1):
        (x0, y0), (x1, y1), (u0, v0), (u1, v1) = arc[i], arc[i + 1], bord[i], bord[i + 1]
        f.quad((x0, y0, 0), (x1, y1, 0), (u1, v1, 0), (u0, v0, 0), PIERRE, PIERRE_M)
        f.quad((x0, y0, 0), (x1, y1, 0), (x1, y1, -3), (x0, y0, -3), fonce(PIERRE, 0.5), PIERRE_M, 0)
        for m, (a, b) in enumerate(zip(coupe, coupe[1:])):
            f.quad(a[i], a[i + 1], b[i + 1], b[i], PIERRE if m == 0 else NEIGE_COL, PIERRE_M if m == 0 else NEIGE)
    f.boite((0, 1.6, -0.6), (4.7, 5.4, 0.1), (0.02, 0.02, 0.02), neige=0)  # près du seuil : la pente ne remplit pas la bouche
    f.boite((0, 5.95, -0.3), (7.0, 0.35, 0.9), PIERRE)
    f.coussin((0, 6.1, -0.35), 7.0, 1.1, 0.4, 6, 2)
    f = forme("panneau_gare")  # panneau de départ : le nom est écrit par le jeu
    for x in (-2.32, 2.32):
        f.poutre((x, -4.0, 0.0), (x, 3.75, 0.0), 0.2, 0.2, BOIS_NOIR)
    f.boite((0, 3.0, 0), (4.5, 1.1, 0.12), UNI, TEINTE_B, ch=0.03)
    f.boite((0, 2.28, 0), (4.5, 0.12, 0.16), BLANC)
    f.boite((0, 3.66, 0.02), (5.2, 0.14, 0.5), BOIS_NOIR)
    f.coussin((0, 3.72, 0.02), 5.2, 0.52, 0.24, 6, 2)
    # --- abords : cabane du conducteur, portillons
    f = forme("cabane")
    f.boite((0, 0.1, 0), (2.9, 1.6, 2.9), PIERRE, PIERRE_M, haut=0.96)
    f.boite((0, 1.75, 0), (2.6, 2.1, 2.6), UNI, TEINTE_A)
    for s in (-1, 1):
        pignon(f, s * 1.225, 0.12, -1.3, 1.3, 2.7, 3.08, 3.3, UNI, TEINTE_A)
        f.boite((0, 2.98 if s < 0 else 3.05, s * 1.225), (2.6, 0.5, 0.12), UNI, TEINTE_A)
    for r in (0, 90, 270):
        q = rot("y", r)
        f.boite(q @ np.array((0, 1.95, -1.31)), (1.75, 1.0, 0.05), VERRE, VITRE, r=q)
        for x in (-0.9, 0.0, 0.9):
            f.boite(q @ np.array((x, 1.95, -1.34)), (0.10, 1.12, 0.09), BLANC, r=q)
        for y in (1.41, 2.49):
            f.boite(q @ np.array((0, y, -1.35)), (1.95, 0.12, 0.14), BLANC, r=q)
    f.boite((0.5, 1.4, 1.32), (0.85, 1.95, 0.08), UNI, TEINTE_B)
    f.poutre((0, 3.05, -1.9), (0, 3.35, 1.8), 3.7, 0.16, BOIS_NOIR)
    f.coussin((0, 3.27, -0.05), 3.7, 3.7, 0.42, 4, 4, r=rot("x", -4.6))
    f.tour((-0.8, 3.2, 0.7), [(0.11, 0), (0.11, 0.95), (0.17, 1.0), (0.02, 1.16)], 7, ACIER_NOIR)
    f.boite((1.36, 2.55, 0.6), (0.1, 0.24, 0.2), mele(P["YELLOW"], P["PAPER"], 0.35), LAMPE)
    f = forme("portillons")
    for i in range(5):
        x = (i - 2) * 1.35
        f.boite((x, 0.30, 0), (0.16, 1.8, 0.55), UNI, TEINTE_B, ch=0.04)
        f.boite((x, 1.22, 0), (0.2, 0.08, 0.6), ACIER_NOIR)
        f.coussin((x, 1.25, 0), 0.2, 0.55, 0.09, 1, 2)
        if i < 4:
            f.tube([(x + 0.08, 0.95, 0.1), (x + 0.62, 0.93, 0.46)], 0.028, 5, GALVA)
            f.tube([(x + 1.27, 0.95, 0.1), (x + 0.73, 0.93, 0.46)], 0.028, 5, GALVA)
    for s in (-1, 1):  # filets de la file d'attente
        for k in range(4):
            z = 0.9 + k * 1.7
            f.poutre((s * 2.7, -0.8, z), (s * 2.7, 1.05, z), 0.06, 0.06, P["YELLOW"])
            if k:
                for y in (0.45, 0.95):
                    f.poutre((s * 2.7, y, z - 1.7), (s * 2.7, y, z), 0.025, 0.04, P["VERMILION"], neige=0.2, bouts=False)
    # --- tapis roulant : un tronçon, x = largeur, ancre z -0.5..0.5
    f = forme("tapis", (1, 1, 5))
    f.poutre((0, 0, -0.5, 0, 0.10, 0), (0, 0, 0.5, 0, 0.10, 0), 0.72, 0.12, GOMME, neige=0.0, bouts=False)
    for i in range(10):
        f.boite((0, 0, -0.45 + i * 0.1, 0, 0.17, 0), (0.68, 0.025, 0.05), CUIR, neige=0)
    for s in (-1, 1):
        f.poutre((0, 0, -0.5, s * 0.55, 0.06, 0), (0, 0, 0.5, s * 0.55, 0.06, 0), 0.34, 0.34, UNI, TEINTE_B, 0.7, bouts=False)
        f.poutre((0, 0, -0.5, s * 0.70, -0.1, 0), (0, 0, 0.5, s * 0.70, -0.1, 0), 0.12, 0.7, GALVA, bouts=False)
    f = forme("tapis_bout")
    f.boite((0, -0.20, 0), (1.7, 1.1, 1.3), UNI, TEINTE_B, ch=0.1)
    f.boite((0, 0.36, 0), (0.8, 0.05, 1.32), GOMME)
    f.boite((0.95, 0.30, 0.2), (0.3, 1.9, 0.3), ACIER, ch=0.03)
    f.tour((0.95, 1.25, 0.2), [(0.09, 0), (0.09, 0.08), (0.02, 0.12)], 8, P["VERMILION"])
    # --- fil neige : câble bas à poignées
    f = forme("poignee")
    f.tube([(0, 0, 0), (0, -0.12, 0.1), (0, -0.1, 0.42)], 0.02, 5, GOMME)
    # poulie debout du fil neige ; origine sur le brin bas (0,85 m du sol), la ligne part vers -z
    f = forme("fil_bout")
    q = rot("z", 90)
    f.tour((0.05, 0.5, 0), [(0.40, 0), (0.50, 0.0), (0.46, 0.05), (0.50, 0.10), (0.40, 0.10)], 20, UNI, TEINTE_B, r=q, bouts=False)
    for i in range(5):
        a = 2 * math.pi * i / 5
        f.poutre((0, 0.5, 0), (0, 0.5 + math.cos(a) * 0.42, math.sin(a) * 0.42), 0.06, 0.05, UNI, TEINTE_B, bouts=False)
    f.tour((0.16, 0.5, 0), [(0.07, 0), (0.07, 0.32)], 10, ACIER_NOIR, r=q)
    for s in (-1, 1):
        f.poutre((s * 0.14, 0.62, 0), (s * 0.14, -1.5, 0.30), 0.09, 0.12, GALVA)
        f.poutre((s * 0.14, 0.30, 0.1), (s * 0.14, -1.5, 1.25), 0.07, 0.09, GALVA)
    f.boite((0, 0.02, 0.92), (0.62, 0.72, 0.62), UNI, TEINTE_B, ch=0.05)  # moteur caréné
    f.boite((0, -0.62, 0.80), (0.9, 1.0, 1.0), BETON, ch=0.06)
    f.coussin((0, 0.37, 0.92), 0.60, 0.58, 0.12, 2, 2)
    f = forme("fil_appui")  # petit poteau à deux galets, décalé hors du passage
    f.tube([(0.55, -1.5, 0), (0.55, 1.25, 0)], 0.055, 8, GALVA)
    for y in (0.0, 1.0):
        f.poutre((0.55, y - 0.10, 0), (0.0, y - 0.10, 0), 0.06, 0.06, UNI, TEINTE_B)
        roue(f, (0, y - 0.10, 0), 0.085, 0.07, 10)
    # --- voie ferrée : tronçon étirable, ancre z -0.5..0.5
    for leger in (False, True):
        f = forme("voie" + ("_m" if leger else ""), (1, 1, 5))
        for s in (-1, 1):
            f.poutre((0, 0, -0.5, s * 0.5, 0.17, 0), (0, 0, 0.5, s * 0.5, 0.17, 0), 0.08, 0.14, ACIER_NOIR, neige=0.1, bouts=False)
        if leger:
            continue
        f.poutre((0, 0, -0.5, 0, 0.16, 0), (0, 0, 0.5, 0, 0.16, 0), 0.12, 0.10, ACIER, neige=0.1, bouts=False)
        for i in range(6):
            f.boite((0, 0, -0.5 + (i + 0.5) / 6, 0, 0.05, 0), (1.9, 0.14, 0.24), f.ton(BOIS_NOIR, 0.15), neige=0.7)
    f = forme("viaduc", (1, 6, 5))  # pile et tablier là où la voie quitte le sol ; ancre y 0 = sol, 1 = rail
    f.poutre((0, 0, -0.5, 0, -0.32, 0), (0, 0, 0.5, 0, -0.32, 0), 2.4, 0.5, PIERRE, PIERRE_M, bouts=False)
    f = forme("pile", (1, 6, 1))
    f.quad(*[(0, y, 0, sx * 1.1, -0.4 if y else -1.5, -0.7) for sx, y in ((-1, 0), (1, 0), (1, 1), (-1, 1))], PIERRE, PIERRE_M)
    f.quad(*[(0, y, 0, sx * 1.1, -0.4 if y else -1.5, 0.7) for sx, y in ((-1, 0), (1, 0), (1, 1), (-1, 1))], PIERRE, PIERRE_M)
    for s in (-1, 1):
        f.quad(*[(0, y, 0, s * 1.1, -0.4 if y else -1.5, sz * 0.7) for sz, y in ((-1, 0), (1, 0), (1, 1), (-1, 1))], PIERRE, PIERRE_M)


futs()
massif("socle", BETON, FIXE, 0.10)
massif("soubassement", PIERRE, PIERRE_M, 0.05)
tetes()
for places in (1, 2, 3, 4, 6, 8):
    for leger in (False, True):
        siege(places, places >= 6, leger=leger)
        if places in (3, 4):
            siege(places, True, leger=leger)
        if places in (2, 4, 6, 8):
            siege(places, True, True, leger)
cabines()
gares()
# deux perches n'ont pas besoin de version lointaine
physique(formes)
ecrire("remontees/modules.glb", formes)
lisser(SORTIE / "remontees/modules.glb")
