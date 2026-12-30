"""Sous-bois, bois mort et rochers. Les rochers suivent la géologie de chaque station."""
from __future__ import annotations

import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

from arbres import BARK, NEUTRE, conifer, on_line, pick, pine, sub
from taille import SNOW, SNOW_LOW, Taille, UP, around, hexa, mix, unit, v3

ROCK_FLEX = 2.0
WOOD = hexa("a3835f")


# --- plantes ------------------------------------------------------------------

def bouquet(t: Taille, g, tile: str, n: int, r: float, h: float, tint, lod: int, spread: float = 0.6, bend: float = 0.12, wide: float = 1.0) -> None:
    """Touffe de cartes plantées en rond, penchées vers le dehors."""
    for i in range(n):
        u = math.sqrt((i + 0.5) / n)
        a = i * 2.39996 + g.uniform(-0.3, 0.3)
        root = around(a) * r * u * 0.75 - UP * h * 0.06
        d = unit(UP + around(a) * spread * u * g.uniform(0.7, 1.3))
        w = unit(np.cross(d, around(a + g.uniform(-0.7, 0.7) + (1.57 if i % 3 == 2 else 0))))
        size = h * (1.12 - 0.35 * u ** 2) * g.uniform(0.85, 1.12) * pick(lod, 1.0, 1.1, 1.25)
        k = pick(lod, 3, 2, 2)
        spine = [root + d * size * s + around(a) * bend * size * s * s for s in np.linspace(0, 1, k)]
        c = tint * g.uniform(0.82, 1.15)
        t.card(spine, w, size * wide, tile, np.array([c * 0.55, c * 1.08]), around(a) * u * 0.6 + UP * 0.8, (0.05, 0.6), 0, 0.7, flip=bool(g.random() < 0.5))


def canopy(t: Taille, g, tile: str, n: int, r: float, h: float, tint, lod: int) -> None:
    """Rameaux couchés qui ferment le dessus d'un buisson : vu d'en haut, il n'est pas creux."""
    for k in range(n):
        a = k * 2.39996 + g.uniform(-0.3, 0.3)
        d = around(a)
        q = d * r * 0.06 + UP * h * g.uniform(0.30, 0.45)
        ln = r * g.uniform(0.65, 0.95)
        spine = [q, q + d * ln * 0.5 + UP * h * 0.22, q + d * ln + UP * h * 0.16]
        c = tint * g.uniform(0.85, 1.12)
        t.card(spine if lod == 0 else spine[::2], unit(np.cross(d, UP)) + UP * g.uniform(-0.3, 0.3), ln * 0.95, tile, np.array([c * 0.6, c * 1.05]), UP + d * 0.3, (0.2, 0.5), 0, 0.8, flip=bool(k % 2))


def dry_leaves(t: Taille, g, at: np.ndarray, reach: float, n: int, col, lod: int) -> None:
    for _ in range(n):
        c = at + g.normal(0, reach * 0.5, 3)
        r = g.uniform(0.028, 0.045) * pick(lod, 1, 1.8, 3)
        x1, x2 = unit(g.normal(0, 1, 3)) * r, unit(g.normal(0, 1, 3) - UP * 0.8) * r
        nn, k = UP + x1 * 8, col * g.uniform(0.75, 1.2)
        t.tri(c - x1, c + x2 * 1.9, c + x1, k, 0.4, normal=unit(nn), flex=(0.7, 1, 0.7))
        t.tri(c - x1, c + x1, c - x2 * 1.3, k * 0.85, 0.4, normal=unit(UP - x1 * 8), flex=(0.7, 0.7, 1))


