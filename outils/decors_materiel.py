"""Dessus des skis et des planches, et planche des noms de marques.

    venv\\Scripts\\python.exe outils/decors_materiel.py

Dessins refaits par nous d'après photos publiques (sources : game/data/materiel.json) ; noms en lettres
Sofia Sans (OFL), aucun logo. Image : x = de la spatule au talon, y = d'un chant à l'autre.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

JEU = Path(__file__).resolve().parents[1] / "game"
OUT = JEU / "assets" / "models" / "skieur" / "decors"
L, H = 2048, 160                       # H couvre 150 mm sur un ski, 320 mm sur une planche
NOMS = ["ROSSIGNOL", "NORRØNA", "ARC'TERYX", "PICTURE", "DYNAFIT", "SMITH", "ATOMIC", "OAKLEY", "SALOMON", "TECNICA", "deuter", "LEKI", "LOOK", "BLACK DIAMOND", "BURTON", "JONES"]


def police(taille, graisse="Black", nom="SofiaSans"):
    f = ImageFont.truetype(str(JEU / "fonts" / f"{nom}.ttf"), taille)
    f.set_variation_by_name(graisse + (" Italic" if "Italic" in nom else ""))
    return f


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bruit(x, y, graine, octaves=4):
    """Bruit de valeur lissé, en couches."""
    g = np.random.default_rng(graine).random((64, 64))
    s = np.zeros_like(x)
    for o in range(octaves):
        u, v = x * 2 ** o + 7.3 * o, y * 2 ** o + 3.1 * o
        i, j = np.floor(u).astype(int), np.floor(v).astype(int)
        a, b = lisse(0, 1, u - i), lisse(0, 1, v - j)
        q = lambda k, l: g[(j + l) % 64, (i + k) % 64]
        s += ((q(0, 0) * (1 - a) + q(1, 0) * a) * (1 - b) + (q(0, 1) * (1 - a) + q(1, 1) * a) * b) / 2 ** (o + 1)
    return s


class Dessus:
    def __init__(self, fond, h=H, demi=.075, longueur=1.78):
        self.h, self.demi = h, demi
        self.a = np.ones((h, L, 3)) * rgb(fond)
        self.x, self.y = np.meshgrid((np.arange(L) + .5) / L, ((np.arange(h) + .5) / h - .5) * 2 * demi)   # part de longueur, mètres
        self.z = self.x * longueur
        self.lg = longueur

    def teinte(self, masque, c):
        m = np.clip(masque, 0, 1)[..., None]
        self.a = self.a * (1 - m) + (rgb(c) if isinstance(c, str) else c) * m

    def bande(self, x0, x1, y0=-1, y1=1, flou=.0006):
        d = np.minimum(np.minimum(self.x - x0, x1 - self.x) * self.lg, np.minimum(self.y - y0, y1 - self.y))
        return lisse(-flou, flou, d)

    def texte(self, mot, x0, x1, c, y=0.0, haut=.05, sens=0, **p):
        """Mot étiré entre x0 et x1 ; `haut` en mètres ; `sens` 90 : lettres debout, empilées le long du ski."""
        f = police(200, **p)
        if sens:
            pas = (x1 - x0) / len(mot)
            for i, l in enumerate(mot):
                self.pose(self.lettres(l, f).transpose(Image.Transpose.ROTATE_90), x0 + i * pas + pas * .1, x0 + (i + 1) * pas - pas * .1, y, haut, c)
        else:
            self.pose(self.lettres(mot, f), x0, x1, y, haut, c)

    @staticmethod
    def lettres(mot, f):
        b = f.getbbox(mot)
        im = Image.new("L", (b[2] - b[0] + 4, b[3] - b[1] + 4))
        ImageDraw.Draw(im).text((2 - b[0], 2 - b[1]), mot, 255, font=f)
        return im

    def pose(self, im, x0, x1, y, haut, c):
        w, h = max(int((x1 - x0) * L), 1), max(int(haut / (2 * self.demi) * self.h), 1)
        m = np.asarray(im.resize((w, h), Image.LANCZOS), float) / 255
        i, j = int(x0 * L), int((y / (2 * self.demi) + .5) * self.h - h / 2)
        p = np.zeros((self.h, L))
        p[j:j + h, i:i + w] = m
        self.teinte(p, c)

    def eclats(self, x0, x1, couleurs, n, graine, taille=.05):
        """Camouflage anguleux : triangles étirés vers l'arrière."""
        r = np.random.default_rng(graine)
        im = Image.fromarray(self.a.astype("uint8")).resize((L * 2, self.h * 2))
        d = ImageDraw.Draw(im)
        for i in range(n):
            cx, cy, t = r.uniform(x0, x1) * L * 2, r.uniform(0, self.h * 2), taille * r.uniform(.4, 1.2) / self.lg * L * 2
            d.polygon([(cx - t, cy), (cx + t * r.uniform(.3, 1), cy - self.h * r.uniform(.1, .7)), (cx + t * r.uniform(.2, .9), cy + self.h * r.uniform(.1, .7))], fill=couleurs[i % len(couleurs)])
        self.a = np.asarray(im.resize((L, self.h), Image.LANCZOS), float)

    def sort(self, nom):
        Image.fromarray(np.clip(self.a, 0, 255).astype("uint8")).save(OUT / f"{nom}.png", optimize=True)


