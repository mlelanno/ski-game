"""Skieur, skis, bâton et snowboard, taillés par script.

blender --background --factory-startup --python outils/blender/skieur.py

Repère du jeu : x à droite, y en haut, -z devant. Le corps est une seule peau
attachée à des os sans parenté : le jeu place chaque os lui-même (cinématique inverse).
UV.x = numéro de teinte (voir SLOTS), couleur de sommet = ombre peinte, alpha = neige.
"""
import math
import random
from pathlib import Path

import bpy
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "game" / "assets" / "models" / "skieur"
SLOTS = ["veste", "empiecement", "pantalon", "genou", "casque", "monture", "ecran", "peau",
         "chaussure", "gant", "ski", "decor", "metal", "sac", "foulard", "encre"]
S = {n: i for i, n in enumerate(SLOTS)}
rnd = random.Random(7)
V = np.array

# Articulations au repos : les noms sont lus par skier_model.gd.
JOINTS = {
    "bassin": (0, .92, 0), "taille": (0, 1.02, 0), "buste": (0, 1.20, 0), "cou": (0, 1.43, .005), "tete": (0, 1.52, 0),
    "foulard1": (.07, 1.43, .115), "foulard2": (.09, 1.35, .19), "foulard3": (.10, 1.24, .235),
}
for s, k in (("g", -1), ("d", 1)):
    JOINTS |= {f"epaule_{s}": (k * .195, 1.345, .005), f"coude_{s}": (k * .375, 1.145, .02), f"main_{s}": (k * .535, .965, .0),
               f"hanche_{s}": (k * .098, .90, 0), f"genou_{s}": (k * .112, .515, -.02), f"pied_{s}": (k * .118, .16, .02)}


class Piece:
    """Surface fermée : sommets, poids d'os et faces teintées."""

    def __init__(self):
        self.v, self.w, self.f = [], [], []

    def add(self, p, w):
        self.v.append(V(p, float))
        self.w.append(w)
        return len(self.v) - 1

    def face(self, idx, slot, shade=1.0, snow=0.6):
        self.f.append((list(idx), S[slot], shade * rnd.uniform(.95, 1.04), snow))

    def loft(self, rings, weights, slot, caps=(True, True), shade=None, snow=.6):
        """rings : listes de points ; weights(i, p) -> poids ; slot(i, j) -> teinte."""
        ids = [[self.add(p, weights(i, p)) for p in r] for i, r in enumerate(rings)]
        n = len(rings[0])
        for i in range(len(ids) - 1):
            for j in range(n):
                k = (j + 1) % n
                self.face([ids[i][j], ids[i][k], ids[i + 1][k], ids[i + 1][j]], slot(i, j) if callable(slot) else slot,
                          shade(i, j) if shade else 1.0, snow)
        for end, row in ((0, ids[0]), (1, ids[-1])):
            if caps[end]:
                c = self.add(np.mean([self.v[i] for i in row], 0), weights(0 if end == 0 else len(rings) - 1, self.v[row[0]]))
                for j in range(n):
                    self.face([row[j], row[(j + 1) % n], c], slot(0 if end == 0 else len(rings) - 2, j) if callable(slot) else slot, .8 if end == 0 else 1.0, snow)
        return ids

    def box(self, center, size, w, slot, basis=np.eye(3), taper=(1, 1), shade=1.0, snow=.6):
        """Pavé taillé : le dessus est réduit par `taper`, les arêtes ne sont jamais parfaites."""
        h = V(size) / 2
        pts = []
        for y in (-1, 1):
            t = taper if y > 0 else (1, 1)
            for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                pts.append(self.add(V(center) + basis @ V([x * h[0] * t[0], y * h[1], z * h[2] * t[1]]), w))
        a = pts
        for q, sh in (((a[4], a[5], a[6], a[7]), 1.06), ((a[3], a[2], a[1], a[0]), .72), ((a[0], a[1], a[5], a[4]), 1), ((a[1], a[2], a[6], a[5]), .93),
                      ((a[2], a[3], a[7], a[6]), .97), ((a[3], a[0], a[4], a[7]), .93)):
            self.face(q, slot, sh * shade, snow)


