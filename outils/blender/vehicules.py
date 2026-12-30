"""Voitures, navettes et mâts d'éclairage : silhouettes modelées d'après les cotes publiées, sans logo.

blender --background --factory-startup --python outils/blender/vehicules.py

Repère : y = 0 à la surface de la route, avant vers +z. Teinte B : peinture (gamme de game/world/trafic.gd).
Cotes (m) et sources : famille « voiture » de game/data/materiel.json.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from atelier import *  # noqa: E402,F403
from moulage import ACIER_M, GALVA_M, GOMME_M, PEINT_M, Forme, clair, de, ecrire, fonce, mele  # noqa: E402

UNI = (1, 1, 1)
NOIR = de(mele(P["INK"], (0, 0, 0), 0.35), GOMME_M)
SOMBRE = de(mele(P["INK"], (0, 0, 0), 0.15), PEINT_M)
JANTE = de(mele(P["STEEL"], P["PAPER"], 0.35), ACIER_M)
FOND_JANTE = de(mele(P["INK"], P["STEEL"], 0.15), GOMME_M)
BLANC, ROUGE, JAUNE = P["PAPER"], P["VERMILION"], P["YELLOW"]
GALVA = de(mele(P["STEEL"], P["PAPER"], 0.38), GALVA_M)
formes: list[Forme] = []


def anneau(z, w, bas, haut, galbe=0.05):
    """Tranche de caisse : flancs galbés, bas de caisse rentré, épaule adoucie."""
    d = haut - bas
    droite = [(0.90 * w, bas), (0.985 * w, bas + 0.16 * d), (w, bas + 0.48 * d), (0.985 * w, bas + 0.78 * d), (0.94 * w, haut - 0.035), (0.86 * w, haut)]
    return [pt((x, y, z)) for x, y in droite] + [pt((-x, y, z)) for x, y in reversed(droite)]


def roue(f, x, z, r, larg, avant):
    """Les sommets sont ancrés au centre de l'essieu et leur matière porte 64 (roue) et 128 (braque) : voir objets.gdshader."""
    s = 1 if x > 0 else -1
    q = rot("z", -90 * s)
    debut = len(f.tris)

    def a(dx, dy=0.0, dz=0.0):          # dx : retrait depuis le flanc extérieur
        return pt((x - s * larg / 2, r, z), (s * (larg / 2 - dx), dy, dz))
    f.tour(a(larg), [(r * 0.9, 0), (r, 0.03), (r, larg - 0.02), (r * 0.92, larg)], 20, NOIR, neige=0, r=q)
    f.tour(a(0.004), [(r * 0.70, 0), (r * 0.70, 0.008)], 20, FOND_JANTE, neige=0, r=q)
    f.tour(a(0.002), [(r * 0.72, 0), (r * 0.72, 0.012), (r * 0.64, 0.016), (r * 0.62, 0.004)], 20, JANTE, neige=0, r=q, bouts=False)
    f.tour(a(0.002), [(r * 0.17, 0), (r * 0.15, 0.024)], 12, JANTE, neige=0, r=q)
    for i in range(5):
        t = rot("x", 72 * i)
        f.boite(a(-0.008, *(t @ (0, r * 0.39, 0))[1:]), (0.016, r * 0.52, r * 0.15), JANTE, neige=0, r=t)
    for i in range(debut, len(f.tris)):
        t = f.tris[i]
        f.tris[i] = (*t[:4], t[4] + (192 if avant else 64), *t[5:])


