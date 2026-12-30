"""Textures de la végétation : rameaux dessinés aiguille par aiguille, écorces et roches réunies en couches.

python outils/blender/rameaux.py <dossier des sources ambientCG>
Écrit dans game/assets/models/nature : rameaux_{teinte,relief}.png et matieres_{teinte,relief}.jpg.
Teinte : la couleur du sommet la multiplie par deux. Relief : normale (x, y), puis translucidité (rameaux) ou rugosité (matières).
Les sources sont CC0, voir docs/credits/v3_forets.md. Blender lit ici les cases des rameaux (RECTS) et les couches (COUCHES).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "game/assets/models/nature"
SIZE = 2048
# x, y (depuis le haut), largeur, hauteur. Palmes : racine à gauche. Touffes : racine en bas au milieu.
CASES = {
    "epicea_a": (0, 0, 1024, 512), "epicea_b": (1024, 0, 1024, 512),
    "sapin": (0, 512, 1024, 512), "pin_a": (1024, 512, 512, 512), "pin_b": (1536, 512, 512, 512),
    "meleze": (0, 1024, 1024, 512), "ramille": (1024, 1024, 1024, 512),
    "genevrier": (0, 1536, 512, 512), "rhodo": (512, 1536, 512, 512), "herbe": (1024, 1536, 512, 512), "sasa": (1536, 1536, 512, 512),
}
RECTS = {k: (x / SIZE, 1 - (y + h) / SIZE, (x + w) / SIZE, 1 - y / SIZE) for k, (x, y, w, h) in CASES.items()}  # u0, v0, u1, v1
COUCHES = {"ecorce": 0, "vieille": 1, "hetre": 2, "bouleau": 3, "schiste": 4, "gneiss": 5, "calcaire": 6, "andesite": 7, "grauwacke": 8}
SOURCES = {"ecorce": "Bark014", "vieille": "Bark001", "hetre": "Bark006", "schiste": "Rock028", "gneiss": "Rock032",
           "calcaire": "Rock042L", "andesite": "Rock050", "grauwacke": "Rock062"}
SS = 3   # suréchantillonnage du dessin


class Dessin:
    """Une case : la même géométrie tracée en couleur et en relief."""

    def __init__(self, name: str, seed: int) -> None:
        from PIL import Image, ImageDraw
        self.w, self.h = CASES[name][2:]
        self.g = np.random.default_rng(seed)
        self.im = [Image.new("RGBA", (self.w * SS, self.h * SS), (0, 0, 0, 0)) for _ in range(2)]
        self.dr = [ImageDraw.Draw(i) for i in self.im]

    def line(self, pts, col, width: float, bump: float = 0.6, thin: float = 0.5) -> None:
        """Trait en pixels finaux ; la normale s'écarte du trait d'un côté ou de l'autre."""
        p = [(float(x) * SS, float(y) * SS) for x, y in pts]
        dx, dy = p[-1][0] - p[0][0], p[-1][1] - p[0][1]
        n = math.hypot(dx, dy) + 1e-6
        s = self.g.uniform(-1, 1) * bump
        k = tuple(int(np.clip(c, 0, 1) * 255) for c in col) + (255,)
        r = (int(127.5 + 127 * -dy / n * s), int(127.5 + 127 * -dx / n * s), int(thin * 255), 255)
        w = max(int(round(width * SS)), 1)
        self.dr[0].line(p, k, w, joint="curve")
        self.dr[1].line(p, r, w, joint="curve")

    def leaf(self, base, tip, half: float, col, edge=None, thin: float = 0.6) -> None:
        """Feuille en amande, chaque moitié penchée de son côté."""
        a, b = np.array(base, float), np.array(tip, float)
        d = b - a
        n = np.array([-d[1], d[0]]) / (np.hypot(*d) + 1e-6)
        s = np.linspace(0, 1, 9)
        prof = np.sin(np.pi * s ** 0.8) * half
        for sg in (-1, 1):
            side = [a + d * t + n * sg * w for t, w in zip(s, prof)]
            poly = [tuple(q * SS) for q in side] + [tuple(b * SS), tuple(a * SS)]
            c = np.clip(np.array(col) * (1.08 if sg > 0 else 0.88), 0, 1)
            self.dr[0].polygon(poly, tuple(int(v * 255) for v in c) + (255,))
            self.dr[1].polygon(poly, (int(127.5 + 80 * n[0] * sg), int(127.5 - 80 * n[1] * sg), int(thin * 255), 255))
            if edge is not None:
                self.dr[0].line([tuple(q * SS) for q in side], tuple(int(v * 255) for v in edge) + (255,), 2 * SS)
        self.dr[0].line([tuple(a * SS), tuple(b * SS)], tuple(int(np.clip(v, 0, 1) * 160) for v in col) + (255,), SS)

    def done(self):
        """Réduction en alpha prémultiplié : pas de liseré."""
        out = []
        for im in self.im:
            a = np.asarray(im, np.float32) / 255
            a = np.concatenate([a[..., :3] * a[..., 3:], a[..., 3:]], -1)
            a = a.reshape(self.h, SS, self.w, SS, 4).mean((1, 3))
            a[..., :3] /= np.maximum(a[..., 3:], 1e-4)
            out.append(a)
        return out