def ring(c, rx, rz, n=10, power=2.3, twist=0.0, jitter=.0, basis=None):
    """Ellipse carrée : plus souple qu'une boîte, plus taillée qu'un cylindre."""
    out = []
    for j in range(n):
        a = math.tau * (j + .5) / n + twist
        ca, sa = math.cos(a), math.sin(a)
        k = (abs(ca) ** power + abs(sa) ** power) ** (-1 / power)
        p = V([ca * k * rx, 0, sa * k * rz]) * (1 + rnd.uniform(-jitter, jitter))
        out.append(V(c, float) + (basis @ p if basis is not None else p))
    return out


def frame(direction, front=(0, 0, -1)):
    """Base dont y suit `direction` et -z regarde vers `front`."""
    y = V(direction, float) / np.linalg.norm(direction)
    z = -V(front, float)
    z -= y * z.dot(y)
    z /= np.linalg.norm(z)
    return np.stack([np.cross(y, z), y, z], 1)


def mixw(a, b, t):
    t = float(np.clip(t, 0, 1))
    return {k: v for k, v in ((a, 1 - t), (b, t)) if v > .01}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ corps

def torso(p):
    prof = [  # y, demi-largeur, demi-épaisseur, avancée
        (.800, .188, .152, .004), (.815, .206, .168, .004), (.875, .200, .163, .002), (.900, .184, .150, 0), (.960, .196, .160, -.002),
        (1.005, .176, .142, 0), (1.060, .200, .160, -.004), (1.105, .188, .148, -.004), (1.165, .216, .170, -.006), (1.210, .204, .158, -.004),
        (1.270, .232, .172, -.002), (1.320, .220, .158, .002), (1.372, .190, .138, .006), (1.412, .125, .108, .006), (1.440, .104, .098, .004),
        (1.500, .112, .108, .000), (1.512, .098, .094, .000)]
    n = 14
    rings = [ring((0, y, z), rx, rz, n, 2.5, 0, .012) for y, rx, rz, z in prof]

    def w(i, q):
        y = q[1]
        if y < 1.02:
            return mixw("bassin", "taille", smooth(.86, 1.02, y))
        if y < 1.22:
            return mixw("taille", "buste", smooth(1.02, 1.20, y))
        return mixw("buste", "cou", smooth(1.40, 1.50, y))

    def slot(i, j):
        a = (j + 1) % n
        if a in (10, 11) and 1 <= i < 15:      # patte de fermeture, devant
            return "empiecement" if a == 11 else "veste"
        if i >= 9:
            return "empiecement"
        return "veste"
    pinch = {0, 3, 5, 7, 9, 11}
    p.loft(rings, w, slot, (True, True), lambda i, j: (.86 if i in pinch else 1.05) * (1 if i > 1 else .82))
    # Fermeture éclair, poches, tirette
    p.box((.012, 1.13, -.166), (.012, .54, .014), {"taille": .4, "buste": .6}, "metal", snow=0)
    for k in (-1, 1):
        b = frame((k * .35, 1, 0), (k * .25, 0, -1))
        p.box((k * .105, .935, -.158), (.012, .085, .016), {"bassin": .7, "taille": .3}, "encre", b, snow=0)
        p.box((k * .108, 1.255, -.166), (.075, .012, .012), {"buste": 1}, "encre", b, snow=0)
    # Capuche roulée derrière le cou
    hood = []
    for t in np.linspace(0, 1, 7):
        a = math.pi * (.04 + .92 * t)
        c = V([math.cos(a) * .135, 1.405 + .03 * math.sin(a), .035 + math.sin(a) * .105])
        r = .022 + .034 * math.sin(a)
        hood.append(ring(c, r, r * 1.15, 6, 2, basis=frame((-math.sin(a), 0, math.cos(a) * .8), (0, 1, .2))))
    p.loft(hood, lambda i, q: {"buste": .8, "cou": .2}, "veste", snow=1)