def shrub(seed: int, lod: int, h=1.2, stems=9, forks=4, tint=NEUTRE, bark=hexa("75685f"), spread=0.8, thick=0.014, leaf=None, berries=None, snow=0.5) -> Taille:
    """Arbuste nu : tiges arquées et ramilles, petits paquets de neige dans les fourches."""
    t = Taille()
    for i in range(pick(lod, stems, max(stems * 3 // 4, 4), max(stems // 2, 4))):
        g = sub(seed, i)
        a = i * 2.399 + g.uniform(-0.3, 0.3)
        top = around(a) * h * spread * g.uniform(0.30, 0.9) + UP * h * g.uniform(0.62, 0.9)
        root = around(a) * 0.08 - UP * 0.15
        knee = mix(root, top, 0.55) + UP * h * 0.12
        path = [root, mix(root, knee, 0.5) + UP * h * 0.03, knee, top]
        t.tube(path if lod == 0 else [root, knee, top], [thick * k for k in ((1.2, 1.0, 0.8, 0.35) if lod == 0 else (1.3, 0.9, 0.4))], pick(lod, 5, 3, 3), bark, g, 0.5, flex=(0, 0.6), layer="hetre")
        for k in range(pick(lod, forks, 3, 2)):
            q = on_line(path, 0.42 + 0.55 * (k + 0.5) / pick(lod, forks, 3, 2))
            d = unit(unit(top - knee) + around(a + g.uniform(-2.0, 2.0)) * 0.9 + UP * g.uniform(0.1, 0.6))
            ln = h * g.uniform(0.38, 0.62) * pick(lod, 1, 1.12, 1.35)
            w = unit(np.cross(d, g.normal(0, 1, 3)))
            c = tint * g.uniform(0.85, 1.15)
            spine = [q, q + d * ln * 0.55, q + d * ln + UP * ln * 0.05] if lod == 0 else [q, q + d * ln]
            t.card(spine, w, ln * 0.70, "ramille", c, UP * 0.7 + d * 0.4, (0.4, 1), 0, 0.6, flip=bool(k % 2))
            if lod == 0:
                t.card(spine, unit(np.cross(d, w)), ln * 0.62, "ramille", c * 0.93, UP * 0.7 + d * 0.4, (0.4, 1), 0, 0.6)
            if leaf is not None:
                dry_leaves(t, g, q + d * ln * 0.5, ln * 0.45, pick(lod, 16, 7, 3), leaf, lod)
            if berries is not None and lod == 0 and g.random() < 0.6:   # grappe de sorbes
                for _ in range(9):
                    ball(t, q + d * ln * 0.9 + g.normal(0, 0.022, 3) - UP * 0.04, 0.009, berries * g.uniform(0.8, 1.15))
        if g.random() < snow and lod < 2:
            t.dome(knee + UP * 0.01, h * g.uniform(0.022, 0.04), h * 0.02, g, lod + 1, 0.3, unit(top - knee) * 1.6, 0.2)
    return t


def ball(t: Taille, c: np.ndarray, r: float, col) -> None:
    a, b = np.meshgrid(np.linspace(0, math.pi, 4), np.linspace(0, math.tau, 6), indexing="ij")
    n = np.stack([np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)], -1)
    t.sheet(c + n * r, col, nor=n, flex=1.0, catch=0.2, out=n, ring=True)


def cushion(seed: int, lod: int, h=0.6, r=0.9, n=22, tile="rhodo", tint=NEUTRE, snow=0.65, spread=0.9, wide=1.0) -> Taille:
    """Coussin feuillu (rhododendron, genévrier, myrtille, armoise) : cartes serrées en dôme, neige par plaques."""
    t = Taille()
    g = sub(seed, 1)
    bouquet(t, g, tile, pick(lod, n, n * 2 // 3, n // 3), r, h, tint, lod, spread, 0.15, wide)
    canopy(t, sub(seed, 2), tile, pick(lod, 8, 6, 4), r, h, tint, lod)
    g = sub(seed, 3)
    for i in range(pick(lod, 7, 4, 2)):   # la neige s'assoit entre les feuilles, qui la percent
        if g.random() < snow:
            a, u = g.uniform(0, 6.3), g.uniform(0, 0.75)
            t.dome(around(a) * r * u * 0.8 + UP * h * (0.66 - 0.36 * u * u), r * g.uniform(0.15, 0.27), h * 0.13, g, min(lod + 1, 2), 0.3, around(a + 1.5) * 0.4)
    return t


def tussock(seed: int, lod: int, h=0.55, n=7, r=0.12, tint=NEUTRE, spread=0.5, bend=0.2, wide=0.95) -> Taille:
    """Touffe d'herbes sèches qui perce la neige."""
    t = Taille()
    bouquet(t, sub(seed, 0), "herbe", pick(lod, n, 5, 3), r, h, tint, lod, spread, bend, wide)
    return t


def sasa(seed: int, lod: int, h=1.0, n=11, r=0.5) -> Taille:
    """Bambou nain de Hokkaido : feuilles étagées au liseré pâle."""
    t = Taille()
    g = sub(seed, 0)
    bouquet(t, g, "sasa", pick(lod, n, 8, 5), r, h, NEUTRE, lod, 0.6, 0.2, 1.0)
    canopy(t, sub(seed, 2), "sasa", pick(lod, 6, 4, 3), r, h * 1.1, NEUTRE, lod)
    for i in range(pick(lod, 4, 2, 0)):
        t.dome(around(g.uniform(0, 6.3)) * r * g.uniform(0, 0.7) + UP * h * g.uniform(0.55, 0.8), 0.10 * h, 0.05 * h, g, lod + 1, 0.6)
    return t


# --- bois mort ----------------------------------------------------------------

def rings(t: Taille, rim: list, axis: np.ndarray, g, wood=hexa("b8976e")) -> None:
    """Coupe franche posée sur le bord du fût : écorce, aubier clair, cernes, coeur fendu."""
    q = np.array(rim + rim[:1])
    c = q[:-1].mean(0)
    k = np.array((1.0, 0.93, 0.90, 0.74, 0.70, 0.52, 0.48, 0.28, 0.24, 0.0))
    tone = np.array((0.45, 0.55, 1.0, 1.02, 0.84, 0.98, 0.80, 0.94, 0.72, 0.62))
    P = c + (q - c) * k[:, None, None] + axis * 0.008
    t.sheet(P, wood * tone[:, None, None], catch=0.4, nor=axis, out=axis, ring=True)


def torn(t: Taille, rim: list, axis: np.ndarray, g, length: float, col, lod: int) -> None:
    """Bois rompu : la paroi se prolonge en esquilles, hautes d'un côté ; le bois est à nu dedans."""
    q = np.array(rim)
    c = q.mean(0)
    fine = pick(lod, 3, 1, 1)
    m = len(q) * fine
    s = np.arange(m) / fine
    ring = np.stack([np.interp(s, np.arange(len(q) + 1), np.append(q[:, k], q[0, k])) for k in range(3)], 1)
    high = g.uniform(0, math.tau)
    tops = length * (0.12 + 0.88 * np.clip(np.cos(math.tau * np.arange(m) / m - high), 0, 1) ** 1.6) * g.uniform(0.35, 1.25, m)
    ring, tops = np.vstack([ring, ring[:1]]), np.append(tops, tops[0])
    out = ring - c
    mid = ring + axis * tops[:, None] * 0.55 - out * 0.03
    tip = ring + axis * tops[:, None] - out * 0.16
    t.sheet([ring, mid, tip], np.array([col, mix(col, WOOD, 0.45), WOOD])[:, None], catch=0.3, out=out, ring=True)
    inner = [tip, ring - out * 0.24 + axis * tops[:, None] * 0.3, c + out * 0.35 - axis * 0.04, np.broadcast_to(c - axis * 0.10, ring.shape)]
    t.sheet(inner, np.array([WOOD, WOOD * 0.8, WOOD * 0.62, WOOD * 0.5])[:, None], catch=0.4, out=axis - out * 0.5, ring=True)


def stump(seed: int, lod: int, h=0.7, r=0.36, cut=True, snow=1.0, bark=hexa("86746a")) -> Taille:
    """Souche : grosses racines, écorce, coupe claire à cernes ou éclatée, neige posée de côté."""
    t = Taille()
    g = sub(seed, 0)
    lean = v3(g.uniform(-0.06, 0.06), 0, g.uniform(-0.06, 0.06))
    path = [v3(0, -0.6, 0), v3(0, 0.0, 0), v3(0, 0.12, 0), lean * 0.5 + UP * h * 0.5, lean + UP * h]
    rim = t.tube(path, [r * 1.9, r * 1.55, r * 1.28, r * 1.03, r * 0.95], pick(lod, 16, 8, 5), bark, g, 0.15, 0.10, layer="vieille", scale=0.6)[-1]
    for k in range(pick(lod, 6, 4, 0)):
        a = k * math.tau / 6 + g.uniform(-0.35, 0.35)
        ln = r * g.uniform(2.2, 3.4)
        b = a + g.uniform(-0.4, 0.4)
        t.tube([around(a) * r * 0.55 + UP * h * 0.32, around(a) * ln * 0.45 + UP * 0.10, around(a) * ln * 0.7 - UP * 0.02, around(b) * ln - UP * 0.35],
               [r * 0.44, r * 0.30, r * 0.20, r * 0.06], pick(lod, 7, 4), bark, g, 0.15, layer="vieille", scale=0.6)
    if cut:
        rings(t, rim, UP, g)
    else:
        torn(t, rim, UP, g, h * 0.55, bark * 0.5, lod)
    side = around(g.uniform(0, 6.3))
    t.dome(path[-1] + side * r * 0.22 - UP * 0.02, r * (0.68 if cut else 0.45) * snow ** 0.5, r * 0.34 * snow, g, lod, 0)
    for k in range(pick(lod, 3, 1, 0)):
        t.dome(around(g.uniform(0, 6.3)) * r * 1.5 + UP * 0.04, r * g.uniform(0.35, 0.6), r * 0.26, g, 1, 0)
    t.solids.append(("rond", 0.0, 0.0, round(r * 1.15, 3), -0.6, round(h * (1.0 if cut else 1.15), 2)))
    return t


def shards(seed: int, lod: int, h=5.0, r=0.6, lean=0.06, bark=hexa("7c6a60"), jag=0.55) -> Taille:
    """Chandelle : grand tronc rompu, creux, paroi déchirée ; écorce dehors et bois à nu dedans. Repère de forêt."""
    t = Taille()
    g = sub(seed, 0)
    axis = around(g.uniform(0, 6.3)) * lean
    m = pick(lod, 26, 12, 7)
    a = np.linspace(0, math.tau, m + 1)
    high = g.uniform(0, 6.3)
    tops = h * (1 - jag * (0.5 - 0.5 * np.cos(a - high)) ** 1.3) * (1 - 0.30 * g.random(m + 1) * (np.arange(m + 1) % 2 if lod == 0 else 0.4))
    tops[-1] = tops[0]
    wave = 1 + 0.09 * np.sin(3 * a + high) + 0.05 * np.sin(5 * a)
    dirs = np.stack([np.cos(a), np.zeros(m + 1), np.sin(a)], -1)

    def wall(s: np.ndarray, inset: float):
        y = np.concatenate([[-0.6 / h], s])[:, None] * tops
        flare = 1 + 0.85 * np.clip(1 - np.maximum(y, 0) / (h * 0.13 + 0.25), 0, 1) ** 2
        rad = r * wave * flare * (1 - 0.32 * np.clip(y / h, 0, 1)) * inset
        return dirs * rad[..., None] + axis * y[..., None] + UP * y[..., None], y

    s = np.array(pick(lod, (0, 0.03, 0.08, 0.2, 0.4, 0.62, 0.8, 0.92, 1), (0, 0.08, 0.35, 0.7, 1), (0, 0.5, 1)))
    P, y = wall(s, 1.0)
    along = y / 0.7
    around_ = np.broadcast_to(np.arange(m + 1) / m * max(round(math.tau * r / 0.7), 1), y.shape)
    t.sheet(P, bark, -3.0, np.stack([around_, along], -1), None, 0.0, 0.2, None, dirs, True)
    Q, y2 = wall(s[-pick(lod, 6, 3, 2):], 0.80)
    Q, y2 = Q[1:][::-1], y2[1:][::-1]
    Q = np.concatenate([P[-1:], Q])
    dark = np.clip(y2 / np.maximum(tops, 0.1), 0, 1)[..., None] * 0.65 + 0.35
    t.sheet(Q, WOOD * np.concatenate([np.ones((1, m + 1, 1)), dark]) * 0.95, catch=0.3, out=UP * 0.3 - dirs, ring=True)
    low = float(y2[-1].min())
    t.dome(axis * low + UP * low, r * 0.75, 0.12, g, min(lod + 1, 2), 0)   # neige au fond du creux
    for k in range(pick(lod, 6, 4, 0)):  # contreforts et racines
        b = k * math.tau / 6 + g.uniform(-0.3, 0.3)
        ln = r * g.uniform(2.0, 3.2)
        t.tube([around(b) * r * 0.9 + UP * h * 0.08, around(b) * ln * 0.6 + UP * 0.10, around(b + 0.25) * ln - UP * 0.4], [r * 0.34, r * 0.22, r * 0.05], pick(lod, 7, 4), bark, g, 0.3, layer="vieille")
    for k in range(pick(lod, 4, 1, 0)):
        t.dome(around(g.uniform(0, 6.3)) * r * 1.5 + UP * 0.04, r * 0.55, r * 0.3, g, 1, 0)
    t.solids.append(("rond", 0.0, 0.0, round(r * 1.15, 3), -0.6, round(h, 2)))
    return t


def lying(t: Taille, path: list, radii: list) -> None:
    """Volumes d'un fût couché : une boîte par tronçon."""
    for i in range(0, len(path) - 1, 2):
        a, b = path[i], path[min(i + 2, len(path) - 1)]
        r = max(radii[i], radii[min(i + 2, len(path) - 1)])
        d, c = b - a, (a + b) / 2
        t.solids.append(("boite", *(round(float(x), 3) for x in (c[0], c[2], math.hypot(d[0], d[2]), 2 * r, math.atan2(d[2], d[0]), min(a[1], b[1]) - r - 0.3, max(a[1], b[1]) + r * 0.9))))


def dead_limb(t: Taille, q, e, r: float, g, lod: int, col, layer="ecorce", twigs: int = 2) -> None:
    t.tube([q, mix(q, e, 0.5) + UP * 0.05, e], [r, r * 0.65, 0.006], pick(lod, 6, 3, 3), col, g, 0.6, flex=(0, 0.2), layer=layer)
    d = unit(e - q)
    for m in range(twigs if lod == 0 else 0):
        f = mix(q, e, 0.35 + 0.3 * m)
        k = f + unit(d + g.normal(0, 0.6, 3)) * float(np.linalg.norm(e - q)) * g.uniform(0.25, 0.45)
        t.tube([f, mix(f, k, 0.5) + UP * 0.02, k], [r * 0.35, r * 0.22, 0.003], 4, col, g, 0.4, flex=(0.1, 0.4), layer=layer)


def windfall(seed: int, lod: int, length=9.0, r=0.42, rise=2.6, bark=hexa("7c6a60")) -> Taille:
    """Arbre rompu, encore accroché à sa souche : le fût retombe en oblique, neige épaisse sur le dos."""
    t = shards(seed, lod, h=rise * 1.35, r=r * 1.25, lean=0.03, bark=bark, jag=0.45)
    g = sub(seed, 90)
    n = pick(lod, 8, 4, 2)
    a, b = v3(r * 0.2, rise, 0), v3(length, -0.45, g.uniform(-1.2, 1.2))
    path = [mix(a, b, i / n) + UP * math.sin(math.pi * i / n) * 0.30 for i in range(n + 1)]
    radii = [r * (1.0 - 0.60 * i / n) for i in range(n + 1)]
    ends = t.tube(path, radii, pick(lod, 13, 7, 5), bark, g, 0.2, layer="vieille")
    torn(t, ends[0], unit(v3(-0.9, 0.35, 0)), g, 0.8, bark * 0.5, lod)
    side = unit(np.cross(b - a, UP))
    t.drift([on_line(path, s) + UP * r * (1 - 0.6 * s) * 0.80 for s in (0.10, 0.35, 0.6, 0.85)], [r * k for k in (0.75, 0.70, 0.55, 0.4)], r * 0.55, side, g, lod, (0, 0))
    lying(t, path[:-1] if lod == 0 else path, radii)
    for k in range(pick(lod, 10, 5, 0)):
        q = on_line(path, g.uniform(0.35, 0.95))
        d = unit(v3(g.uniform(0.1, 0.8), g.uniform(-0.2, 0.9), g.choice([-1, 1]) * g.uniform(0.4, 1)))
        dead_limb(t, q, q + d * g.uniform(0.7, 2.0), 0.055, g, lod, bark)
    return t


def reeds(seed: int, lod: int, h=1.5, n=8) -> Taille:
    """Roseaux secs de berge : lames droites et plumeaux."""
    t = tussock(seed, lod, h * 0.95, n, 0.35, np.array([0.50, 0.47, 0.42]), 0.25, 0.10, 0.6)
    for i in range(pick(lod, 11, 5, 0)):
        g = sub(seed, 50, i)
        root = around(g.uniform(0, 6.3)) * g.uniform(0, 0.35) - UP * 0.2
        top = root + UP * h * g.uniform(0.95, 1.3) + g.normal(0, 0.12, 3) * v3(1, 0, 1)
        t.tube([root, mix(root, top, 0.5), top], [0.006, 0.005, 0.003], 3, hexa("ab9468"), g, 0, flex=(0, 0.8))
        d = unit(v3(g.normal(), 1.6, g.normal()))
        t.tube([top - UP * 0.03, top + d * 0.07, top + d * 0.16 - UP * 0.01, top + d * 0.24 - UP * 0.03], [0.004, 0.022, 0.018, 0.003], 5, hexa("7d6650") * g.uniform(0.85, 1.2), g, 0.5, flex=(0.8, 1), scale=0.15)
    return t


def log(seed: int, lod: int, length=5.0, r=0.27, roots=False, branches=5, bark=hexa("86746a"), layer="vieille") -> Taille:
    """Tronc couché : fût rond qui s'affine et s'arque, coupe claire ou galette de racines, neige par plaques sur le dos."""
    t = Taille()
    g = sub(seed, 0)
    n = pick(lod, 10, 5, 3)
    bow = g.uniform(0.15, 0.35) * g.choice([-1, 1])
    line = [v3(length * (s - 0.5), r * 0.45 - r * 0.35 * s, bow * math.sin(math.pi * s) + 0.04 * math.sin(s * 9 + seed)) for s in np.linspace(0, 1, 11)]
    path = [on_line(line, i / n) for i in range(n + 1)]
    fat = lambda s: r * (1.18 - 0.70 * s ** 0.85)
    radii = [fat(i / n) for i in range(n + 1)]
    ends = t.tube(path, radii, pick(lod, 14, 7, 5), bark, g, 0.15, 0.07, layer=layer)
    if not roots:
        rings(t, ends[0], v3(-1, 0.05, 0), g)
    torn(t, ends[-1], unit(v3(1, 0.10, 0)), g, 0.5, bark * 0.5, lod)
    lying(t, line[::2], [fat(s) for s in np.linspace(0, 1, 6)])
    for a, b in ((0.02, 0.30), (0.36, 0.60), (0.68, 0.94)):   # la neige laisse voir le bois entre deux plaques
        s = np.linspace(a, b, 4)
        t.drift([on_line(path, k) + UP * fat(k) * 0.80 for k in s], [fat(k) * g.uniform(0.60, 0.80) for k in s], r * g.uniform(0.40, 0.65), v3(0, 0, 1), g, lod, (0, 0))
    for k in range(pick(lod, branches, branches // 2, 0)):
        s = g.uniform(0.28, 0.95)
        q = on_line(path, s)
        d = unit(v3(0.55, g.uniform(0.1, 1.3), g.choice([-1, 1]) * g.uniform(0.3, 1)))
        dead_limb(t, q, q + d * g.uniform(0.35, 1.5) * (1.2 - 0.5 * s), r * 0.17, g, lod, bark)
    if roots:   # galette arrachée : terre au milieu, racines autour
        c = path[0] - v3(0.05, 0, 0)
        for k in range(pick(lod, 15, 8, 0)):
            a = k * math.tau / pick(lod, 15, 8, 1) + g.uniform(-0.2, 0.2)
            d = v3(g.uniform(-0.45, 0.1), math.sin(a), math.cos(a))
            e = c + d * r * g.uniform(2.6, 4.8)
            e[1] = max(e[1], -0.4)
            t.tube([c, mix(c, e, 0.35) + g.normal(0, 0.05, 3), mix(c, e, 0.7) + g.normal(0, 0.09, 3), e], [r * 0.42, r * 0.26, r * 0.13, r * 0.03], pick(lod, 6, 3), mix(bark, hexa("7a5f4a"), g.random()), g, 0.4)
        m = pick(lod, 16, 9, 6)
        a = np.linspace(0, math.tau, m + 1)
        rim = 1 + 0.16 * np.sin(3 * a + 1) + 0.10 * np.sin(5 * a)
        k = np.array((0.0, 0.5, 0.85, 1.0, 0.8, 0.3))
        x = np.array((-0.20, -0.17, -0.10, 0.02, 0.13, 0.22))
        P = c + np.stack([np.broadcast_to(x[:, None], (6, m + 1)), np.sin(a) * rim * k[:, None] * r * 2.1, np.cos(a) * rim * k[:, None] * r * 2.1], -1)
        t.sheet(P, hexa("5f4d3f") * g.uniform(0.8, 1.15, (6, 1, 1)), catch=0.4, out=P - c, ring=True)
        t.dome(c + UP * r * 1.95, r * 0.9, r * 0.4, g, lod, 0, v3(0, 0, 0.4))
        t.solids.append(("boite", round(float(c[0]), 3), round(float(c[2]), 3), 0.5, round(r * 4.2, 3), 0.0, -0.5, round(float(c[1] + r * 2.1), 3)))
    return t


def fallen_branch(seed: int, lod: int, length=1.8, green=True) -> Taille:
    """Branche tombée, à demi prise dans la neige."""
    t = Taille()
    g = sub(seed, 0)
    path = [v3(-length / 2, -0.03, 0), v3(-length * 0.1, 0.09, 0.05), v3(length * 0.25, 0.07, 0.02), v3(length / 2, 0.0, -0.08)]
    if lod < 2:
        t.tube(path, [0.026, 0.020, 0.012, 0.005], pick(lod, 6, 3), BARK, g, catch=0.7)
    tile = "epicea_a" if green else "ramille"
    spine = [p + UP * 0.03 for p in (path if lod == 0 else path[::3])]
    t.card(spine, v3(0, 0.12, 1), length * (0.55 if green else 0.5), tile, NEUTRE, UP, (0, 0.3), 0.15 if lod < 2 else 0, 0.9)
    for k in range(pick(lod, 4, 2, 0)):
        sg = 1 if k % 2 else -1
        q = on_line(path, 0.2 + 0.16 * k)
        d = unit(v3(0.8, g.uniform(0.0, 0.25), sg * g.uniform(0.5, 0.9)))
        ln = length * g.uniform(0.35, 0.5)
        t.card([q, q + d * ln * 0.5 + UP * 0.02, q + d * ln - UP * 0.05], unit(np.cross(d, UP)), ln * 0.55, tile, NEUTRE * g.uniform(0.85, 1.1), UP, (0, 0.3), 0, 0.9, flip=bool(k % 2))
    t.dome(path[1] - UP * 0.03, 0.12, 0.07, g, min(lod + 1, 2), 0, v3(0.6, 0, 0))
    return t


# --- rochers ------------------------------------------------------------------

def hull(points: np.ndarray, cuts: list[tuple]) -> list[tuple]:
    """Enveloppe convexe taillée par des plans (point, normale). Renvoie des triangles."""
    bm = bmesh.new()
    for p in points:
        bm.verts.new(Vector(p))
    res = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=list({g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)}), context="VERTS")
    for co, no in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        r = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(co), plane_no=Vector(no), clear_outer=True)
        edges = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.edgeloop_fill(bm, edges=edges)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    tris = [tuple(np.array(v.co) for v in f.verts) for f in bm.faces]
    bm.free()
    return tris


def cloud(g, n: int, sx: float, sy: float, sz: float, box: float) -> np.ndarray:
    """Nuage de points entre la boule (0) et la boîte (1)."""
    p = g.normal(0, 1, (n, 3))
    p /= np.linalg.norm(p, axis=1)[:, None]
    q = p / np.abs(p).max(1)[:, None]
    return (p * (1 - box) + q * box) * np.array([sx, sy, sz]) * g.uniform(0.86, 1.0, (n, 1))


# relief : (amplitude des grandes bosses, du grain, des bancs, nombre de bancs par mètre, passes de lissage)
RELIEF = {"schiste": (0.05, 0.018, 0.050, 5.0, 1), "gneiss": (0.055, 0.020, 0.012, 2.0, 2), "calcaire": (0.045, 0.016, 0.045, 1.8, 2),
          "andesite": (0.050, 0.026, 0.010, 1.5, 2), "grauwacke": (0.050, 0.010, 0.0, 1.0, 6)}
_blocs: dict = {}


def modified(ob, kind: str, **settings):
    m = ob.modifiers.new(kind, kind)
    for k, v in settings.items():
        setattr(m, k, v)
    return m


def snapshot(ob) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Points, normales lissées et triangles de l'objet, modificateurs compris."""
    dep = bpy.context.evaluated_depsgraph_get()
    dep.update()
    me = ob.evaluated_get(dep).to_mesh()
    me.calc_loop_triangles()
    p, n = np.empty(len(me.vertices) * 3), np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", p)
    me.vertices.foreach_get("normal", n)
    f = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", f)
    return p.reshape(-1, 3), n.reshape(-1, 3), f.reshape(-1, 3)


def carve(key: tuple, parts: list, kind: str, size: float, bed, budget: int) -> dict:
    """Réunit les blocs en une seule roche, y creuse bancs, fissures et grain, puis l'allège pour chaque niveau."""
    if key in _blocs:
        return _blocs[key]
    pts = np.array([p for tris in parts for tri in tris for p in tri])
    me = bpy.data.meshes.new("bloc")
    me.from_pydata(pts.tolist(), [], np.arange(len(pts)).reshape(-1, 3).tolist())
    ob = bpy.data.objects.new("bloc", me)
    bpy.context.scene.collection.objects.link(ob)
    extent = float((pts.max(0) - pts.min(0)).max())
    big, fine, beds, rate, polish = RELIEF[kind]
    modified(ob, "REMESH", mode="VOXEL", voxel_size=max(extent / 95, 0.018))
    modified(ob, "SMOOTH", factor=0.5, iterations=polish)
    p, n, f = snapshot(ob)
    seed = (key[0] % 97) * 3.1
    amp = min(size, 1.6)
    move, tone = np.zeros(len(p)), np.zeros(len(p))
    for i, q in enumerate(p):
        v = Vector(q)
        a = noise.fractal(v * (1.1 / amp) + Vector((seed, 0, 0)), 1.0, 2.0, 4)
        b = noise.fractal(v * (6.0 / amp ** 0.5) + Vector((0, seed, 0)), 0.8, 2.1, 3)
        level = float(q @ bed) * rate + a * 0.45
        joint = abs(level - round(level)) * 2             # 0 au fond du joint
        groove = max(1 - joint / 0.30, 0.0) ** 2 * (0.55 + 0.45 * noise.noise(v * 1.7 + Vector((seed, 9, 0))))
        crack = max(1 - abs(noise.noise(v * (1.5 / amp) + Vector((3, seed, 1)))) / 0.045, 0) * (0 if kind == "grauwacke" else 1)
        move[i] = amp * (big * a + fine * b - beds * groove - 0.028 * crack)
        tone[i] = 0.46 + 0.16 * a + 0.12 * b - 0.20 * groove * (beds > 0.02) - 0.20 * crack + 0.05 * math.sin(round(level) * 2.4)
    p = p + n * move[:, None]
    ob.modifiers.clear()
    low = bpy.data.meshes.new("grain")
    low.from_pydata(p.tolist(), [], f.tolist())
    low.color_attributes.new("ton", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.repeat(tone, 4).astype(np.float32))
    ob.data = low
    out = {"bvh": BVHTree.FromPolygons(p.tolist(), f.tolist()), "box": (p.min(0), p.max(0)), "lods": []}
    from mathutils.kdtree import KDTree
    tree = KDTree(len(p))
    for i, q in enumerate(p):
        tree.insert(q, i)
    tree.balance()
    for k in (1.0, 0.22, 0.055):
        ob.modifiers.clear()
        modified(ob, "DECIMATE", ratio=min(budget * k / len(f), 1.0))
        q, m, h = snapshot(ob)
        near = np.array([tree.find(x)[1] for x in q])
        out["lods"].append((q, m, h, tone[near]))
    bpy.data.objects.remove(ob)
    _blocs[key] = out
    return out


def rock(t: Taille, block: dict, lod: int, snow: float, cell: float) -> None:
    """Pose la roche, puis son manteau : une nappe qui suit le dessus et plonge dans la pierre là où elle se redresse."""
    p, n, f, tone = block["lods"][lod]
    y0 = -0.75 - 0.25 * snow
    keep = p[f][:, :, 1].max(1) > y0
    idx = f[keep].ravel()
    t.pos.extend(p[idx])
    t.nor.extend(n[idx])
    c = np.clip(tone, 0.05, 1)
    t.col.extend(np.stack([c, c, c, np.ones_like(c)], 1)[idx])
    t.uv.extend([(-2.0, ROCK_FLEX)] * len(idx))
    t.uv2.extend([(0.0, 0.0)] * len(idx))
    if snow <= 0:
        return
    lo, hi = block["box"]
    cell = cell * pick(lod, 1, 1.8, 2.8)
    nx, nz = (max(int((hi[k] - lo[k]) / cell) + 3, 4) for k in (0, 2))
    xs, zs = np.linspace(lo[0] - cell, hi[0] + cell, nx), np.linspace(lo[2] - cell, hi[2] + cell, nz)
    H, M = np.full((nx, nz), np.nan), np.zeros((nx, nz))
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            hit = block["bvh"].ray_cast(Vector((x, hi[1] + 1, z)), Vector((0, -1, 0)))
            if hit[0] is not None:
                H[i, j] = hit[0].y
                M[i, j] = np.clip((hit[1].y - 0.60) / 0.26, 0, 1) * np.clip((hit[0].y - 0.02) / 0.10, 0, 1)
    miss = np.isnan(H)
    H[miss] = lo[1]
    pad = np.pad(H, 1, mode="edge")
    around_ = np.stack([pad[1 + a:nx + 1 + a, 1 + b:nz + 1 + b] for a in (-1, 0, 1) for b in (-1, 0, 1)])
    steep = np.maximum(H - around_.min(0), around_.max(0) - H) > 1.6 * cell
    M[steep] = 0        # au bord d'un à-pic, rien ne tient
    blur = lambda a: sum(np.pad(a, 1, mode="edge")[1 + i:nx + 1 + i, 1 + j:nz + 1 + j] * w for i, w0 in ((-1, 1), (0, 2), (1, 1)) for j, w in ((-1, w0), (0, 2 * w0), (1, w0))) / 16
    B = blur(M) if lod else blur(blur(M))
    thick = snow * np.clip((B - pick(lod, 0.30, 0.22, 0.12)) / 0.60, 0, 1) ** 0.6 - 0.07 * (1 - np.clip(B / 0.45, 0, 1))
    thick[steep] = -0.10    # le bord de la nappe plonge dans la pierre
    wave = np.array([[noise.noise(Vector((x * 1.3, z * 1.3, lo[0]))) for z in zs] for x in xs])
    y = np.where(miss, H, np.maximum(blur(H), H - 0.02) if lod else H * 0.5 + np.maximum(blur(H), H - 0.03) * 0.5) + thick * (1 + 0.25 * wave)
    y[steep] = H[steep] - 0.10
    live = (thick > 0) & ~miss
    y[~live] = H[~live] - 0.10    # hors de la neige, la nappe reste sous la pierre
    X, Z = np.meshgrid(xs, zs, indexing="ij")
    P = np.stack([X, y, Z], -1)
    # normale de la nappe entière, puis seules les cases touchées par la neige
    du, dv = np.gradient(P, axis=0), np.gradient(P, axis=1)
    N = np.cross(dv, du)
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    N[miss] = UP
    shade = SNOW_LOW + (SNOW - SNOW_LOW) * np.clip(thick / (0.5 * snow), 0, 1)[..., None]
    fat = np.maximum(thick, 0) + 0.05
    for i in range(nx - 1):
        for j in range(nz - 1):
            s = (slice(i, i + 2), slice(j, j + 2))
            high = H[s] > H[s].max() - pick(lod, 1.6, 1.5, 1.1) * cell
            if not (live[s] & high).any():
                continue
            q = P[s].copy()
            if not high.all():    # au bord d'un à-pic, le coin bas rentre sous la crête : pas de rideau, pas de trou
                crest = v3(*q[high].mean(0))
                q[~high] = crest * 0.6 + q[~high] * 0.4
                q[~high, 1] = H[s][high].min() - 0.10
            t.sheet(q, shade[s], 0.0, None, fat[s], 0.0, 1.0, N[s], UP)


def volumes(t: Taille, tris: list, slices: int) -> None:
    """Volumes durs d'un bloc : une boîte serrée par tranche de hauteur."""
    w = np.array([(a, b, 1 - a - b) for a in np.linspace(0, 1, 6) for b in np.linspace(0, 1 - a, 6)])
    p = np.concatenate([w @ np.array(tri) for tri in tris])
    top = float(p[:, 1].max())
    if top < 0.25:
        return
    for k in range(slices):
        lo, hi = top * k / slices, top * (k + 1) / slices
        q = p[(p[:, 1] >= lo - 0.02) & (p[:, 1] <= hi)][:, [0, 2]]
        if len(q) < 3:
            continue
        best = None
        for a in np.linspace(0, math.pi / 2, 19)[:-1]:
            u = q @ np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
            size, mid = u.max(0) - u.min(0), (u.max(0) + u.min(0)) / 2
            if best is None or size[0] * size[1] < best[0]:
                best = (size[0] * size[1], a, size, mid)
        _, a, size, mid = best
        x, z = mid[0] * math.cos(a) - mid[1] * math.sin(a), mid[0] * math.sin(a) + mid[1] * math.cos(a)
        t.solids.append(("boite", *(round(float(v), 3) for v in (x, z, size[0] * 0.92, size[1] * 0.92, a, -0.8 if k == 0 else lo, hi))))


def boulder(seed: int, lod: int, kind: str, size: float, tall: float = 0.8, snow: float = 0.22, pieces: int = 1) -> Taille:
    """Une famille par géologie : schiste, gneiss, calcaire, andesite, grauwacke."""
    t = Taille()
    g = sub(seed, 0)
    parts, bed = [], UP
    for k in range(pieces):
        off = v3(0, 0, 0) if k == 0 else around(g.uniform(0, 6.3)) * size * g.uniform(0.75, 1.0)
        s = size * (1 if k == 0 else g.uniform(0.35, 0.6))
        yaw = g.uniform(0, 6.3)
        rot = np.array([[math.cos(yaw), 0, math.sin(yaw)], [0, 1, 0], [-math.sin(yaw), 0, math.cos(yaw)]])
        if kind == "schiste":  # dalles feuilletées, empilées et basculées
            tilt = unit(v3(g.uniform(0.25, 0.6), 1, g.uniform(-0.25, 0.25)))
            layers = 4 if k == 0 else 2
            y, slabs = -0.55 * s, []
            for m in range(layers):
                th = s * tall * g.uniform(0.8, 1.3) / layers * 1.9
                w = 1 - 0.09 * m
                pts = cloud(g, 18, s * w * g.uniform(0.92, 1.04), th * 0.6, s * w * g.uniform(0.66, 0.76), 0.75) + v3(g.uniform(-0.07, 0.07) * s, 0, g.uniform(-0.06, 0.06) * s)
                pts += UP * (y + th * 0.5)
                pts[:, 1] += pts[:, 0] * tilt[0] * 0.5 + pts[:, 2] * tilt[2] * 0.4
                slabs.append(hull(pts @ rot.T + off, []))
                y += th * 0.60
            heart = np.array([p for slab in slabs for tri in slab for p in tri])   # comble les encoches entre dalles
            mid = heart.mean(0)
            slabs.append(hull(mid + (heart - mid) * v3(0.90, 0.97, 0.90), []))
            parts += slabs
            if lod == 0:
                volumes(t, [tri for slab in slabs for tri in slab], 3 if s * tall > 0.9 else 2)
            if k == 0:
                bed = unit(rot @ unit(v3(-tilt[0] * 0.5, 1, -tilt[2] * 0.4)))
            continue
        if kind == "gneiss":  # blocs anguleux, arêtes vives
            pts = cloud(g, 16, s, s * tall, s * g.uniform(0.7, 0.92), 0.40)
            cuts = [(unit(v3(*n)) * s * g.uniform(0.60, 0.80), unit(v3(*n))) for n in g.normal(0, 1, (7, 3)) * [1, 0.75, 1]]
            bed = unit(v3(0.5, 1, 0.3))
        elif kind == "calcaire":  # bancs épais, blocs carrés au sommet plat
            pts = cloud(g, 20, s, s * tall, s * g.uniform(0.7, 0.95), 0.8)
            cuts = [(UP * s * tall * 0.62, unit(v3(g.uniform(-0.2, 0.2), 1, g.uniform(-0.2, 0.2))))]
            cuts += [(around(a) * s * 0.82, unit(around(a) + UP * g.uniform(-0.1, 0.25))) for a in g.uniform(0, 6.3, 4)]
        elif kind == "andesite":  # lave : bloc trapu aux joints prismés
            pts = cloud(g, 26, s, s * tall, s * g.uniform(0.7, 0.95), 0.42)
            cuts = [(unit(v3(*n)) * s * g.uniform(0.66, 0.84), unit(v3(*n))) for n in g.normal(0, 1, (6, 3)) * [1, 0.7, 1]]
            bed = unit(v3(0.2, 1, 0.1))
        else:  # grauwacke et granite des Vosges : boules usées
            pts = cloud(g, 40, s, s * tall, s * g.uniform(0.75, 1.0), 0.12)
            cuts = [(unit(v3(*n)) * s * 0.84, unit(v3(*n))) for n in g.normal(0, 1, (3, 3))]
        tris = [tuple(rot @ p + off + UP * s * tall * (0.16 if kind == "andesite" else 0.30) for p in tri) for tri in hull(pts, cuts)]
        parts.append(tris)
        if lod == 0:
            volumes(t, tris, 3 if s * tall > 0.9 else 2)
        if kind == "andesite" and k == 0:  # colonnes voisines
            for m in range(3):
                a = yaw + 2.0 * m
                r = s * g.uniform(0.28, 0.4)
                h = s * tall * g.uniform(0.5, 1.10)
                c = around(a) * s * 0.80 + off
                lean = v3(g.uniform(-0.25, 0.25), 0, g.uniform(-0.25, 0.25)) * h
                col = np.array([c + around(math.tau * i / 6 + a) * r * g.uniform(0.8, 1.1) * (1 if y_ < 0 else 0.78) + (UP * -0.7 if y_ < 0 else UP * h * g.uniform(0.80, 1.0) + lean) for i in range(6) for y_ in (-1, 1)])
                parts.append(hull(col, []))
                if lod == 0:
                    volumes(t, parts[-1], 1)
    budget = int(np.clip(900 + size * 900, 1400, 3200))
    rock(t, carve((seed, kind), parts, kind, size, bed, budget), lod, snow, max(size * 0.085, 0.07))
    return t


def scree(seed: int, lod: int, kind: str, count: int = 11, spread: float = 1.7, size: float = 0.34, snow: float = 0.10, box: float | None = None) -> Taille:
    """Éboulis ou galets : petits blocs serrés qui percent la neige."""
    t = Taille()
    g = sub(seed, 0)
    box = {"schiste": 0.8, "calcaire": 0.75, "gneiss": 0.45, "andesite": 0.45}.get(kind, 0.12) if box is None else box
    flat = 0.42 if kind == "schiste" else 0.75
    parts = []
    for k in range(count):
        s = size * g.uniform(0.5, 1.5)
        c = around(k * 2.399 + g.uniform(-0.4, 0.4)) * spread * math.sqrt((k + g.uniform(0.2, 0.8)) / count) + UP * s * 0.12
        pts = cloud(g, 14, s, s * flat, s * g.uniform(0.65, 0.95), box)
        pts[:, 1] += pts[:, 0] * g.uniform(-0.3, 0.3)
        parts.append(hull(pts + c, []))
        if lod == 0:
            volumes(t, parts[-1], 1)
    rock(t, carve((seed, kind), parts, kind, size, UP, 2400), lod, snow if lod < 2 else 0, 0.095)   # de loin, la nappe ne tiendrait plus sur d'aussi petites pierres
    return t


# --- catalogue ----------------------------------------------------------------

ROCKS = ("schiste", "gneiss", "calcaire", "andesite", "grauwacke")
POUSSE = dict(dead=0, well=False)
MODELS: dict[str, tuple] = {
    "pousse_epicea_a": (conifer, dict(seed=901, h=1.9, r=0.72, trunk=0.035, base=0.02, levels=12, per=7, snow=1.2, fold=0.4, droop=0.2, **POUSSE)),
    "pousse_epicea_b": (conifer, dict(seed=917, h=1.1, r=0.55, trunk=0.028, base=0.02, levels=9, per=7, snow=1.6, snowy=1.0, fold=0.4, **POUSSE)),
    "pousse_epicea_c": (conifer, dict(seed=931, h=2.7, r=0.85, trunk=0.045, base=0.03, levels=11, per=7, lean=0.12, gaps=0.12, **POUSSE)),
    "pousse_meleze": (conifer, dict(seed=944, h=2.4, r=0.8, trunk=0.032, base=0.05, levels=10, per=6, bare=True, wide=0.42, layer="vieille", tint=np.array([0.56, 0.52, 0.47]), snowy=0.3, **POUSSE)),
    "pousse_pin": (pine, dict(seed=958, h=1.7, r=0.60, trunk=0.045, boughs=13, sub=1, tuft=0.36, base=0.08, well=False)),
    "arbuste_givre_a": (shrub, dict(seed=11, h=1.5, stems=10)),
    "arbuste_givre_b": (shrub, dict(seed=23, h=0.9, stems=9, spread=1.1)),
    "arbuste_givre_c": (shrub, dict(seed=37, h=2.3, stems=8, forks=6, spread=0.6, thick=0.020)),
    "arbuste_sorbier": (shrub, dict(seed=41, h=2.6, stems=6, forks=6, spread=0.75, thick=0.018, bark=hexa("857b72"), berries=hexa("a5301f"))),
    "arbuste_hetre": (shrub, dict(seed=59, h=1.6, stems=7, forks=6, bark=hexa("858078"), leaf=hexa("9c6a42"))),
    "rhododendron_a": (cushion, dict(seed=61, h=0.62, r=0.95, n=26)),
    "rhododendron_b": (cushion, dict(seed=73, h=0.42, r=0.70, n=22, tint=np.array([0.54, 0.47, 0.43]))),
    "genevrier_a": (cushion, dict(seed=83, h=0.55, r=1.25, n=30, tile="genevrier", spread=1.3)),
    "genevrier_b": (cushion, dict(seed=97, h=0.8, r=0.75, n=22, tile="genevrier", spread=0.6)),
    "myrtille": (cushion, dict(seed=101, h=0.30, r=0.62, n=30, tint=np.array([0.62, 0.38, 0.38]), snow=0.4)),
    "armoise_a": (cushion, dict(seed=109, h=0.7, r=0.62, n=20, tile="genevrier", tint=np.array([0.62, 0.60, 0.57]), snow=0.5)),
    "armoise_b": (cushion, dict(seed=127, h=0.5, r=0.8, n=22, tile="genevrier", tint=np.array([0.60, 0.58, 0.54]), snow=0.6)),
    "herbe_a": (tussock, dict(seed=131, h=0.6)),
    "herbe_b": (tussock, dict(seed=149, h=0.40, r=0.16, spread=0.9, bend=0.35, tint=np.array([0.48, 0.45, 0.43]))),
    "herbe_c": (tussock, dict(seed=157, h=0.95, n=6, spread=0.35, wide=0.75, tint=np.array([0.55, 0.53, 0.48]))),
    "sasa_a": (sasa, dict(seed=163, h=1.0)),
    "sasa_b": (sasa, dict(seed=179, h=0.7, n=13, r=0.6)),
    "sasa_c": (sasa, dict(seed=191, h=1.35, n=10)),
    "souche_coupee": (stump, dict(seed=201)),
    "souche_eclatee": (stump, dict(seed=211, h=1.5, r=0.33, cut=False, snow=0.55)),
    "souche_vieille": (stump, dict(seed=223, h=0.45, r=0.5, bark=hexa("8f8279"))),
    "tronc_couche_a": (log, dict(seed=231, length=6.0)),
    "tronc_couche_b": (log, dict(seed=241, length=8.5, r=0.34, roots=True, branches=8)),
    "tronc_couche_c": (log, dict(seed=251, length=4.2, r=0.2, branches=6, bark=hexa("c4b9aa"), layer="bouleau")),
    "chandelle_a": (shards, dict(seed=281, h=5.2, r=0.45)),
    "chandelle_b": (shards, dict(seed=287, h=3.2, r=0.55, jag=0.7)),
    "chablis": (windfall, dict(seed=293)),
    "berge_galets_a": (scree, dict(seed=401, kind="grauwacke", count=11, spread=1.3, size=0.36)),
    "berge_galets_b": (scree, dict(seed=409, kind="grauwacke", count=6, spread=1.0, size=0.55)),
    "berge_roseaux": (reeds, dict(seed=419)),
    "berge_carex": (tussock, dict(seed=431, h=0.7, n=9, r=0.22, spread=1.0, bend=0.45, tint=np.array([0.44, 0.45, 0.37]))),
    "branche_verte": (fallen_branch, dict(seed=261)),
    "branche_seche": (fallen_branch, dict(seed=271, length=2.3, green=False)),
}
for i, k in enumerate(ROCKS):
    MODELS |= {
        f"roc_{k}_a": (boulder, dict(seed=300 + 40 * i, kind=k, size=0.85, tall=0.7, snow=0.16)),
        f"roc_{k}_b": (boulder, dict(seed=307 + 40 * i, kind=k, size=1.5, tall=0.85, snow=0.24, pieces=2)),
        f"roc_{k}_c": (boulder, dict(seed=313 + 40 * i, kind=k, size=2.6, tall=0.9, snow=0.34, pieces=3)),
        f"roc_{k}_d": (boulder, dict(seed=321 + 40 * i, kind=k, size=1.3, tall=1.5, snow=0.26, pieces=2)),
        f"eboulis_{k}_a": (scree, dict(seed=331 + 40 * i, kind=k)),
        f"eboulis_{k}_b": (scree, dict(seed=337 + 40 * i, kind=k, count=7, spread=1.2, size=0.5)),
    }


def make(name: str, lod: int) -> Taille:
    fn, options = MODELS[name]
    options = dict(options)
    return fn(options.pop("seed"), lod, **options)