def hexa(c: str) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def curve(p, a: float, length: float, bend: float, n: int = 8):
    """Chemin qui tourne doucement. Angle en radians, y vers le bas."""
    pts = [np.array(p, float)]
    for _ in range(n):
        a += bend / n
        pts.append(pts[-1] + np.array([math.cos(a), math.sin(a)]) * length / n)
    return pts


def at(pts, t: float):
    k = min(max(t, 0), 0.9999) * (len(pts) - 1)
    i = int(k)
    d = pts[i + 1] - pts[i]
    return pts[i] + d * (k - i), math.atan2(d[1], d[0])


def needles(c: Dessin, pts, ln: float, step: float, col, angle: float, width: float) -> None:
    length = sum(float(np.hypot(*(b - a))) for a, b in zip(pts, pts[1:]))
    n = max(int(length / step), 3)
    for i in range(n):
        t = (i + c.g.random()) / n
        q, a = at(pts, t)
        for sg in (-1, 1):
            b = a + sg * angle * c.g.uniform(0.55, 1.2)
            e = q + np.array([math.cos(b), math.sin(b)]) * ln * c.g.uniform(0.7, 1.15) * (1 - 0.35 * t)
            c.line([q, e], col * c.g.uniform(0.75, 1.3) * np.array([c.g.uniform(0.92, 1.1), 1, c.g.uniform(0.85, 1.08)]), width, 0.7, 0.75)


def palme(name: str, seed: int, dark, lit, wood, ln: float, angle: float, spread: float, droopy: float, gap: float, needle_a: float):
    """Branche d'épicéa ou de sapin : axe, rameaux alternes, ramules, puis aiguilles sur chacun."""
    c = Dessin(name, seed)
    g, w, h = c.g, c.w, c.h
    axis = curve((2, h / 2), g.uniform(-0.03, 0.03), w * 0.94, g.uniform(-0.06, 0.06), 12)
    twigs = [(axis, 1.0, 1.0)]
    n = int(w / gap)
    for i in range(n):
        t = 0.04 + 0.95 * (i + g.uniform(-0.3, 0.3)) / n
        q, a = at(axis, t)
        prof = min(1, 0.45 + t * 2.2) * (1 - t) ** 0.75 + 0.06
        for sg in (-1, 1):
            if g.random() < 0.10:
                continue
            reach = h * 0.5 * spread * prof * g.uniform(0.72, 1.12)
            side = curve(q, a + sg * angle * g.uniform(0.8, 1.15), reach, -sg * droopy * g.uniform(0.4, 1.4), 7)
            subs = int(reach / (gap * 0.95))
            for k in range(subs):
                s = 0.18 + 0.78 * (k + g.uniform(0, 1)) / subs
                q2, a2 = at(side, s)
                sub = reach * 0.30 * (1.15 - s) * g.uniform(0.6, 1.3)
                if sub > 8:
                    twigs.append((curve(q2, a2 + (1 if k % 2 else -1) * angle * 0.8, sub, 0, 3), g.uniform(0.2, 0.8), 0.8))
            twigs.append((side, g.uniform(0.35, 1.0), 1.0))
    for pts, tone, k in twigs:  # dessous sombre
        needles(c, pts, ln * k, 5.0, dark * (0.45 + 0.3 * tone), needle_a, 2.2)
    for pts, tone, k in twigs:
        c.line(pts, wood * g.uniform(0.8, 1.2), 4.5 if pts is axis else 2.0, 0.9, 0.1)
    for i in g.permutation(len(twigs)):
        pts, tone, k = twigs[i]
        needles(c, pts, ln * k, 3.6, dark * (1 - tone) + lit * tone, needle_a, 1.5)
        q, a = at(pts, 1.0)  # pousse claire au bout
        needles(c, [q - np.array([math.cos(a), math.sin(a)]) * ln, q], ln * 0.8, 2.4, lit * 1.15, needle_a * 0.7, 1.4)
    return c.done()