def sac(p):
    w = {"buste": .85, "taille": .15}
    prof = [(.985, .112, .052, .195), (1.02, .136, .072, .208), (1.12, .142, .084, .218), (1.24, .138, .080, .214), (1.33, .122, .064, .202), (1.365, .09, .04, .19)]
    p.loft([ring((0, y, z), rx, rz, 8, 3.2, math.pi / 8 * 0, .02) for y, rx, rz, z in prof], lambda i, q: w,
           lambda i, j: "decor" if i == 3 else "sac", shade=lambda i, j: .85 if i in (0, 4) else 1.03, snow=1)
    p.box((0, 1.13, .296), (.17, .125, .045), w, "sac", taper=(.85, .7), shade=.88)
    p.box((0, 1.195, .30), (.175, .018, .05), w, "decor", snow=1)
    # Manche de pelle et sangles : un vrai sac de hors-piste
    p.box((.098, 1.32, .285), (.022, .30, .022), w, "metal", frame((.05, 1, -.1)))
    p.box((.105, 1.475, .272), (.085, .022, .026), w, "encre")
    for k in (-1, 1):
        for a, b_ in (((k * .115, 1.30, .14), (k * .128, 1.385, .02)), ((k * .128, 1.385, .02), (k * .12, 1.30, -.148)), ((k * .12, 1.30, -.148), (k * .155, 1.09, -.145)), ((k * .155, 1.09, -.145), (k * .185, 1.03, .02))):
            a, b_ = V(a), V(b_)
            d = b_ - a
            p.box((a + b_) / 2, (.036, np.linalg.norm(d) + .012, .016), w, "sac", frame(d, (0, .6 if abs(a[2]) < .1 else .1, -1 if a[2] < .1 else 1)), shade=.9)
    p.box((0, 1.235, -.176), (.20, .016, .012), w, "sac", snow=0)
    p.box((0, 1.235, -.182), (.035, .026, .014), w, "metal", snow=0)