def voiture(nom, L, W, H, emp, avant, r, capot, ceinture, vitres, coffre=None, garde=0.2, toit=0.80, plat=0.10, benne=None, deux_tons=False, barres=False):
    """vitres : z du pied de pare-brise, du haut de pare-brise, du haut et du pied de lunette (mesurés depuis l'avant)."""
    f = Forme(nom)
    formes.append(f)
    w, av = W / 2, L / 2
    a, b, c, d = (av - v for v in vitres)
    coffre = coffre or ceinture
    zs = [(av, 0.86, garde + 0.06, capot - 0.16), (av - 0.05, 0.93, garde, capot - 0.09), (av - 0.22, 0.985, garde - 0.02, capot - 0.035), (av - 0.55, 1.0, garde - 0.02, capot),
          (a + 0.02, 1.0, garde - 0.02, capot + (ceinture - capot) * 0.75), (a - 0.12, 1.0, garde - 0.02, ceinture), (d + 0.05, 1.0, garde - 0.02, ceinture)]
    if d - 0.12 > -av + 0.3:
        zs.append((d - 0.08, 1.0, garde - 0.02, coffre))
    zs += [(-av + 0.22, 0.985, garde, coffre), (-av + 0.05, 0.94, garde + 0.03, coffre - 0.05), (-av, 0.88, garde + 0.09, coffre - 0.14)]
    f.peau([anneau(z, w * k, y0, y1) for z, k, y0, y1 in zs], UNI, TEINTE_B, 0.35)
    # habitacle : verre teinté, montants et pavillon peints
    lb, lt = w * 0.90, w * toit
    ht = H - 0.05
    base = [(lb, ceinture - 0.03, a), (lb, ceinture - 0.03, d), (-lb, ceinture - 0.03, d), (-lb, ceinture - 0.03, a)]
    haut = [(lt, ht, b), (lt, ht, c), (-lt, ht, c), (-lt, ht, b)]
    f.peau([[pt(p) for p in base], [pt(p) for p in haut]], VERRE, VITRE, 0.0, bouts=False)
    pave = SOMBRE if deux_tons else UNI
    mat = PEINT_M if deux_tons else TEINTE_B
    for s in (1, -1):
        def cote(z):
            """Point du flanc vitré à la hauteur du toit et à la ceinture."""
            return (s * lb * 1.005, ceinture - 0.02, z), (s * lt * 1.01, ht, z)
        f.poutre(cote(a)[0], (s * lt, ht, b), 0.07, 0.06, pave, mat, 0.0)
        f.poutre(cote(d)[0], (s * lt, ht, c), 0.12, 0.08, pave, mat, 0.0)
        n = 3 if d < a - 2.6 else 2
        for i in range(1, n):
            z = a + (d - a) * i / n if n == 3 else (a + d) / 2 - 0.05
            z1 = min(max(z, c + 0.05), b - 0.05)
            f.poutre((s * lb * 1.005, ceinture - 0.02, z), (s * lt * 1.01, ht, z1), 0.05, 0.08, SOMBRE, FIXE, 0.0)
        # rétroviseur, poignées, jonc de bas de caisse
        f.boite((s * (w + 0.07), ceinture + 0.05, a - 0.22), (0.17, 0.12, 0.09), SOMBRE, neige=0)
        for i in (0.42, 0.72):
            f.boite((s * w * 0.995, ceinture - 0.13, a + (d - a) * i), (0.03, 0.03, 0.17), SOMBRE, neige=0)
        for i in range(1, 3):       # joints de portes
            z = a - 0.05 + (d - a) * i * 0.44
            if z > -av + emp * 0.28:
                f.boite((s * w * 0.99, (garde + ceinture) / 2 + 0.04, z), (0.026, ceinture - garde - 0.24, 0.012), SOMBRE, neige=0, ch=0)
        f.boite((s * w * 0.965, garde + 0.07, av - avant - emp / 2), (0.08, 0.13, emp - 2.3 * r), NOIR, neige=0)
        # passages de roue et roues
        for z in (av - avant, av - avant - emp):
            f.tour((s * (w * 0.995 - 0.10), r * 1.02, z), [(r * 1.17, 0), (r * 1.17, 0.105), (r * 1.10, 0.115)], 22, NOIR, neige=0, r=rot("z", -90 * s))
            roue(f, s * (w * 0.995 + 0.022), z, r, 0.2, z > av - avant - 0.1)
        # feux
        f.boite((s * w * 0.68, capot - 0.23, av - 0.045), (w * 0.44, 0.13, 0.11), clair(JAUNE, 0.8), LAMPE, 0)
        f.boite((s * w * 0.80, coffre - 0.22, -av + 0.045), (w * 0.24, 0.19 if H < 1.75 else 0.32, 0.12), fonce(ROUGE, 0.1), LAMPE, 0)
    ep = 0.09
    f.boite((0, ht + 0.005, (b + c) / 2), (lt * 2.06, ep, b - c + 0.10), pave, mat, 0.9, ch=0.035)
    if barres:
        for s in (1, -1):
            f.poutre((s * lt * 0.9, H + 0.03, b - 0.25), (s * lt * 0.9, H + 0.03, c + 0.2), 0.035, 0.035, SOMBRE)
    # calandre, bas de pare-chocs, plaques
    f.boite((0, capot - 0.24, av - 0.012), (w * 0.86, 0.12, 0.06), SOMBRE, neige=0)
    f.boite((0, garde + 0.13, av - 0.03), (W * 0.80, 0.16, 0.10), NOIR, neige=0)
    f.boite((0, garde + 0.17, -av + 0.03), (W * 0.80, 0.18, 0.10), NOIR, neige=0)
    f.boite((0, garde + 0.24, av + 0.022), (0.46, 0.10, 0.02), BLANC, PEINT_M, 0, ch=0)
    f.boite((0, min(coffre - 0.25, 0.85), -av - 0.004), (0.46, 0.10, 0.02), BLANC, PEINT_M, 0, ch=0)
    if benne:                      # plateau : creux sombre plein de neige, ridelles
        z0, z1 = d - 0.16, -av + 0.10
        f.boite((0, coffre + 0.012, (z0 + z1) / 2), (W * 0.76, 0.05, z0 - z1), NEIGE_COL, NEIGE)
        for s in (1, -1):
            f.poutre((s * w * 0.88, coffre + 0.03, z0), (s * w * 0.88, coffre + 0.03, z1), 0.10, 0.12, UNI, TEINTE_B)
        f.boite((0, coffre + 0.03, z1 + 0.01), (W * 0.86, 0.12, 0.09), UNI, TEINTE_B)
    return f