def pin(name: str, seed: int, dark, lit, wood):
    """Touffe de pin : rameaux courts, chacun fini par un goupillon de longues aiguilles."""
    c = Dessin(name, seed)
    g, w, h = c.g, c.w, c.h
    heads = []
    for i in range(15):
        a = -math.pi / 2 + (i / 14 - 0.5) * 2.9 + g.uniform(-0.12, 0.12)
        r = h * g.uniform(0.22, 0.62) * (1.0 - 0.28 * abs(i / 14 - 0.5) * 2)
        heads.append(curve((w / 2, h * 0.93), a, r, g.uniform(-0.3, 0.3), 6))
    for pts in heads:
        c.line(pts, wood * g.uniform(0.8, 1.2), 5, 0.9, 0.1)
    for dim, size, wd in ((0.45, 1.0, 2.6), (0.9, 1.0, 1.9), (1.25, 0.85, 1.5)):
        for pts in heads:
            for k in range(3):
                q, a = at(pts, 1.0 - 0.20 * k)
                m = 46
                for j in range(m):
                    b = a + (j / (m - 1) - 0.5) * (3.6 - 0.5 * k) + g.uniform(-0.1, 0.1)
                    t = g.random()
                    e = q + np.array([math.cos(b), math.sin(b)]) * 66 * size * g.uniform(0.7, 1.1)
                    c.line([q, (q + e) / 2 + g.normal(0, 1.5, 2), e], (dark * (1 - t) + lit * t) * dim, wd, 0.8, 0.7)
    return c.done()


def nu(name: str, seed: int, wood, tip, angle: float, fill: float):
    """Rameau de mélèze en hiver : pousses grêles à petits bourrelets."""
    c = Dessin(name, seed)
    g, w, h = c.g, c.w, c.h

    def fit(q):
        """Le contour s'effile vers la pointe, à l'intérieur de la case."""
        x = min(q[0], w - 10)
        s = min(max(x / w, 0), 1)
        room = h * 0.47 * min(1, 0.40 + 3.0 * s) * (1 - s) ** 0.65 + 6
        d = (q[1] - h / 2) / room
        return np.array([x, h / 2 + room * d / (1 + abs(d) ** 3) ** (1 / 3)])

    def grow(p, a, length, width, depth):
        pts = [fit(q) for q in curve(p, a, length, g.uniform(-0.35, 0.35), 8)]
        s = min(depth / 3, 1)
        c.line(pts, (wood * (1 - s) + tip * s) * g.uniform(0.85, 1.15), width, 0.9, 0.15)
        for _ in range(int(length / 11)):
            q, b = at(pts, g.random())
            e = q + np.array([math.cos(b + 1.57), math.sin(b + 1.57)]) * g.choice([-1, 1]) * (width * 0.5 + 2.5)
            c.line([q, e], tip * g.uniform(0.9, 1.25), 3.4, 0.6, 0.2)
        if depth >= 2 or length < 26:
            return
        n = max(int(length / (46 - 8 * depth) * fill), 2)
        for i in range(n):
            t = 0.10 + 0.88 * (i + g.random()) / n
            q, b = at(pts, t)
            room = max(w * 0.98 - q[0], 0) * 1.3
            grow(q, b + (1 if i % 2 else -1) * angle * g.uniform(0.6, 1.25),
                 min(length * (0.46 - 0.24 * t) * g.uniform(0.55, 1.2), room), max(width * 0.55, 1.5), depth + 1)

    grow((2, h / 2), 0.0, w * 0.93, 7.5, 0)
    return c.done()