def rossignol():
    d = Dessus("#d5202a", longueur=1.72)
    d.teinte(d.bande(.40, 1), "#141518")
    d.eclats(.34, .46, ["#141518", "#d5202a"], 26, 3, .05)
    d.eclats(.44, .74, ["#1f3a2c", "#24262b", "#7d1a20", "#101114"], 90, 5, .06)
    d.eclats(.80, .985, ["#d5202a", "#8e1a21", "#141518"], 46, 8, .045)
    for x in (.415, .445, .775):
        d.teinte(d.bande(x, x + .016, .012, .030), "#35e07c")
    d.teinte(d.bande(0, .012), "#b9bdc2")
    d.teinte(d.bande(.075, .355, -.0335, -.0305) + d.bande(.075, .355, .0305, .0335), "#141518")
    d.texte("ROSSIGNOL", .11, .335, "#141518", haut=.034)
    d.texte("HERO ELITE ST Ti", .80, .93, "#f1f1ee", haut=.015, graisse="Bold")
    d.sort("rossignol_hero_st")


def redster():
    d = Dessus("#e8232e", longueur=1.76)
    d.teinte(lisse(.45, .95, d.x), "#d01358")
    d.teinte(lisse(.985, 1, d.x), "#2a0d18")
    d.teinte(d.bande(.17, .47, -.0125, .0125), "#15161a")
    for i in range(9):
        d.teinte(d.bande(.185 + i * .0235, .204 + i * .0235, -.0080, .0080), "#d9d8cf")
    d.teinte(d.bande(.47, .62, -.024, .024), "#15161a")
    d.texte("ATOMIC", .075, .150, "#15161a", haut=.026)
    d.texte("REDSTER G9", .67, .80, "#15161a", haut=.022)
    d.texte("REVOSHOCK S", .83, .91, "#f4e9ea", haut=.011, graisse="Bold")
    d.sort("atomic_redster_g9")


def qst():
    d = Dessus("#282b2d", longueur=1.80)
    # Ondes concentriques, comme des lignes de niveau : anneaux larges au centre, biais aux bouts
    n = bruit(d.z * 4, d.y * 14 + 5, 11, 3)
    r = np.sqrt(((d.z - .93) * .62) ** 2 + (d.y * 1.9) ** 2)
    f = r * 13 + n * 2.6
    lar = .20 + .10 * np.sin(d.z * 9)
    trait = lisse(lar + .05, lar - .05, np.abs((f % 1) - .5)) * lisse(.03, .10, d.x) * lisse(.97, .90, d.x)
    pointille = .82 + .18 * (np.sin(d.z * 900) * np.sin(d.y * 900) > 0)
    d.teinte(trait * pointille, "#8fae9f")
    d.teinte(np.maximum(d.bande(.085, .235, -.021, .021, .012), d.bande(.80, .945, -.021, .021, .012)), "#282b2d")
    d.texte("SALOMON", .10, .22, "#d9305a", haut=.022, graisse="ExtraBold")
    d.texte("QST 100", .82, .925, "#d9305a", haut=.022, graisse="Black", nom="SofiaSans-Italic")
    d.sort("salomon_qst_100")


def studio():
    d = Dessus("#c93a78", longueur=1.78)
    n = bruit(d.z * 2.6, d.y * 9 + 3, 21, 4)
    t = d.x + (n - .47) * .55
    for x0, x1, c in ((.16, .30, "#ef6a4b"), (.34, .48, "#e9a23a"), (.52, .66, "#c98a4e"), (.68, .82, "#7a56a6"), (.84, .93, "#26262b")):
        d.teinte(lisse(x0, x1, t), c)
    f = bruit(d.z * 2.0 + 9, d.y * 7, 33, 2) * 9
    d.teinte(lisse(.10, .02, np.abs((f % 1) - .5)) * .75, "#241d2c")
    d.teinte(lisse(.42, .75, bruit(d.z * 5, d.y * 26, 44, 4)) * .22, "#fff0dc")
    d.texte("FACTION", .085, .215, "#f8f6f0", haut=.030)
    d.texte("STUDIO 1", .845, .93, "#f8f6f0", haut=.018, graisse="Bold")
    d.sort("faction_studio_1")