def cube(nom, L, W, H, emp, avant, r, ceinture, garde=0.25, portes=2):
    """Caisse droite : véhicules électriques de Zermatt, minibus."""
    f = voiture(nom, L, W, H, emp, avant, r, ceinture * 0.98, ceinture, (0.10, 0.34, L - 0.12, L - 0.04), garde=garde, toit=0.955)
    w = W / 2
    for i in range(1, portes + 2):                              # montants de baies
        z = L / 2 - 0.35 - (L - 0.55) * i / (portes + 2)
        for s in (1, -1):
            f.boite((s * w * 0.93, (ceinture + H) / 2 - 0.03, z), (0.07, H - ceinture - 0.06, 0.13), UNI, TEINTE_B, 0)
    return f


voiture("clio", 4.116, 1.768, 1.451, 2.591, 0.859, 0.325, 0.90, 0.97, (1.08, 1.95, 3.45, 3.98), toit=0.70)
voiture("p208", 4.055, 1.745, 1.430, 2.540, 0.825, 0.325, 0.91, 0.97, (1.12, 1.92, 3.40, 3.95), toit=0.70)
voiture("duster", 4.343, 1.813, 1.656, 2.657, 0.858, 0.355, 1.06, 1.10, (1.12, 1.85, 3.75, 4.20), garde=0.27, toit=0.74, barres=True)
voiture("logan", 4.396, 1.784, 1.501, 2.649, 0.819, 0.325, 0.92, 0.98, (1.10, 1.98, 3.25, 3.85), coffre=1.02, toit=0.71)
voiture("nbox", 3.395, 1.475, 1.790, 2.520, 0.445, 0.29, 0.98, 1.00, (0.55, 1.05, 3.24, 3.35), garde=0.2, toit=0.86)
voiture("jimny", 3.395, 1.475, 1.725, 2.250, 0.545, 0.345, 1.06, 1.08, (1.12, 1.38, 3.20, 3.32), garde=0.3, toit=0.86, deux_tons=True)
voiture("hiace", 4.695, 1.695, 1.980, 2.570, 1.050, 0.33, 1.05, 1.12, (0.22, 0.95, 4.52, 4.64), garde=0.24, toit=0.84)
voiture("forester", 4.656, 1.829, 1.730, 2.670, 0.95, 0.36, 1.03, 1.08, (1.25, 2.00, 4.05, 4.50), garde=0.27, toit=0.76, barres=True)
voiture("f150", 5.893, 2.029, 1.958, 3.693, 0.950, 0.41, 1.22, 1.27, (1.62, 2.30, 3.75, 3.98), coffre=1.27, garde=0.36, toit=0.78, benne=True)
voiture("4runner", 4.950, 1.979, 1.844, 2.850, 0.95, 0.40, 1.16, 1.20, (1.42, 2.05, 4.42, 4.80), garde=0.32, toit=0.80, barres=True)
cube("stimbo", 4.0, 1.4, 2.0, 2.3, 0.75, 0.27, 0.95)
cube("ebus", 6.6, 2.15, 2.60, 3.7, 1.15, 0.36, 1.15, garde=0.3, portes=4)

f = Forme("projecteur")            # mât de piste éclairée, deux projecteurs vers +z
formes.append(f)
f.tube([(0, -1.5, 0), (0, 0.6, 0), (0, 9.2, 0)], [0.13, 0.12, 0.07], 10, GALVA, neige=0.15)
f.poutre((-0.62, 9.1, 0), (0.62, 9.1, 0), 0.08, 0.08, GALVA)
for s in (-1, 1):
    q = rot("x", 26)
    f.boite((s * 0.42, 9.02, 0.14), (0.46, 0.34, 0.16), SOMBRE, r=q)
    f.boite(tuple(np.array((s * 0.42, 9.02, 0.14)) + q @ np.array((0, 0, 0.085))), (0.38, 0.27, 0.02), clair(JAUNE, 0.85), LAMPE, 0, r=q, ch=0)

ecrire("vehicules/modules.glb", formes)