def fourche(seed: int):
    """Ramille de feuillu : le bois se divise de fourche en fourche, contour ouvert et irrégulier, bourgeons effilés."""
    c = Dessin("ramille", seed)
    g, w, h = c.g, c.w, c.h
    wood, tip = hexa("6b5d52"), hexa("907a68")

    def grow(p, a, length, width, depth):
        s = depth / 6
        pts = curve(p, a, length, g.uniform(-0.45, 0.45) - a * 0.25, 7)
        pts = [np.array([min(q[0], w - 14), h / 2 + h * 0.48 * math.tanh((q[1] - h / 2) / (h * 0.48))]) for q in pts]
        c.line(pts, (wood * (1 - s) + tip * s) * g.uniform(0.82, 1.15), width, 0.9, 0.12)
        for _ in range(2):   # bourgeons
            q, b = at(pts, g.uniform(0.3, 1.0))
            b += g.choice([-1, 1]) * 0.5
            c.line([q, q + np.array([math.cos(b), math.sin(b)]) * 9], tip * 0.85, 3.2, 0.6, 0.2)
        if depth >= 6:
            return
        q, b = at(pts, 1.0)
        lead = g.choice([-1, 1])
        grow(q, b + lead * g.uniform(0.02, 0.22), length * g.uniform(0.80, 0.98), max(width * 0.78, 1.7), depth + 1)
        grow(q, b - lead * g.uniform(0.35, 0.75), length * g.uniform(0.62, 0.92), max(width * 0.62, 1.6), depth + 1)
        if g.random() < 0.65:   # pousse de côté
            q, b = at(pts, g.uniform(0.35, 0.75))
            grow(q, b + lead * g.uniform(0.45, 0.95), length * g.uniform(0.45, 0.75), max(width * 0.5, 1.5), depth + 2 if depth < 5 else 6)

    grow((2, h / 2), 0.0, w * 0.185, 8.5, 0)
    return c.done()


def genevrier(seed: int):
    c = Dessin("genevrier", seed)
    g, w, h = c.g, c.w, c.h
    dark, lit = hexa("2f4a3c"), hexa("7e9a80")
    tw = []
    for i in range(17):
        a = -math.pi / 2 + (i / 16 - 0.5) * 2.0
        main = curve((w / 2 + g.uniform(-30, 30), h - 4), a, h * g.uniform(0.6, 0.93) * (1 - 0.3 * abs(i / 8 - 1)), g.uniform(-0.3, 0.3))
        tw.append(main)
        for k in range(7):
            q, b = at(main, 0.25 + 0.1 * k)
            tw.append(curve(q, b + (1 if k % 2 else -1) * 0.6, 70 * g.uniform(0.6, 1.2), 0, 4))
    for d in (0.5, 1.0):
        for p in tw:
            t = g.random()
            needles(c, p, 15, 4.0, (dark * (1 - t) + lit * t) * d, 0.8, 1.8)
    return c.done()


def rhodo(seed: int):
    c = Dessin("rhodo", seed)
    g, w, h = c.g, c.w, c.h
    dark, lit, rust = hexa("35442b"), hexa("6d7f45"), hexa("8a5a3a")
    stems = [curve((w / 2 + g.uniform(-20, 20), h - 4), -math.pi / 2 + a, h * r, 0, 5) for a, r in zip(np.linspace(-1.0, 1.0, 11), g.uniform(0.35, 0.82, 11))]
    for p in stems:
        c.line(p, hexa("6b4d3a"), 4, 0.8, 0.1)
    for d in (0.55, 0.85, 1.1):
        for p in stems:
            for _ in range(9):
                q, _a = at(p, g.uniform(0.35, 1.0))
                a = g.uniform(0, math.tau)
                t = g.random()
                col = (rust if g.random() < 0.14 else dark * (1 - t) + lit * t) * d
                ln = g.uniform(38, 62)
                c.leaf(q, q + np.array([math.cos(a), math.sin(a) * 0.8 - 0.25]) * ln, ln * 0.20, col, None, 0.35)
    return c.done()