def tete(p):
    w = {"tete": 1}
    prof = [(1.505, .062, .066, .0), (1.53, .088, .098, -.006), (1.58, .106, .122, -.008), (1.64, .112, .128, -.004), (1.70, .11, .125, 0)]
    p.loft([ring((0, y, z), rx, rz, 10, 2.2) for y, rx, rz, z in prof], lambda i, q: w if q[1] > 1.52 else {"tete": .5, "cou": .5}, "peau", snow=0)
    p.box((0, 1.592, -.142), (.034, .046, .044), w, "peau", frame((0, 1, .35)), (.55, .5), snow=0)
    p.box((0, 1.548, -.120), (.05, .010, .012), w, "encre", snow=0, shade=1.3)
    # Tour de cou remonté sur le menton
    p.loft([ring((0, 1.425, .002), .118, .118, 10, 2.1), ring((0, 1.46, -.002), .128, .130, 10, 2.1, .1, .03), ring((0, 1.505, -.006), .112, .124, 10, 2.1, 0, .03), ring((0, 1.535, -.010), .099, .116, 10, 2.1, .1, .02)],
           lambda i, q: mixw("cou", "tete", (q[1] - 1.44) / .09), "foulard", shade=lambda i, j: (.88, 1.05, .95)[i], snow=.4)
    # Casque : calotte à arêtes, visière, aérations, oreillettes
    n = 14
    prof = [(1.612, .142, .160, .018), (1.640, .149, .170, .014), (1.700, .150, .172, .010), (1.755, .138, .158, .010), (1.800, .108, .124, .012), (1.828, .062, .072, .014)]
    p.loft([ring((0, y, z), rx, rz, n, 2.15) for y, rx, rz, z in prof], lambda i, q: w, lambda i, j: "decor" if i == 0 else "casque", (True, True), lambda i, j: (.9, .95, 1.02, 1.05, 1.08)[i], snow=1)
    p.box((0, 1.822, .012), (.05, .035, .20), w, "decor", taper=(.55, .7), snow=1)
    for k in (-1, 1):
        for z, l in ((-.055, .062), (.035, .07), (.115, .045)):
            p.box((k * .068, 1.802 - abs(z - .02) * .18, z), (.020, .022, l), w, "encre", frame((k * .45, 1, 0)), snow=0)
        p.loft([ring((k * .128, y, .022), .026, r, 7, 2.2) for y, r in ((1.535, .030), (1.56, .056), (1.62, .066), (1.65, .055))], lambda i, q: w, "casque", shade=lambda i, j: .8, snow=0)
        p.box((k * .098, 1.515, -.012), (.012, .10, .020), w, "encre", frame((k * .4, 1, .28)), snow=0)
    p.box((0, 1.728, -.176), (.190, .018, .060), w, "casque", frame((0, 1, -.25)), (.8, .6), .9, 1)
    # Masque : écran bombé dans une monture épaisse
    angles = np.linspace(-1.12, 1.12, 9)
    def arc(y, r, squash=1.0):
        return [V([math.sin(a) * r * .98, y - .012 * math.cos(a * 1.4) * squash, -math.cos(a) * r * 1.12 + .006]) for a in angles]
    def strip(lo, hi, slot, shade, snow=0):
        a, b = [p.add(q, w) for q in lo], [p.add(q, w) for q in hi]
        for j in range(len(a) - 1):
            p.face([a[j], a[j + 1], b[j + 1], b[j]], slot, shade(j), snow)
    lo, m1, m2, hi = arc(1.605, .148, -1), arc(1.622, .158, -1), arc(1.690, .160, 0), arc(1.710, .150, 0)
    strip(arc(1.598, .126, -1), lo, "monture", lambda j: .7)
    strip(lo, m1, "monture", lambda j: 1.0)
    mid = [(a + b) / 2 * V([1.035, 1, 1.035]) for a, b in zip(m1, m2)]
    strip(m1, mid, "ecran", lambda j: .72 + .05 * j)
    strip(mid, m2, "ecran", lambda j: 1.0 + .06 * j)
    strip(m2, hi, "monture", lambda j: 1.0)
    strip(hi, arc(1.716, .128, 0), "monture", lambda j: 1.1)
    # Sangle autour du casque
    st = [[V([math.sin(a) * .1575, y, -math.cos(a) * .181 + .012]) for a in np.linspace(1.1, math.tau - 1.1, 11)] for y in (1.636, 1.674)]
    strip(st[1], st[0], "decor", lambda j: .85 + .03 * (j % 2))


