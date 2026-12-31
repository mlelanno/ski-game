"""Ajoute au vestiaire des coloris propres au jeu (marqués « jeu ») : la pièce garde sa vraie forme et sa vraie fiche,
seule la couleur est imaginée. Les dessus de skis sont dérivés des décors existants par rotation de teinte.
Usage : python outils/coloris_jeu.py (relançable sans effet de bord)."""
import colorsys
import json
from pathlib import Path

import numpy as np
from PIL import Image

JEU = Path(__file__).resolve().parent.parent / "game"
CATALOGUE = JEU / "data" / "materiel.json"
DECORS = JEU / "assets" / "models" / "skieur" / "decors"

NUIT, ROUGE, SAPIN, JAUNE, CIEL, ECRU, PRUNE, NOIR, ROUILLE = (
    "#22315a", "#c8322b", "#2c5a46", "#e8b52a", "#5fa8d3", "#e6dfd0", "#6a3a5e", "#202226", "#b5562c")

TISSUS = {
    "rossignol_hero_4ws": [("nuit", "Bleu nuit", [NUIT, "#eceef0", JAUNE]), ("sapin", "Vert sapin", [SAPIN, "#eceef0", NOIR])],
    "norrona_lofoten": [("sapin", "Vert sapin", [SAPIN, SAPIN, "#121316"]), ("prune", "Prune", [PRUNE, PRUNE, "#121316"])],
    "arcteryx_sabre": [("rouille", "Rouille", [ROUILLE, ROUILLE, "#7a3a1e"]), ("ciel", "Bleu ciel", [CIEL, CIEL, "#3b7ba3"])],
    "picture_object_gris": [("sable", "Sable et sapin", [SAPIN, ECRU, ROUILLE]), ("jaune", "Nuit et jaune", [NUIT, JAUNE, ECRU])],
    "dynafit_radical_3l_vert": [("ciel", "Bleu ciel", [CIEL, "#191a1d", "#101113"]), ("rouge", "Rouge", [ROUGE, "#191a1d", "#101113"])],
    "arcteryx_sabre_pant_noir": [("ecru", "Écru", [ECRU, "#c9c0ad"]), ("nuit", "Bleu nuit", [NUIT, "#182444"])],
    "norrona_lofoten_pant": [("rouille", "Rouille", [ROUILLE, "#7d3a1c"])],
    "picture_object_pant_tabac": [("sapin", "Vert sapin", [SAPIN, "#1e4133"]), ("noir", "Noir", [NOIR, "#17181b"])],
    "dynafit_radical_3l_pant_noir": [("gris", "Gris clair", ["#a9aeb5", "#7c828a"])],
    "rossignol_hero_course_pant": [("blanc", "Blanc", ["#e9ebee", NUIT])],
    "salomon_spro_supra": [("noir", "Noir", [NOIR, "#2c2e33", "#a98a4c"])],
    "tecnica_cochise_130": [("sapin", "Vert sapin", [SAPIN, "#34373a", "#1b1c1e"])],
    "lange_shadow_130": [("blanc", "Blanc", ["#e6e7e8", "#c5c8cc", ROUGE])],
    "reusch_warrior_gs": [("nuit", "Bleu nuit", [NUIT, "#e9ebee", "#17181a"])],
    "mammut_pro_35": [("rouge", "Rouge", [ROUGE, "#1d1e21"])],
}
# rotation de teinte en degrés
PLANCHES = {
    "rossignol_hero_st": [("bleu", "Bleu", 215), ("violet", "Violet", 285)],
    "atomic_redster_g9": [("bleu", "Bleu", 220)],
    "faction_studio_1": [("lagon", "Lagon", 200), ("foret", "Forêt", 140)],
    "blackcrows_camox_freebird": [("ciel", "Bleu ciel", 200), ("jaune", "Jaune", 48)],
    "nordica_enforcer_94": [("cuivre", "Cuivre", 200)],
    "k2_reckoner_102": [("nuit", "Nuit", 110), ("braise", "Braise", 250)],
    "burton_custom": [("peche", "Pêche", 200)],
    "jones_mountain_twin": [("glacier", "Glacier", 200)],
    "libtech_skate_banana": [("sorbet", "Sorbet", 130)],
    "nitro_team": [("soleil", "Soleil", 220)],
}


def tourner(hexa, degres):
    r, v, b = (int(hexa[i:i + 2], 16) / 255 for i in (1, 3, 5))
    t, s, l = colorsys.rgb_to_hsv(r, v, b)
    return "#%02x%02x%02x" % tuple(round(c * 255) for c in colorsys.hsv_to_rgb((t + degres / 360) % 1, s, l))


def teindre(source, cible, degres):
    im = Image.open(source)
    alpha = im.getchannel("A") if "A" in im.getbands() else None
    h = np.array(im.convert("RGB").convert("HSV"))
    h[..., 0] = (h[..., 0].astype(int) + round(degres * 256 / 360)) % 256
    out = Image.fromarray(h, "HSV").convert("RGB")
    if alpha:
        out.putalpha(alpha)
    out.save(cible, optimize=True)


def poser(a, neufs):
    liste = [c for c in a.get("coloris", []) if not c.get("jeu")]
    if not liste:
        liste = [{"id": "origine", "nom": "D'origine", "couleurs": a["couleurs"]}]
    a["coloris"] = liste + neufs


lignes = CATALOGUE.read_text(encoding="utf-8").split("\n")
for n, ligne in enumerate(lignes):
    if not ligne.startswith("\t{\"id\""):
        continue
    fin = "," if ligne.endswith(",") else ""
    a = json.loads(ligne.rstrip(","))
    if a["id"] in TISSUS:
        poser(a, [{"id": i, "nom": nom, "couleurs": c, "jeu": True} for i, nom, c in TISSUS[a["id"]]])
    elif a["id"] in PLANCHES:
        neufs = []
        for i, nom, deg in PLANCHES[a["id"]]:
            decor = "%s_%s" % (a["id"], i)
            teindre(DECORS / (a["id"] + ".png"), DECORS / (decor + ".png"), deg)
            neufs.append({"id": i, "nom": nom, "couleurs": [tourner(c, deg) for c in a["couleurs"]], "decor": decor, "jeu": True})
        poser(a, neufs)
    else:
        continue
    lignes[n] = "\t" + json.dumps(a, ensure_ascii=False) + fin
CATALOGUE.write_text("\n".join(lignes), encoding="utf-8", newline="\n")