def herbe(seed: int):
    c = Dessin("herbe", seed)
    g, w, h = c.g, c.w, c.h
    for d in (0.6, 0.85, 1.05):
        for _ in range(60):
            t = g.random()
            col = (hexa("93754a") * (1 - t) + hexa("d8c491") * t) * d
            a = -math.pi / 2 + g.normal(0, 0.28)
            c.line(curve((w / 2 + g.normal(0, 26), h - 2), a, h * g.uniform(0.45, 1.0), g.normal(0, 0.9), 10), col, g.uniform(2.0, 4.0), 0.8, 0.7)
    return c.done()


def sasa(seed: int):
    c = Dessin("sasa", seed)
    g, w, h = c.g, c.w, c.h
    for i in range(6):
        p = curve((w / 2 + g.uniform(-60, 60), h - 2), -math.pi / 2 + (i / 5 - 0.5) * 0.9, h * g.uniform(0.55, 0.85), g.uniform(-0.2, 0.2))
        c.line(p, hexa("7f8a4c"), 4, 0.7, 0.2)
        for k in range(6):
            q, a = at(p, 0.35 + 0.13 * k)
            b = a + (1 if k % 2 else -1) * g.uniform(0.5, 1.2)
            ln = g.uniform(110, 165)
            c.leaf(q, q + np.array([math.cos(b), math.sin(b) + 0.15]) * ln, ln * 0.115, hexa("4f6f3b") * g.uniform(0.75, 1.25), hexa("d8d2a0") * 0.95, 0.8)
    return c.done()


def bleed(rgb: np.ndarray, a: np.ndarray, steps: int = 40) -> np.ndarray:
    """Étale la couleur sous la transparence."""
    solid = a > 0.3
    known, rgb = solid.copy(), np.where(solid[..., None], rgb, 0)
    for _ in range(steps):
        tot, wt = np.zeros_like(rgb), np.zeros(a.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1))
            tot += np.roll(rgb, (dy, dx), (0, 1)) * k[..., None]
            wt += k
        new = ~known & (wt > 0)
        rgb[new] = tot[new] / wt[new][:, None]
        known |= new
    rgb[~known] = rgb[solid].mean(0)
    return rgb


def rameaux() -> None:
    from PIL import Image
    wood = hexa("5b4636")
    tiles = {
        "epicea_a": palme("epicea_a", 1, hexa("2a4630"), hexa("5f8050"), wood, 21, 0.95, 0.98, 0.35, 33, 0.75),
        "epicea_b": palme("epicea_b", 2, hexa("264230"), hexa("557848"), wood, 21, 1.05, 0.86, 0.6, 40, 0.75),
        "sapin": palme("sapin", 3, hexa("26443a"), hexa("55806a"), hexa("6a5a50"), 24, 0.85, 1.0, 0.15, 36, 1.15),
        "pin_a": pin("pin_a", 4, hexa("29482f"), hexa("6f9052"), hexa("6d5140")),
        "pin_b": pin("pin_b", 5, hexa("26422f"), hexa("658a55"), hexa("6d5140")),
        "meleze": nu("meleze", 6, hexa("665a50"), hexa("8c7b68"), 0.95, 1.0),
        "ramille": fourche(7),
        "genevrier": genevrier(8), "rhodo": rhodo(9), "herbe": herbe(10), "sasa": sasa(11),
    }
    sheet = [np.zeros((SIZE, SIZE, 4), np.float32) for _ in range(2)]
    for name, parts in tiles.items():
        x, y, w, h = CASES[name]
        for s, p in zip(sheet, parts):
            p[..., :3] = bleed(p[..., :3], p[..., 3])
            s[y:y + h, x:x + w] = p
        print(name, "couverture %.2f" % (parts[0][..., 3] > 0.5).mean())
    Image.fromarray((np.clip(sheet[0], 0, 1) * 255).astype(np.uint8)).save(OUT / "rameaux_teinte.png")
    Image.fromarray((np.clip(sheet[1][..., :3], 0, 1) * 255).astype(np.uint8)).save(OUT / "rameaux_relief.png")