def arv():
    d = Dessus("#17181b", longueur=1.79)
    d.teinte(lisse(.55, .60, bruit(d.z * 3, d.y * 12, 50, 3)) * .30, "#26282d")
    d.texte("ARMADA", .10, .285, "#ecece8", haut=.026, sens=90)
    d.texte("ARV 100", .80, .885, "#ecece8", haut=.034, nom="SofiaSansExtraCondensed")
    for i in range(7):
        d.teinte(d.bande(.893 + i * .006, .896 + i * .006, -.012 + .002 * i, .012 - .002 * i), "#8b8f95")
    d.sort("armada_arv_100")


def blacklight():
    d = Dessus("#1b1d20", longueur=1.72)
    trame = .5 + .5 * np.sign(np.sin((d.z + d.y) * 1100) * np.sin((d.z - d.y) * 1100))
    d.teinte(trame * .10, "#5a6068")
    d.teinte(lisse(.150, .146, d.x + d.y * .5) + lisse(.892, .896, d.x - d.y * .5), "#aecdd7")
    for y in (-.030, .030):
        d.teinte(d.bande(.17, .88, y - .0009, y + .0009), "#8db4c4")
    d.texte("DYNAFIT", .165, .345, "#5fa3c4", haut=.032, nom="SofiaSans-Italic")
    d.texte("BLACKLIGHT", .745, .865, "#aecdd7", haut=.017, graisse="Bold")
    d.texte("88", .905, .945, "#ef6a2a", haut=.034)
    d.sort("dynafit_blacklight_88")


def camox():
    d = Dessus("#e3252b", longueur=1.78)
    d.teinte(lisse(.3, .9, d.x) * .22, "#8f1219")
    chev = d.x - np.abs(d.y) * .55
    d.teinte(lisse(.862, .866, chev), "#17171a")
    for i in range(3):
        d.teinte(lisse(.0016, .0008, np.abs(chev - .836 - i * .010)), "#17171a")
    d.texte("BLACK", .085, .150, "#17171a", y=-.015, haut=.022)
    d.texte("CROWS", .085, .150, "#17171a", y=.015, haut=.022)
    d.texte("CAMOX FREEBIRD", .885, .965, "#e3252b", haut=.013, graisse="Bold")
    d.sort("blackcrows_camox_freebird")


def custom():
    d = Dessus("#e9eceb", 320, .16, 1.58)
    for x, c, c2 in ((.33, "#4fd0b4", "#e9eceb"), (.67, "#d684e2", "#f1e6f2")):
        z = (x - .5) * 1.58 + .79
        dist = np.hypot(np.maximum(np.abs(d.z - z) - .125, 0), d.y)
        d.teinte(np.exp(-((dist - .045) / .022) ** 2), c)
        d.teinte(lisse(.034, .026, dist), c2)
        d.teinte(lisse(.0065, .0050, dist), "#17181b")
    d.texte("BURTON", .455, .493, "#2a2b2e", y=0, haut=.009, graisse="Bold")
    d.texte("CUSTOM", .507, .545, "#2a2b2e", y=0, haut=.009, graisse="Bold")
    d.sort("burton_custom")


def jones():
    d = Dessus("#16181c", 320, .16, 1.57)
    # Bande centrale : strates de montagnes superposées, du bleu nuit au rouge
    dans = d.bande(.09, .93, -.043, .043, .001)
    img = np.ones_like(d.a) * rgb("#1b2b3c")
    for i, c in enumerate(["#54586e", "#8a4650", "#c4503f", "#5d2630", "#8d9290", "#2d6a6c", "#1a3f49", "#3f8c86", "#b9724a", "#6b2f2c", "#c8472e"]):
        x0 = .11 + i * .075
        crete = x0 + .045 * (bruit(d.y * 22 + i * 9, d.y * 0 + i, 60 + i, 5) - .5) * 2
        m = lisse(-.0008, .0008, d.x - crete)[..., None]
        grain = (.72 + .55 * bruit(d.z * 30, d.y * 30, 80 + i, 4))[..., None]
        img = img * (1 - m) + rgb(c) * grain * m
    d.teinte(dans, img)
    d.texte("JONES", .035, .080, "#e8e8e4", haut=.050, graisse="Bold")
    d.texte("MOUNTAIN TWIN", .80, .90, "#9a9da2", y=.062, haut=.012, graisse="Bold")
    d.sort("jones_mountain_twin")


def marques():
    im = Image.new("L", (1024, 64 * len(NOMS)))
    for i, mot in enumerate(NOMS):
        f = police(58, "ExtraBold")
        t = Dessus.lettres(mot, f)
        k = 46 / t.height
        t = t.resize((min(int(t.width * k), 1000), 46), Image.LANCZOS)
        im.paste(t, (512 - t.width // 2, 64 * i + 9))
    im.save(OUT / "marques.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for f in (rossignol, redster, qst, studio, arv, blacklight, camox, custom, jones, marques):
        f()