def foulard(p):
    pts = [V(JOINTS[f"foulard{i}"]) for i in (1, 2, 3)] + [V((.105, 1.10, .255))]
    side = V([1, .1, -.1])
    rings = []
    for i, (c, wd) in enumerate(((pts[0], .034), ((pts[0] + pts[1]) / 2, .046), (pts[1], .050), ((pts[1] + pts[2]) / 2, .053), (pts[2], .055), ((pts[2] + pts[3]) / 2, .060), (pts[3], .062))):
        d = V([0, -.6, .8])
        k = .010
        rings.append([c - side * wd + d * k, c + side * wd * .1 + d * k * 2.0, c + side * wd + d * k, c + side * wd - d * k, c - side * wd - d * k])
    names = ["foulard1", "foulard2", "foulard3"]
    p.loft(rings, lambda i, q: {("buste"): 1} if i == 0 else mixw(names[max((i - 1) // 2 - (1 if i % 2 == 0 and i > 1 else 0), 0)], names[min((i - 1) // 2 + (0), 2)], .5 if i % 2 == 0 else 1),
           lambda i, j: "decor" if i == 4 else "foulard", snow=.2)


def bras(p, s, k):
    a, b, c = (V(JOINTS[f"{n}_{s}"]) for n in ("epaule", "coude", "main"))
    la, lb = np.linalg.norm(b - a), np.linalg.norm(c - b)
    prof = [(-.045, .066), (-.01, .084), (.055, .086), (.085, .074), (.140, .083), (.180, .070), (.235, .078), (la, .068), (la + .045, .074), (la + .085, .063), (la + .135, .070), (la + .175, .058), (la + .205, .060)]
    n1, n2 = frame(b - a), frame(c - b)
    rings = []
    for d, r in prof:
        o = a + (b - a) / la * d if d < la else b + (c - b) / lb * (d - la)
        t = smooth(la - .06, la + .06, d)
        bs = n1 * (1 - t) + n2 * t
        rings.append(ring(o, r, r * 1.04, 9, 2.2, 0, .025, bs))
    def w(i, q):
        d = prof[i][0]
        if d < .03:
            return mixw("buste", f"epaule_{s}", .45 + .55 * smooth(-.045, .05, d))
        return mixw(f"epaule_{s}", f"coude_{s}", smooth(la - .055, la + .055, d))
    p.loft(rings, w, lambda i, j: "empiecement" if i < 3 or i == 8 else "veste", shade=lambda i, j: .86 if i in (2, 4, 6, 8, 10) else 1.04)
    # Gant : manchette, paume, doigts repliés sur la poignée, pouce
    h = {f"main_{s}": 1}
    d = (c - b) / lb
    bs = frame(d, (0, 0, -1))
    at = lambda x, y, z: c + bs @ V([x, y, z])
    p.loft([ring(at(0, y, 0), r, r * .95, 8, 2.4, 0, .02, bs) for y, r in ((-.052, .058), (-.040, .070), (.000, .062), (.018, .044))], lambda i, q: h if i > 0 else {f"main_{s}": .6, f"coude_{s}": .4},
           lambda i, j: "decor" if i == 0 else "gant", snow=.5)
    p.loft([ring(at(0, y, z), rx, rz, 8, 3.0, 0, .02, bs) for y, rx, rz, z in ((.012, .036, .044, 0), (.045, .044, .054, -.004), (.085, .044, .056, -.008), (.105, .034, .044, -.010))], lambda i, q: h, "gant", snow=.5)
    for j in range(4):
        z = -.046 + .0285 * j
        p.box(at(-k * .038, .078 - .004 * abs(j - 1.4), z), (.052, .050, .025), h, "gant", bs @ frame((k * .35, 1, 0)), (.8, .9), .92 + .05 * (j % 2), snow=.3)
    p.box(at(-k * .030, .042, -.052), (.030, .066, .030), h, "gant", bs @ frame((-k * .5, 1, -.5)), (.75, .8), 1.05)


def jambe(p, s, k):
    a, b, c = (V(JOINTS[f"{n}_{s}"]) for n in ("hanche", "genou", "pied"))
    la, lb = np.linalg.norm(b - a), np.linalg.norm(c - b)
    # d, demi-largeur, demi-épaisseur, avancée du tissu
    prof = [(-.055, .078, .104, .0), (.0, .096, .118, .004), (.075, .098, .118, .0), (.150, .092, .108, -.002), (.245, .084, .100, -.004), (.320, .082, .098, -.012), (la, .080, .100, -.018),
            (la + .060, .076, .094, -.012), (la + .115, .080, .098, .004), (la + .170, .086, .104, .006), (la + .215, .092, .112, .0), (la + .245, .097, .120, -.006), (la + .250, .080, .100, -.006)]
    n1, n2 = frame(b - a), frame(c - b)
    rings = []
    for d, rx, rz, z in prof:
        o = a + (b - a) / la * d if d < la else b + (c - b) / lb * (d - la)
        t = smooth(la - .07, la + .07, d)
        bs = n1 * (1 - t) + n2 * t
        rings.append(ring(o + V([0, 0, z]), rx, rz, 10, 2.3, 0, .022, bs))
    def w(i, q):
        d = prof[i][0]
        if d < .05:
            return mixw("bassin", f"hanche_{s}", smooth(-.08, .07, d))
        return mixw(f"hanche_{s}", f"genou_{s}", smooth(la - .065, la + .065, d))
    def slot(i, j):
        front = rings[i][j][2] < rings[i].__getitem__(0)[2] * 0 + np.mean([q[2] for q in rings[i]]) - .03
        return "genou" if (4 <= i <= 7 and front) or i in (10,) else "pantalon"
    p.loft(rings, w, slot, shade=lambda i, j: (.8, .95, 1.03, .98, 1.03, 1.06, .93, .97, 1.03, .92, .88, .8)[i], snow=.8)
    side = k * .096
    p.box(a + V([side, -.17, .0]), (.022, .125, .095), {f"hanche_{s}": 1}, "pantalon", taper=(.8, .85), shade=.9)
    p.box(a + V([side * 1.05, -.105, .0]), (.026, .030, .102), {f"hanche_{s}": 1}, "genou", shade=.95)
    # Chaussure : coque, collier, languette, crochets
    foot, shin = {f"pied_{s}": 1}, {f"genou_{s}": 1}
    x = c[0]
    bz = frame((0, 0, -1), (0, 1, 0))
    prof = [(.140, .040, .034, .070), (.115, .056, .060, .092), (.050, .062, .072, .104), (-.030, .062, .066, .098), (-.100, .064, .050, .082), (-.150, .060, .042, .073), (-.178, .044, .030, .063)]
    p.loft([ring((x, y, z), rx, ry, 8, 3.2, math.pi / 8 * 0, .0, bz) for z, rx, ry, y in prof], lambda i, q: foot, "chaussure", shade=lambda i, j: .97 + .03 * (i % 2), snow=.9)
    p.box((x, .034, -.012), (.106, .026, .312), foot, "encre", snow=0)
    tilt = frame((0, 1, -.22))
    p.loft([ring(V([x, .13, .035]) + tilt @ V([0, y, 0]), rx, rz, 8, 2.7, 0, .0, tilt) for y, rx, rz in ((-.030, .058, .076), (.02, .064, .086), (.10, .066, .088), (.165, .064, .086), (.185, .054, .074))],
           lambda i, q: mixw(f"pied_{s}", f"genou_{s}", .3 + .35 * i), lambda i, j: "decor" if i == 2 else "chaussure", shade=lambda i, j: (.85, 1.0, 1.06, .95)[i], snow=.3)
    for y, z in ((.085, -.098), (.072, -.040), (.165, -.075), (.225, -.090)):
        p.box((x + k * .020, y + (.028 if y < .1 else 0), z + (.014 if y < .1 else -.0)), (.088, .013, .020), foot if y < .1 else shin, "metal", snow=0)
        p.box((x + k * .066, y + (.02 if y < .1 else 0), z + .03), (.012, .020, .046), foot if y < .1 else shin, "metal", snow=0)


def bassin(p):
    prof = [(.775, .070, .088), (.81, .135, .125), (.87, .165, .140), (.95, .160, .132)]
    p.loft([ring((0, y, 0), rx, rz, 10, 2.4) for y, rx, rz in prof], lambda i, q: {"bassin": 1}, "pantalon", shade=lambda i, j: .85)


# ------------------------------------------------------------------ matériel

NONE = {}


def planche(p, half, width, tip, tail, thick, camber, slot_top, slot_deco, nose=.17, rows=22):
    """Lame à spatule relevée : semelle, chants d'acier, dessus décoré."""
    rings = []
    zs = np.linspace(-half, half, rows)
    for z in zs:
        t = abs(z) / half
        wide = (width + ((tip if z < 0 else tail) - width) * t ** 2.1) / 2
        end = max(0, (abs(z) - (half - nose)) / nose)
        wide *= math.sqrt(max(1 - end ** 2.4, .012))
        rise = (nose * .62 if z < 0 else nose * .30) * end ** 1.8 + camber * (1 - t * t)
        th = thick * (1 - .55 * t)
        rings.append([V([-wide, rise + .006, z]), V([-wide * .97, rise, z]), V([wide * .97, rise, z]), V([wide, rise + .006, z]),
                      V([wide * .93, rise + .006 + th * .55, z]), V([wide * .60, rise + .006 + th, z]), V([-wide * .60, rise + .006 + th, z]), V([-wide * .93, rise + .006 + th * .55, z])])
    def slot(i, j):
        if j in (0, 2):
            return "metal"
        if j == 1:
            return "encre"
        u = i / rows
        if j in (4, 6):
            return slot_deco if .12 < u < .9 else slot_top
        return slot_deco if u < .10 or .22 < u < .27 or .80 < u < .84 else slot_top
    p.loft(rings, lambda i, q: NONE, slot, shade=lambda i, j: .94 + .06 * (i % 2) if j == 5 else .9, snow=.5)


def ski():
    p = Piece()
    planche(p, .87, .092, .142, .126, .020, .004, "ski", "decor")
    p.box((0, .036, -.02), (.070, .016, .40), NONE, "encre", taper=(.9, .97), snow=.2)
    p.box((0, .062, -.175), (.082, .042, .080), NONE, "metal", taper=(.7, .6), snow=.4)      # butée
    p.box((0, .070, -.140), (.058, .030, .030), NONE, "encre", snow=0)
    p.box((0, .066, .185), (.078, .052, .100), NONE, "metal", taper=(.75, .6), snow=.4)      # talonnière
    p.box((0, .108, .222), (.040, .024, .080), NONE, "decor", frame((0, 1, .5)), (.8, .8), snow=.4)
    for k in (-1, 1):
        p.box((k * .056, .045, .165), (.010, .010, .13), NONE, "encre", frame((0, 1, .3)), snow=0)  # stop-skis
    return p


def baton():
    p = Piece()
    straight = lambda y, r, n=7: ring((0, y, 0), r, r, n, 2)
    p.loft([straight(.085, .012), straight(.080, .021), straight(.055, .019), straight(.030, .014), straight(-.005, .017), straight(-.040, .015), straight(-.050, .020), straight(-.060, .012)], lambda i, q: NONE, "encre", snow=.3)
    p.loft([straight(-.055, .0105, 6), straight(-.40, .0100, 6), straight(-.42, .0100, 6), straight(-.62, .0095, 6), straight(-.64, .0095, 6), straight(-1.02, .0075, 6)],
           lambda i, q: NONE, lambda i, j: "decor" if i in (1, 3) else "metal", snow=0)
    p.loft([straight(-1.00, .012, 6), straight(-1.055, .0035, 6)], lambda i, q: NONE, "encre", snow=0)
    star = [[V([math.cos(a) * r * (1 if j % 2 else .72), y, math.sin(a) * r * (1 if j % 2 else .72)]) for j, a in enumerate(np.linspace(0, math.tau, 12, endpoint=False))] for y, r in ((-.952, .018), (-.962, .050), (-.970, .048), (-.972, .016))]
    p.loft(star, lambda i, q: NONE, "decor", snow=1)
    loop = [ring((.0, .055 - .085 * (1 - math.cos(a)) / 2 * 1.2, .020 + .032 * math.sin(a)), .010, .003, 5, 2, basis=frame((0, -math.sin(a), math.cos(a) + .01), (1, 0, 0))) for a in np.linspace(.1, math.tau - .1, 9)]
    p.loft(loop, lambda i, q: NONE, "sac", snow=0)
    return p


def snowboard():
    p = Piece()
    planche(p, .79, .262, .312, .306, .018, .004, "ski", "decor", .21, 22)
    for z, a in ((-.26, .26), (.26, -.10)):
        c, s = math.cos(a), math.sin(a)
        b = V([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        at = lambda x, y, zz: V([0, 0, z]) + b @ V([x, y, zz])
        p.box(at(0, .036, 0), (.27, .018, .115), NONE, "encre", b, (.95, .9))
        p.box(at(-.145, .135, 0), (.030, .19, .105), NONE, "metal", b @ frame((.18, 1, 0)), (.8, .75))
        for x, y in ((.075, .10), (-.03, .165)):
            p.box(at(x, y, 0), (.045, .014, .135), NONE, "decor", b @ frame((.55, 1, 0)))
            for k in (-1, 1):
                p.box(at(x - .01, y * .62, k * .064), (.038, y * .75, .010), NONE, "encre", b, snow=0)
    return p


# ------------------------------------------------------------------ export

to_b = lambda q: (q[0], -q[2], q[1])


def build(name, p, arm=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([to_b(q) for q in p.v], [], [f[0] for f in p.f])
    me.update()
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    closed = [f for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=closed)
    bm.to_mesh(me)
    bm.free()
    uv = me.uv_layers.new(name="Teinte").data
    col = me.color_attributes.new("Ombre", "FLOAT_COLOR", "CORNER").data
    base = min(q[1] for q in p.v)
    for poly, (_, slot, shade, snow) in zip(me.polygons, p.f):
        for li in poly.loop_indices:
            y = p.v[me.loops[li].vertex_index][1]
            v = min(shade * (.90 + .10 * min((y - base) / .9, 1)), 1.4) / 1.5
            uv[li].uv = ((slot + .5) / 16, .5)
            lin = v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
            col[li].color = (lin, lin, lin, snow)
    # Entre facette et lissé : l'arête se lit, sans l'aspect plastique ni l'aspect cristal.
    for poly in me.polygons:
        poly.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(62))
    corner = np.array([tuple(n.vector) for n in me.corner_normals])
    out = np.zeros_like(corner)
    for poly in me.polygons:
        fn = np.array(poly.normal)
        for li in poly.loop_indices:
            m = corner[li] * .5 + fn * .5
            out[li] = m / max(np.linalg.norm(m), 1e-6)
    me.normals_split_custom_set(out.tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if arm:
        for bone in JOINTS:
            ob.vertex_groups.new(name=bone)
        for i, w in enumerate(p.w):
            for bone, k in w.items():
                ob.vertex_groups[bone].add([i], k, "REPLACE")
        ob.parent = arm
        ob.modifiers.new("Os", "ARMATURE").object = arm
    print(name, sum(len(f[0]) - 2 for f in p.f), "triangles")
    return ob


def armature():
    data = bpy.data.armatures.new("Os")
    ob = bpy.data.objects.new("Os", data)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    for name, q in JOINTS.items():
        b = data.edit_bones.new(name)
        b.head = to_b(q)
        b.tail = to_b(V(q) + V([0, .05, 0]))
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    arm = armature()
    body = Piece()
    bassin(body)
    torso(body)
    sac(body)
    tete(body)
    foulard(body)
    for s, k in (("g", -1), ("d", 1)):
        bras(body, s, k)
        jambe(body, s, k)
    build("Corps", body, arm)
    build("Ski", ski())
    build("Baton", baton())
    build("Planche", snowboard())
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / "skieur.glb"), export_format="GLB", export_yup=True, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_texcoords=True, export_normals=True,
                              export_animations=False, export_skins=True, export_def_bones=False, export_morph=False)


main()