def bouleau(n: int = 1024):
    """Écorce de bouleau : blanc cassé, lanières qui pèlent, lenticelles sombres en travers. Répétable."""
    from scipy.ndimage import gaussian_filter
    g = np.random.default_rng(12)

    def noise(sy, sx):
        a = gaussian_filter(g.normal(size=(n, n)), (sy, sx), mode="wrap")
        return (a - a.mean()) / a.std()

    h = noise(3, 60) * 0.30 + noise(14, 90) * 0.5 + noise(2, 6) * 0.12
    col = np.ones((n, n, 3)) * hexa("e9e2d6") + (noise(20, 80) * 0.035)[..., None] * np.array([0.6, 1, 1.5])
    peel = np.clip((noise(5, 45) - 1.35) * 2.5, 0, 1)
    col = col * (1 - peel[..., None] * 0.55) + hexa("c08f6a") * peel[..., None] * 0.55
    dark = np.zeros((n, n))
    yy, xx = np.mgrid[0:n, 0:n]
    wrap = lambda d: (d + n / 2) % n - n / 2
    for _ in range(190):
        cx, cy, rx, ry = g.uniform(0, n), g.uniform(0, n), g.uniform(12, 70), g.uniform(1.6, 5)
        dark = np.maximum(dark, np.clip(1.4 - (wrap(xx - cx) / rx) ** 2 - (wrap(yy - cy) / ry) ** 2, 0, 1))
    for _ in range(5):  # cicatrices de branches
        cx, cy, r = g.uniform(0, n), g.uniform(0, n), g.uniform(26, 50)
        dx, dy = wrap(xx - cx), wrap(yy - cy)
        dark = np.maximum(dark, np.clip(1.5 - (dx / r / 1.6) ** 2 - ((dy + np.abs(dx) * 0.35) / r * 2) ** 2, 0, 1) * 0.95)
    col = col * (1 - dark[..., None] * 0.80) + hexa("2e2824") * dark[..., None] * 0.80
    h = h - dark * 0.8 - peel * 0.6
    dx, dy = np.roll(h, -1, 1) - np.roll(h, 1, 1), np.roll(h, 1, 0) - np.roll(h, -1, 0)
    nn = np.stack([-dx * 1.1, -dy * 1.1, np.ones_like(h)], -1)
    nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
    return np.clip(col, 0, 1), nn, 0.62 + 0.25 * dark


def matieres(src: Path) -> None:
    from PIL import Image
    from scipy.ndimage import gaussian_filter
    n = 1024

    def load(a: str, k: str) -> np.ndarray:
        im = np.asarray(Image.open(src / f"{a}_1K-JPG_{k}.jpg").convert("RGB"), np.float32) / 255
        return np.tile(im, (n // im.shape[0], n // im.shape[1], 1))   # planches en demi-largeur

    tint, relief = [], []
    for name in COUCHES:
        if name == "bouleau":
            col, nn, rough = bouleau(n)
        else:
            a = SOURCES[name]
            col, nn, rough = load(a, "Color"), load(a, "NormalGL") * 2 - 1, load(a, "Roughness")[..., 0]
            if (src / f"{a}_1K-JPG_AmbientOcclusion.jpg").exists():
                col = col * (0.35 + 0.65 * load(a, "AmbientOcclusion"))
        grey = col.mean(-1, keepdims=True)
        col = grey + (col - grey) * 0.75              # la teinte générale vient de la palette
        low = np.stack([gaussian_filter(col[..., i], 150, mode="wrap") for i in range(3)], -1)
        col = 0.5 * col / (low * 0.7 + col.mean((0, 1)) * 0.3)
        tint.append(np.clip(col, 0, 1))
        relief.append(np.stack([nn[..., 0] * 0.5 + 0.5, nn[..., 1] * 0.5 + 0.5, rough], -1))
    for name, layers in (("teinte", tint), ("relief", relief)):
        im = Image.fromarray((np.clip(np.concatenate(layers), 0, 1) * 255).astype(np.uint8))
        im.save(OUT / f"matieres_{name}.jpg", quality=91, subsampling=0)


if __name__ == "__main__":
    rameaux()
    if len(sys.argv) > 1:
        matieres(Path(sys.argv[1]))
