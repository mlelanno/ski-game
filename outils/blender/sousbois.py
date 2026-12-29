"""Sous-bois, bois mort et rochers. Les rochers suivent la géologie de chaque station."""
from __future__ import annotations

import math

import bmesh
import numpy as np
from mathutils import Vector

from arbres import BARK, DEEP, SNOW, SNOW_LOW, conifer, on_line, pad, pine, snow_block, sub
from taille import Taille, UP, around, hexa, mix, unit, v3

ROCK_FLEX = 2.0


# --- plantes ------------------------------------------------------------------

def shrub(seed: int, lod: int, h=1.2, stems=9, forks=4, col=hexa("6d5560"), tip=hexa("dbe5f8"), spread=0.8, thick=0.028, leaf=None, berries=None, snow=0.5) -> Taille:
    """Arbuste : tiges arquées, ramilles givrées aux pointes, petits paquets de neige dans les fourches."""
    t = Taille()
    n = stems if lod == 0 else max(stems // 2, 4)
    for i in range(n):
        g = sub(seed, i)
        a = i * 2.399 + g.uniform(-0.3, 0.3)
        lean = spread * g.uniform(0.35, 1.1)
        top = around(a) * h * lean + UP * h * g.uniform(0.7, 1.1)
        root = around(a) * 0.08 - UP * 0.1
        knee = mix(root, top, 0.55) + UP * h * 0.16
        w = thick * (1 if lod == 0 else 2.0)
        t.spike(root, knee, w, col, (0, 0.4))
        t.spike(mix(root, knee, 0.85), top, w * 0.8, mix(col, tip, 0.45), (0.3, 1), 0.7)
        for k in range(forks if lod == 0 else 2):
            s = g.uniform(0.35, 0.95)
            q = mix(root, knee, s * 1.6) if s < 0.6 else mix(knee, top, (s - 0.6) * 2.2)
            d = unit(around(a + g.uniform(-1.3, 1.3)) + UP * g.uniform(0.3, 1.2))
            e = q + d * h * g.uniform(0.22, 0.45)
            side = unit(np.cross(d, UP)) * (0.02 if lod == 0 else 0.06) * (h ** 0.5)
            nn = unit(UP + d * 0.5)
            t.tri(q - side, q + side, e, [col, col, tip], 0.8, normal=nn, flex=(0.4, 0.4, 1))
            for m in range(2 if lod == 0 else 0):  # pointes de givre
                f = mix(q, e, g.uniform(0.4, 0.9))
                e2 = f + unit(d + g.normal(0, 0.7, 3)) * h * 0.16
                t.tri(f - side, f + side, e2, [mix(col, tip, 0.5)] * 2 + [tip], 0.9, normal=nn, flex=(0.6, 0.6, 1))
            if leaf is not None:
                for m in range(3 if lod == 0 else 1):
                    c = mix(q, e, g.uniform(0.3, 1))
                    r = g.uniform(0.05, 0.09) * (1 if lod == 0 else 1.8)
                    x1 = unit(g.normal(0, 1, 3)) * r
                    t.tri(c - x1, c + x1, c + unit(g.normal(0, 1, 3) + UP) * r * 2.2, leaf * g.uniform(0.75, 1.2), 0.5, normal=nn, flex=(0.7, 0.7, 1))
            if berries is not None and lod == 0 and g.random() < 0.5:
                for m in range(3):
                    c = e + g.normal(0, 0.05, 3)
                    t.spike(c, c - UP * 0.07, 0.035, berries * g.uniform(0.85, 1.1), (1, 1), 0.2)
        if g.random() < snow:
            clump(t, knee + UP * 0.02, h * g.uniform(0.10, 0.17), g, 5 if lod == 0 else 4)
    return t


def clump(t: Taille, c: np.ndarray, r: float, g, n: int = 6, tall: float = 0.6) -> None:
    snow_block(t, c, r, r * tall * 0.8, g, n, 0.3)


def cushion(seed: int, lod: int, h=0.6, r=0.9, blades=70, dark=hexa("2c4a3a"), lit=hexa("5d7f55"), accent=None, blade=0.16, snow=0.65, up=0.7) -> Taille:
    """Coussin feuillu (rhododendron, genévrier, myrtille, armoise) : lames serrées sur un dôme bosselé, neige par plaques."""
    t = Taille()
    n = int(blades * 1.7) if lod == 0 else blades // 2
    k = 0.72 if lod == 0 else 1.25
    phase = sub(seed, 1).uniform(0, 6.3, 3)
    dome = lambda a, u: r * (1 + 0.22 * math.sin(2 * a + phase[0]) + 0.13 * math.sin(3 * a + phase[1])) * u
    for i in range(n):
        g = sub(seed, 2, i)
        u = math.sqrt((i + 0.5) / n)
        a = i * 2.39996 + g.uniform(-0.2, 0.2)
        q = around(a) * dome(a, u)
        y = h * (1 - u ** 2.4) * (0.8 + 0.25 * math.sin(a * 3 + phase[2] + u * 4))
        base = q * 0.86 + UP * (y * 0.72 - 0.04)
        d = unit(around(a) * (0.35 + u) + UP * up * g.uniform(0.6, 1.4) + g.normal(0, 0.22, 3))
        s = unit(np.cross(d, UP + 0.01)) * blade * 0.36 * k
        tip = base + d * blade * k * g.uniform(1.0, 1.8) + UP * y * 0.25
        c1 = mix(dark, lit, g.uniform(0.35, 1))
        if accent is not None and g.random() < 0.22:
            c1 = accent * g.uniform(0.85, 1.15)
        nn = unit(around(a) * u * 0.9 + UP * 0.8)
        c0, mid = mix(DEEP, dark, 0.35 + 0.65 * y / h), mix(base, tip, 0.45)
        t.tri(base, mid + s * 1.5, tip, [c0, mix(c0, c1, 0.6), c1], 0.7, normal=nn, flex=(0.1, 0.2, 0.5), facing=UP)
        t.tri(base, mid - s * 1.5, tip, [c0, mix(c0, c1, 0.3), c1 * 0.85], 0.7, normal=unit(nn + s * 3), flex=(0.1, 0.2, 0.5), facing=UP)
    g = sub(seed, 3)
    for i in range(5 if lod == 0 else 2):
        if g.random() < snow:
            a, u = g.uniform(0, 6.3), g.uniform(0, 0.75)
            q = around(a) * dome(a, u) + UP * h * (1 - u ** 2.4) * 0.92
            clump(t, q, r * g.uniform(0.2, 0.38), g, 6 if lod == 0 else 4, 0.42)
    return t


def tussock(seed: int, lod: int, h=0.55, n=22, col=hexa("b98d4e"), tip=hexa("ead6a4"), droop=0.5, width=0.018) -> Taille:
    """Touffe d'herbes sèches qui perce la neige."""
    t = Taille()
    k = n if lod == 0 else n // 3
    for i in range(k):
        g = sub(seed, i)
        a = g.uniform(0, math.tau)
        root = around(g.uniform(0, 6.3)) * g.uniform(0, 0.13) - UP * 0.05
        ln = h * g.uniform(0.6, 1.25)
        mid = root + around(a) * ln * (0.10 + 0.22 * droop) + UP * ln * 0.60
        end = mid + around(a) * ln * droop * g.uniform(0.35, 0.8) + UP * ln * g.uniform(0.05, 0.50) * (1.2 - 0.6 * droop)
        s = unit(np.cross(around(a), UP)) * width * (1 if lod == 0 else 1.8)
        c0, c1 = col * g.uniform(0.8, 1.1), mix(col, tip, g.uniform(0.4, 1))
        nn = unit(UP + around(a) * 0.4)
        t.tri(root - s, root + s, mid + s * 0.6, [c0, c0, c1], 0.4, normal=nn, flex=(0, 0, 0.6))
        t.tri(root - s, mid + s * 0.6, mid - s * 0.6, [c0, c1, c1], 0.4, normal=nn, flex=(0, 0.6, 0.6))
        t.tri(mid - s * 0.6, mid + s * 0.6, end, [c1, c1, tip], 0.6, normal=nn, flex=(0.6, 0.6, 1))
    return t


def sasa(seed: int, lod: int, h=1.0, stems=9, leaves=6) -> Taille:
    """Bambou nain de Hokkaido : larges feuilles étagées au liseré pâle."""
    t = Taille()
    for i in range(stems if lod == 0 else stems // 2):
        g = sub(seed, i)
        a = i * 2.399
        root = around(a) * g.uniform(0.05, 0.45) - UP * 0.1
        top = root + around(a) * h * g.uniform(0.1, 0.4) + UP * h * g.uniform(0.55, 1.05)
        t.spike(root, top, 0.014 if lod == 0 else 0.03, hexa("7f8a4c"), (0, 0.6))
        for k in range(leaves if lod == 0 else 3):
            b = a + k * 2.2 + g.uniform(-0.4, 0.4)
            q = mix(root, top, 0.45 + 0.55 * k / max(leaves - 1, 1))
            ln, w = h * g.uniform(0.30, 0.46), 0.055 * (1 if lod == 0 else 1.7) * h ** 0.5
            d = around(b)
            s = unit(np.cross(d, UP)) * w
            mid = q + d * ln * 0.5 + UP * ln * 0.18
            end = q + d * ln - UP * ln * g.uniform(0.05, 0.45)
            c0, c1, edge = hexa("4d6f3b") * g.uniform(0.85, 1.1), hexa("86a25a") * g.uniform(0.85, 1.12), hexa("e4dfae")
            for sg in (-1, 1):
                nn = unit(UP + s * sg * 6)
                t.tri(q, mid + s * sg - UP * w * 0.4, mid, [c0, edge, c1], 0.9, normal=nn, flex=(0.5, 0.8, 0.8), facing=UP)
                t.tri(mid, mid + s * sg - UP * w * 0.4, end, [c1, edge, edge], 0.9, normal=nn, flex=(0.8, 0.8, 1), facing=UP)
            if g.random() < 0.4:
                clump(t, mid, w * 1.4, g, 4, 0.5)
    return t


# --- bois mort ----------------------------------------------------------------

def ragged(t: Taille, c: np.ndarray, axis: np.ndarray, r: float, g, n: int, length: float) -> None:
    for k in range(n):
        q = c + unit(np.cross(axis, around(k * math.tau / n + 0.3))) * r * 0.75
        t.spike(q - axis * 0.12, q + axis * length * g.uniform(0.3, 1.2), r * 0.42, mix(hexa("c39563"), hexa("7c5a4a"), g.random()), (0, 0), 0.4)


def rings(t: Taille, rim: list[np.ndarray], axis: np.ndarray, g, wood=hexa("d3a56c")) -> None:
    """Coupe franche posée sur le bord du fût : aubier clair, cerne sombre, coeur."""
    n, c = len(rim), sum(rim) / len(rim)
    loops = [[mix(c, q, k) + axis * d for q in rim] for k, d in ((1.0, 0.0), (0.84, 0.012), (0.52, 0.016), (0.42, 0.018))]
    for lo, hi, col in zip(loops, loops[1:], (wood * 0.70, wood, wood * 0.78)):
        for i in range(n):
            j = (i + 1) % n
            t.quad(lo[i], lo[j], hi[j], hi[i], col * g.uniform(0.92, 1.06), catch=0.4, facing=axis)
    for i in range(n):
        t.tri(loops[-1][i], loops[-1][(i + 1) % n], c + axis * 0.02, wood * g.uniform(0.92, 1.05), 0.4, facing=axis)


def torn(t: Taille, rim: list[np.ndarray], axis: np.ndarray, g, length: float, bark: np.ndarray, wood=hexa("cf9d68")) -> None:
    """Bois rompu : la paroi se prolonge en esquilles, hautes d'un côté, presque rien de l'autre."""
    n, c = len(rim), sum(rim) / len(rim)
    high = g.uniform(0, math.tau)
    tops = [length * (0.10 + 0.90 * max(math.cos(math.tau * i / n - high), 0) ** 1.6) * g.uniform(0.55, 1.2) for i in range(n)]
    for i in range(n):
        a, b = rim[i], rim[(i + 1) % n]
        out = (a + b) / 2 - c
        tip = mix(a, b, g.uniform(0.2, 0.8)) + axis * tops[i] - out * 0.12
        heart = c - axis * 0.06
        t.tri(a, b, tip, [bark, bark, mix(bark, wood, 0.6)], 0.2, facing=out)
        t.tri(a - out * 0.10, b - out * 0.10, tip - out * 0.05, wood * g.uniform(0.85, 1.05), 0.2, facing=-out)
        t.tri(a, b, heart, wood * g.uniform(0.6, 0.8), 0.4, facing=axis)
        if i % 3 == 0:
            q = mix(c, (a + b) / 2, 0.45)
            t.spike(q - axis * 0.08, q + axis * tops[i] * 0.8, math.sqrt(float(out @ out)) * 0.2, wood * g.uniform(0.8, 1.0), (0, 0), 0.2)


def barked(t: Taille, path: list[np.ndarray], radii: list[float], sides: int, bark: np.ndarray, g, wood=hexa("a87a55"), bald: float = 0.06) -> list[list[np.ndarray]]:
    """Fût à l'écorce en lanières : crêtes claires, sillons sombres, plaques arrachées sur le bois."""
    ribs = g.uniform(0.0, 1.0, sides)

    def paint(i, j, k):
        if k.random() < bald:
            return wood * k.uniform(0.8, 1.05)
        return mix(bark * 0.62, bark * 1.45 + 0.05, float(np.clip(0.75 * ribs[j] + 0.35 * k.random(), 0, 1)))

    return t.tube(path, radii, sides, bark, g, catch=0.12, rough=0.13, paint=paint)


def stump(seed: int, lod: int, h=0.7, r=0.36, cut=True, snow=1.0, bark=hexa("74554a")) -> Taille:
    """Souche : grosses racines, écorce en lanières, coupe claire à cernes ou éclatée, neige posée de côté."""
    t = Taille()
    g = sub(seed, 0)
    n = 11 if lod == 0 else 6
    lean = v3(g.uniform(-0.06, 0.06), 0, g.uniform(-0.06, 0.06))
    path = [v3(0, -0.25, 0), v3(0, 0.10, 0), lean * 0.5 + UP * h * 0.45, lean + UP * h]
    rim = barked(t, path, [r * 1.75, r * 1.28, r * 1.0, r * 0.94], n, bark, g)[-1]
    for k in range(6 if lod == 0 else 3):
        a = k * math.tau / 6 + g.uniform(-0.35, 0.35)
        ln = r * g.uniform(2.2, 3.6)
        barked(t, [around(a) * r * 0.62 + UP * h * 0.34, around(a) * ln * 0.55 + UP * 0.10, around(a + g.uniform(-0.4, 0.4)) * ln - UP * 0.22],
               [r * 0.42, r * 0.28, r * 0.06], 5 if lod == 0 else 3, bark, g, bald=0.04)
    if cut:
        rings(t, rim, UP, g)
    else:
        torn(t, rim, UP, g, h * 0.55, bark)
    if snow:
        side = around(g.uniform(0, 6.3))
        snow_block(t, path[-1] + side * r * 0.24 - UP * 0.03, r * (0.72 if cut else 0.5) * min(snow, 1.0), r * 0.34, g, 8 if lod == 0 else 5, 0)
        for k in range(3 if lod == 0 else 1):
            snow_block(t, around(g.uniform(0, 6.3)) * r * 1.55 + UP * 0.05, r * g.uniform(0.35, 0.6), r * 0.26, g, 6, 0)
    return t


def shards(seed: int, lod: int, h=5.0, r=0.6, count=7, lean=0.12, split=0.3, bark=hexa("6f4b3e"), inner=hexa("b9824f"), snow=1.0) -> Taille:
    """Chandelle : grand tronc éclaté en esquilles, écorce sombre dehors et bois clair dedans. Repère de forêt."""
    t = Taille()
    g = sub(seed, 0)
    axis = around(g.uniform(0, 6.3)) * lean
    for k in range(count):
        a = math.tau * k / count
        out, side = around(a), around(a + math.pi / 2)
        top = h * g.choice([0.28, 0.45, 0.65, 0.85, 1.0]) * g.uniform(0.85, 1.1) if k else h
        w = r * math.tan(math.pi / count) * 1.12
        steps = 4 if lod == 0 else 2
        rows = []
        for i in range(steps + 1):
            s = i / steps
            y = top * s
            flare = 1 + 0.75 * max(1 - y / (h * 0.16), 0)
            thin = 1 - 0.30 * y / h
            c = axis * y + out * (r * flare * thin + split * r * (s ** 2) * g.uniform(0.6, 1.2)) + UP * (y - (0.35 if i == 0 else 0))
            half = w * flare * thin * (1 - s ** 2.2) * g.uniform(0.85, 1.1) + 0.015
            rows.append((c - side * half, c + side * half, c + out * half * 0.30, c - out * (r * 0.62 * (1 - s ** 1.6) + 0.02)))
        for i in range(steps):
            (l0, r0, o0, n0), (l1, r1, o1, n1) = rows[i], rows[i + 1]
            shade = 0.62 + 0.38 * min((i + 1) / steps * top / 1.2, 1)  # ombre de contact au pied
            t.quad(l0, o0, o1, l1, mix(bark, bark * 1.55, g.random()) * shade, catch=0.35, facing=out - side * 0.5)
            t.quad(o0, r0, r1, o1, mix(bark, bark * 1.55, g.random()) * shade, catch=0.35, facing=out + side * 0.5)
            t.quad(l0, n0, n1, l1, mix(inner, bark, g.uniform(0.1, 0.5)) * shade, catch=0.2, facing=-out - side * 0.4)
            t.quad(n0, r0, r1, n1, mix(inner, bark, g.uniform(0.0, 0.4)) * shade, catch=0.2, facing=-out + side * 0.4)
        if snow and lod == 0 and top < h * 0.7:
            snow_block(t, rows[-2][2] - out * w * 0.5 + UP * 0.05, w * 1.2, w * 0.7, g, 6, 0)
    for k in range(6 if lod == 0 else 4):  # contreforts et racines
        a = k * math.tau / 6 + g.uniform(-0.3, 0.3)
        ln = r * g.uniform(2.0, 3.6)
        t.tube([around(a) * r * 0.9 + UP * h * 0.10, around(a) * ln * 0.6 + UP * 0.12, around(a + 0.25) * ln - UP * 0.35], [r * 0.36, r * 0.24, r * 0.06], 4 if lod == 0 else 3, bark * 0.95, g, catch=0.9)
    if snow:
        for k in range(3 if lod == 0 else 1):
            snow_block(t, around(g.uniform(0, 6.3)) * r * 1.35 + UP * 0.12, r * 0.6, r * 0.45, g, 7, 0)
    return t


def windfall(seed: int, lod: int, length=9.0, r=0.42, rise=3.2, bark=hexa("6f4b3e")) -> Taille:
    """Arbre rompu, encore accroché à sa souche : le fût retombe en oblique, neige épaisse sur le dos."""
    t = shards(seed, lod, h=rise * 1.18, r=r * 1.25, count=6, lean=0.05, split=0.15, bark=bark)
    g = sub(seed, 90)
    n = 6 if lod == 0 else 3
    a, b = v3(0, rise, 0), v3(length, -0.3, g.uniform(-1.2, 1.2))
    path = [mix(a, b, i / n) + UP * math.sin(math.pi * i / n) * 0.35 for i in range(n + 1)]
    radii = [r * (1.05 - 0.62 * i / n) for i in range(n + 1)]
    paint = lambda i, j, k: mix(bark, bark * 1.6 + 0.03, k.random() if j % 2 else 0.1)
    t.tube(path, radii, 7 if lod == 0 else 4, bark, g, catch=0.3, paint=paint)
    ragged(t, path[0], v3(-0.8, 0.5, 0), r, g, 7 if lod == 0 else 3, 1.0)
    pad(t, [p + UP * q * 0.78 for p, q in zip(path, radii)], [q * 0.9 for q in radii], r * 0.62, unit(v3(1, 0, 0)), g, lod)
    for k in range(9 if lod == 0 else 4):
        q = on_line(path, g.uniform(0.35, 0.97))
        d = unit(v3(g.uniform(0.1, 0.8), g.uniform(-0.5, 0.9), g.choice([-1, 1]) * g.uniform(0.4, 1)))
        e = q + d * g.uniform(0.7, 2.0)
        t.tube([q, mix(q, e, 0.5) + UP * 0.08, e], [0.08, 0.05, 0.012], 3, bark * 1.25, g, catch=0.9, flex=(0, 0.2))
        if lod == 0:
            for m in range(2):
                f = mix(q, e, 0.4 + 0.3 * m)
                t.spike(f, f + unit(d + g.normal(0, 0.6, 3)) * 0.6, 0.025, bark * 1.4, (0.1, 0.4))
    return t


def pebbles(seed: int, lod: int, count: int = 9, spread: float = 1.3, size: float = 0.42) -> Taille:
    """Galets de berge, ronds, chacun sous sa calotte."""
    t = Taille()
    g = sub(seed, 0)
    for k in range(count if lod == 0 else count // 2):
        s = size * g.uniform(0.4, 1.35)
        c = around(g.uniform(0, 6.3)) * spread * math.sqrt(g.random()) + UP * s * 0.1
        pts = cloud(g, 20 if lod == 0 else 10, s, s * 0.6, s * g.uniform(0.7, 0.95), 0.05)
        stone(t, hull(pts + c, [], 0), g, s * 0.30, 0.0, g.uniform(-0.18, 0.0), UP)
    return t


def reeds(seed: int, lod: int, h=1.5, n=20) -> Taille:
    """Roseaux secs de berge : tiges droites, plumeaux et lames cassées."""
    t = tussock(seed, lod, h * 0.75, n, hexa("a98250"), hexa("e4cf9c"), 0.35, 0.022)
    for i in range(n // 2 if lod == 0 else n // 5):
        g = sub(seed, 50, i)
        root = around(g.uniform(0, 6.3)) * g.uniform(0, 0.35) - UP * 0.2
        top = root + UP * h * g.uniform(0.8, 1.25) + g.normal(0, 0.10, 3) * v3(1, 0, 1)
        t.spike(root, top, 0.013 if lod == 0 else 0.03, hexa("c2a06a"), (0, 0.8))
        d = unit(v3(g.normal(), 0.8, g.normal()))
        t.spike(top - UP * 0.10, top + d * h * 0.22, 0.045 if lod == 0 else 0.07, hexa("8a6148") * g.uniform(0.9, 1.3), (0.8, 1), 0.8)
    return t


def log(seed: int, lod: int, length=5.0, r=0.27, roots=False, branches=5, bark=hexa("74554a")) -> Taille:
    """Tronc couché : fût rond qui s'affine et s'arque, coupe claire ou galette de racines, neige par plaques sur le dos."""
    t = Taille()
    g = sub(seed, 0)
    n = 8 if lod == 0 else 4
    bow, lift = g.uniform(0.25, 0.5) * g.choice([-1, 1]), g.uniform(0.02, 0.10)
    path = [v3(length * (i / n - 0.5), r * 0.62 + lift * length * (i / n) ** 2 + 0.05 * r * math.sin(i * 1.7 + seed), bow * math.sin(math.pi * i / n) + g.normal(0, 0.03)) for i in range(n + 1)]
    radii = [r * (1.28 - 0.86 * (i / n) ** 0.85) * g.uniform(0.94, 1.08) for i in range(n + 1)]
    ends = barked(t, path, radii, 10 if lod == 0 else 6, bark, g)
    back = v3(-1, 0.05, 0)
    if not roots:
        rings(t, ends[0], back, g)
    torn(t, ends[-1], unit(v3(1, 0.12, 0)), g, 0.6, bark)
    spans = [(0, 3), (3, 5), (6, 8)] if lod == 0 else [(0, 2), (2, 4)]
    for a, b in spans:  # la neige laisse voir le bois entre deux plaques
        idx = range(a, b + 1)
        pts = [path[i] + UP * radii[i] * 0.84 + v3(0.0, 0, g.uniform(-0.2, 0.2) * radii[i]) for i in idx]
        pad(t, pts, [radii[i] * g.uniform(0.55, 0.78) for i in idx], r * g.uniform(0.38, 0.62), v3(1, 0, 0), g, lod)
    for k in range(branches if lod == 0 else branches // 2):
        s = g.uniform(0.28, 0.95)
        q = on_line(path, s)
        d = unit(v3(0.55, g.uniform(0.1, 1.3), g.choice([-1, 1]) * g.uniform(0.3, 1)))
        e = q + d * g.uniform(0.35, 1.7) * (1.2 - 0.5 * s)
        t.tube([q, mix(q, e, 0.55) + UP * 0.05, e], [r * 0.26, r * 0.17, 0.012], 4 if lod == 0 else 3, bark * 1.1, g, catch=0.6, flex=(0, 0.2))
        if lod == 0:
            for m in range(2):
                f = mix(q, e, g.uniform(0.35, 0.8))
                t.spike(f, f + unit(d + g.normal(0, 0.6, 3)) * g.uniform(0.2, 0.6), 0.022, bark * 1.35, (0.1, 0.4))
    if roots:
        c = path[0] - v3(0.08, 0, 0)
        for k in range(13 if lod == 0 else 6):
            a = k * math.tau / (13 if lod == 0 else 6) + g.uniform(-0.2, 0.2)
            d = v3(g.uniform(-0.45, 0.1), math.sin(a), math.cos(a))
            e = c + d * r * g.uniform(2.2, 5.0)
            e[1] = max(e[1], -0.2)
            t.tube([c, mix(c, e, 0.5) + g.normal(0, 0.09, 3), e], [r * 0.48, r * 0.26, r * 0.05], 4 if lod == 0 else 3, mix(bark, hexa("8a6248"), g.random()), g, catch=0.5)
        disc = [c + v3(-0.05, math.sin(a) * r * 2.0, math.cos(a) * r * 2.0) * g.uniform(0.75, 1.25) for a in np.linspace(0, math.tau, 10)[:-1]]
        for k in range(9):
            t.tri(c - v3(0.24, 0, 0), disc[k], disc[(k + 1) % 9], hexa("7a5744") * g.uniform(0.75, 1.2), 0.3, facing=v3(-1, 0, 0))
            t.tri(c + v3(0.22, 0, 0), disc[k], disc[(k + 1) % 9], hexa("5f4438") * g.uniform(0.8, 1.2), 0.3, facing=v3(1, 0, 0))
        clump(t, c + UP * r * 1.9, r * 0.95, g, 7, 0.5)
    return t


def fallen_branch(seed: int, lod: int, length=1.8, green=True) -> Taille:
    """Branche tombée, à demi prise dans la neige."""
    t = Taille()
    g = sub(seed, 0)
    path = [v3(-length / 2, 0.02, 0), v3(0, 0.16, 0.05), v3(length / 2, 0.05, -0.08)]
    t.tube(path, [0.05, 0.035, 0.012], 4 if lod == 0 else 3, BARK * 1.2, g, catch=0.9)
    n = 7 if lod == 0 else 4
    for k in range(n):
        s = (k + 0.7) / n
        q = on_line(path, s)
        for sg in (-1, 1):
            e = q + v3(0.32 * length * 0.4, g.uniform(-0.08, 0.14), sg * length * 0.24 * (1.15 - s) * g.uniform(0.7, 1.3))
            w = v3(0.07 if green else 0.02, 0, 0) * (1.6 if lod else 1)
            col = [hexa("1f4a48"), hexa("1f4a48"), hexa("3f7566") * g.uniform(0.85, 1.2)] if green else [BARK * 1.2, BARK * 1.2, hexa("a08078")]
            t.tri(q - w, q + w, e, col, 0.9, normal=unit(UP + v3(0, 0, sg * 0.3)), flex=(0, 0, 0.3), facing=UP)
    return t


# --- rochers ------------------------------------------------------------------

def hull(points: np.ndarray, cuts: list[tuple], detail: int = 0) -> list[tuple]:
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
    bmesh.ops.dissolve_limit(bm, angle_limit=0.10, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    if detail:
        bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.5], cuts=detail, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    tris = [tuple(np.array(v.co) for v in f.verts) for f in bm.faces]
    bm.free()
    return tris


def stone(t: Taille, tris: list[tuple], g, snow: float, seams: float = 0.0, tone: float = 0.0, tilt=UP, low: float = 0.35) -> None:
    """Peint un bloc et le coiffe de neige épaisse là où une face regarde le ciel."""
    ys = [p[1] for tri in tris for p in tri]
    lo, hi = min(ys), max(ys)
    center = sum(sum(tri) for tri in tris) / (3 * len(tris))
    tops, edges = [], {}
    key = lambda p: tuple(np.round(p, 3))
    for tri in tris:
        n = unit(np.cross(tri[1] - tri[0], tri[2] - tri[0]))
        mid = sum(tri) / 3
        if n @ (mid - center) < 0:
            n = -n
        band = math.sin((mid @ tilt) * 9.0) * seams  # litage ou schistosité
        v = 0.42 + tone + band + g.uniform(-0.16, 0.16) + 0.16 * n[1]
        cols = [np.full(3, np.clip(v + 0.16 * (p[1] - lo) / max(hi - lo, 0.1) - 0.10, 0.05, 1)) for p in tri]
        up = n[1] > 0.62 and mid[1] > lo + (hi - lo) * low
        t.tri(*tri, cols, 1.0, normal=n, flex=(ROCK_FLEX,) * 3, facing=n)
        if up and snow > 0:
            tops.append((tri, n))
            for a, b in ((0, 1), (1, 2), (2, 0)):
                e = tuple(sorted((key(tri[a]), key(tri[b]))))
                edges[e] = edges.get(e, 0) + 1
    rim = {k for e, c in edges.items() if c == 1 for k in e}
    lift, fat = {}, {}
    for tri, _ in tops:
        for p in tri:
            k = key(p)
            if k not in lift:
                h = snow * (0.42 if k in rim else 1.0) * g.uniform(0.8, 1.25)
                out = unit(v3(*(p - center)) * v3(1, 0, 1)) * (snow * 0.22 if k in rim else 0)
                lift[k], fat[k] = p + UP * h + out, h
    for tri, n in tops:
        ks = [key(p) for p in tri]
        top = [lift[k] for k in ks]
        c = sum(top) / 3 + UP * snow * 0.22
        h = sum(fat[k] for k in ks) / 3 + snow * 0.22
        for a, b in ((0, 1), (1, 2), (2, 0)):
            na = [unit(UP * 1.3 + unit((q - center) * v3(1, 0, 1)) * (0.75 if k in rim else 0.15)) for q, k in ((top[a], ks[a]), (top[b], ks[b]))]
            t.tri(top[a], top[b], c, [SNOW if ks[a] not in rim else mix(SNOW, SNOW_LOW, 0.4), SNOW if ks[b] not in rim else mix(SNOW, SNOW_LOW, 0.4), SNOW], 1.0,
                  normal=[*na, UP], snow=(fat[ks[a]] + 0.04, fat[ks[b]] + 0.04, h + 0.04), facing=UP)
            if ks[a] in rim and ks[b] in rim and edges.get(tuple(sorted((ks[a], ks[b])))) == 1:  # tranche du manteau
                pa, pb = tri[a] - UP * 0.03, tri[b] - UP * 0.03
                out = unit(((pa + pb) / 2 - center) * v3(1, 0, 1))
                nn = unit(out + UP * 0.25)
                t.tri(pa, pb, top[b], [SNOW_LOW, SNOW_LOW, mix(SNOW, SNOW_LOW, 0.3)], 1.0, normal=nn, snow=(0.02, 0.02, fat[ks[b]] + 0.04), facing=out)
                t.tri(pa, top[b], top[a], [SNOW_LOW, mix(SNOW, SNOW_LOW, 0.3), mix(SNOW, SNOW_LOW, 0.3)], 1.0, normal=nn, snow=(0.02, fat[ks[b]] + 0.04, fat[ks[a]] + 0.04), facing=out)


def cloud(g, n: int, sx: float, sy: float, sz: float, box: float) -> np.ndarray:
    """Nuage de points entre la boule (0) et la boîte (1)."""
    p = g.normal(0, 1, (n, 3))
    p /= np.linalg.norm(p, axis=1)[:, None]
    q = p / np.abs(p).max(1)[:, None]
    return (p * (1 - box) + q * box) * np.array([sx, sy, sz]) * g.uniform(0.86, 1.0, (n, 1))


def boulder(seed: int, lod: int, kind: str, size: float, tall: float = 0.8, snow: float = 0.22, pieces: int = 1) -> Taille:
    """Une famille par géologie : schiste, gneiss, calcaire, andesite, grauwacke."""
    t = Taille()
    g = sub(seed, 0)
    d = 1 if lod == 0 else 0
    for k in range(pieces):
        off = v3(0, 0, 0) if k == 0 else around(g.uniform(0, 6.3)) * size * g.uniform(0.75, 1.15)
        s = size * (1 if k == 0 else g.uniform(0.3, 0.6))
        yaw = g.uniform(0, 6.3)
        rot = np.array([[math.cos(yaw), 0, math.sin(yaw)], [0, 1, 0], [-math.sin(yaw), 0, math.cos(yaw)]])
        if kind == "schiste":  # dalles feuilletées, empilées et basculées
            tilt = unit(v3(g.uniform(0.25, 0.6), 1, g.uniform(-0.25, 0.25)))
            layers = (4 if lod == 0 else 2) if k == 0 else 2
            y = -0.25 * s
            for m in range(layers):
                th = s * tall * g.uniform(0.7, 1.3) / layers * 1.5
                w = 1 - 0.13 * m
                pts = cloud(g, 16, s * w * g.uniform(0.8, 1.05), th * 0.5, s * w * g.uniform(0.5, 0.75), 0.75) + v3(g.uniform(-0.18, 0.18) * s, 0, g.uniform(-0.15, 0.15) * s)
                pts += UP * (y + th * 0.5)
                pts[:, 1] += pts[:, 0] * tilt[0] * 0.55 + pts[:, 2] * tilt[2] * 0.4
                stone(t, hull(pts @ rot.T + off, [], 0), g, snow if m == layers - 1 else snow * 0.45, 0.05, -0.08 + 0.05 * m, tilt)
                y += th * 0.74
            continue
        if kind == "gneiss":  # blocs anguleux, arêtes vives
            pts = cloud(g, 14, s, s * tall, s * g.uniform(0.65, 0.9), 0.35)
            cuts = [(unit(v3(*n)) * s * g.uniform(0.52, 0.72), unit(v3(*n))) for n in g.normal(0, 1, (7, 3)) * [1, 0.75, 1]]
            args = (0.10, 0.02, unit(v3(0.5, 1, 0.3)))
        elif kind == "calcaire":  # bancs épais, blocs carrés au sommet plat
            pts = cloud(g, 18, s, s * tall, s * g.uniform(0.7, 0.95), 0.8)
            cuts = [(UP * s * tall * 0.62, unit(v3(g.uniform(-0.2, 0.2), 1, g.uniform(-0.2, 0.2))))]
            cuts += [(around(a) * s * 0.80, unit(around(a) + UP * g.uniform(-0.1, 0.25))) for a in g.uniform(0, 6.3, 4)]
            args = (0.12, 0.10, UP)
        elif kind == "andesite":  # lave : bloc trapu aux joints prismés
            pts = cloud(g, 24, s, s * tall, s * g.uniform(0.7, 0.95), 0.42)
            cuts = [(unit(v3(*n)) * s * g.uniform(0.60, 0.80), unit(v3(*n))) for n in g.normal(0, 1, (6, 3)) * [1, 0.7, 1]]
            args = (0.04, 0.10, unit(v3(0.2, 1, 0.1)))
        else:  # grauwacke et granite des Vosges : boules usées
            pts = cloud(g, 34, s, s * tall, s * g.uniform(0.75, 1.0), 0.12)
            cuts = [(unit(v3(*n)) * s * 0.80, unit(v3(*n))) for n in g.normal(0, 1, (3, 3))]
            args = (0.03, 0.02, UP)
        tris = hull(pts, cuts, d)
        tris = [tuple(rot @ p + off + UP * s * tall * 0.34 for p in tri) for tri in tris]
        stone(t, tris, g, snow * (1 if k == 0 else 0.6), *args)
        if kind == "andesite" and k == 0 and lod == 0:  # colonnes voisines
            for m in range(3):
                a = yaw + 2.0 * m
                r = s * g.uniform(0.28, 0.4)
                h = s * tall * g.uniform(0.5, 1.15)
                c = around(a) * s * 0.92 + off
                lean = v3(g.uniform(-0.35, 0.35), 0, g.uniform(-0.35, 0.35)) * h
                col = np.array([c + around(math.tau * i / 6 + a) * r * g.uniform(0.7, 1.15) * (1 if y_ < 0 else 0.72) + (UP * -0.3 if y_ < 0 else UP * h * g.uniform(0.62, 1.08) + lean) for i in range(6) for y_ in (-1, 1)])
                stone(t, hull(col, [], 0), g, snow * 0.6, 0.03, 0.10, UP)
    return t


def scree(seed: int, lod: int, kind: str, count: int = 11, spread: float = 1.7, size: float = 0.34) -> Taille:
    """Éboulis : petits blocs serrés qui percent la neige."""
    t = Taille()
    g = sub(seed, 0)
    box = {"schiste": 0.8, "calcaire": 0.75, "gneiss": 0.4, "andesite": 0.45}.get(kind, 0.15)
    flat = 0.42 if kind == "schiste" else 0.75
    for k in range(count if lod == 0 else count // 2):
        s = size * g.uniform(0.45, 1.6)
        c = around(g.uniform(0, 6.3)) * spread * math.sqrt(g.random()) + UP * s * 0.12
        pts = cloud(g, 10, s, s * flat, s * g.uniform(0.6, 0.95), box)
        pts[:, 1] += pts[:, 0] * g.uniform(-0.3, 0.3)
        stone(t, hull(pts + c, [], 0), g, s * 0.24, 0.0, g.uniform(-0.1, 0.12), UP)
    return t


# --- catalogue ----------------------------------------------------------------

ROCKS = ("schiste", "gneiss", "calcaire", "andesite", "grauwacke")
MODELS: dict[str, tuple] = {
    "pousse_epicea_a": (conifer, dict(seed=901, h=1.9, r=0.72, trunk=0.045, base=0.02, levels=7, per=6, teeth=3, dead=0, well=False, snow=1.3, fold=0.4, droop=0.2)),
    "pousse_epicea_b": (conifer, dict(seed=917, h=1.1, r=0.55, trunk=0.035, base=0.02, levels=5, per=6, teeth=3, dead=0, well=False, snow=1.8, snowy=1.0, fold=0.4)),
    "pousse_epicea_c": (conifer, dict(seed=931, h=2.7, r=0.85, trunk=0.06, base=0.03, levels=8, per=6, teeth=3, dead=0, well=False, lean=0.12, gaps=0.15)),
    "pousse_meleze": (conifer, dict(seed=944, h=2.4, r=0.8, trunk=0.045, base=0.05, levels=7, per=5, teeth=4, dead=0, well=False, bare=True, thin=0.86, wide=0.32, fold=0.4, dark=hexa("85603f"), lit=hexa("cfa566"), wood=hexa("5d4137"), snowy=0.3)),
    "pousse_pin": (pine, dict(seed=958, h=1.7, r=0.62, trunk=0.06, boughs=9, sub=1, tuft=0.42, base=0.08, well=False)),
    "arbuste_givre_a": (shrub, dict(seed=11, h=1.5, stems=10)),
    "arbuste_givre_b": (shrub, dict(seed=23, h=0.9, stems=9, spread=1.1)),
    "arbuste_givre_c": (shrub, dict(seed=37, h=2.3, stems=8, forks=6, spread=0.6, thick=0.04)),
    "arbuste_sorbier": (shrub, dict(seed=41, h=2.6, stems=6, forks=6, spread=0.55, thick=0.045, col=hexa("76666c"), tip=hexa("b9b2bd"), berries=hexa("c93a24"))),
    "arbuste_hetre": (shrub, dict(seed=59, h=1.6, stems=7, forks=6, col=hexa("7f7476"), tip=hexa("a48c80"), leaf=hexa("b8733a"))),
    "rhododendron_a": (cushion, dict(seed=61, h=0.62, r=0.95, blades=80, dark=hexa("33402f"), lit=hexa("6e7a48"), accent=hexa("9c5138"))),
    "rhododendron_b": (cushion, dict(seed=73, h=0.42, r=0.70, blades=60, dark=hexa("37392f"), lit=hexa("7a7145"), accent=hexa("a85a3c"))),
    "genevrier_a": (cushion, dict(seed=83, h=0.55, r=1.25, blades=95, dark=hexa("24453f"), lit=hexa("6f938a"), blade=0.24, up=1.0)),
    "genevrier_b": (cushion, dict(seed=97, h=0.8, r=0.75, blades=75, dark=hexa("24453f"), lit=hexa("678a78"), blade=0.26, up=1.5)),
    "myrtille": (cushion, dict(seed=101, h=0.26, r=0.62, blades=55, dark=hexa("54343a"), lit=hexa("9a5f55"), accent=hexa("7e8a52"), blade=0.12, snow=0.4, up=1.4)),
    "armoise_a": (cushion, dict(seed=109, h=0.7, r=0.62, blades=70, dark=hexa("5d6b66"), lit=hexa("b5bfa8"), blade=0.24, up=1.7, snow=0.5)),
    "armoise_b": (cushion, dict(seed=127, h=0.5, r=0.8, blades=70, dark=hexa("5a6661"), lit=hexa("a9b59c"), blade=0.22, up=1.4, snow=0.6)),
    "herbe_a": (tussock, dict(seed=131, h=0.6, n=24)),
    "herbe_b": (tussock, dict(seed=149, h=0.38, n=20, col=hexa("a57f55"), droop=0.8)),
    "herbe_c": (tussock, dict(seed=157, h=0.95, n=16, col=hexa("c4a064"), tip=hexa("f1e2b8"), droop=0.25)),
    "sasa_a": (sasa, dict(seed=163, h=1.0)),
    "sasa_b": (sasa, dict(seed=179, h=0.7, stems=11, leaves=5)),
    "sasa_c": (sasa, dict(seed=191, h=1.35, stems=7, leaves=7)),
    "souche_coupee": (stump, dict(seed=201)),
    "souche_eclatee": (stump, dict(seed=211, h=1.5, r=0.33, cut=False, snow=0.55)),
    "souche_vieille": (stump, dict(seed=223, h=0.45, r=0.5, bark=hexa("857069"), snow=1.0)),
    "tronc_couche_a": (log, dict(seed=231, length=6.0)),
    "tronc_couche_b": (log, dict(seed=241, length=8.5, r=0.34, roots=True, branches=8)),
    "tronc_couche_c": (log, dict(seed=251, length=4.2, r=0.2, branches=6, bark=hexa("b3a193"))),
    "chandelle_a": (shards, dict(seed=281, h=5.2, r=0.55)),
    "chandelle_b": (shards, dict(seed=287, h=3.2, r=0.75, count=8, split=0.5)),
    "chablis": (windfall, dict(seed=293)),
    "berge_galets_a": (pebbles, dict(seed=401)),
    "berge_galets_b": (pebbles, dict(seed=409, count=6, spread=1.0, size=0.62)),
    "berge_roseaux": (reeds, dict(seed=419)),
    "berge_carex": (tussock, dict(seed=431, h=0.7, n=30, col=hexa("8f7a45"), tip=hexa("d9c98f"), droop=0.95, width=0.024)),
    "branche_verte": (fallen_branch, dict(seed=261)),
    "branche_seche": (fallen_branch, dict(seed=271, length=2.3, green=False)),
}
for i, k in enumerate(ROCKS):
    MODELS |= {
        f"roc_{k}_a": (boulder, dict(seed=300 + 40 * i, kind=k, size=0.85, tall=0.7, snow=0.20)),
        f"roc_{k}_b": (boulder, dict(seed=307 + 40 * i, kind=k, size=1.5, tall=0.85, snow=0.30, pieces=2)),
        f"roc_{k}_c": (boulder, dict(seed=313 + 40 * i, kind=k, size=2.6, tall=0.9, snow=0.42, pieces=3)),
        f"roc_{k}_d": (boulder, dict(seed=321 + 40 * i, kind=k, size=1.3, tall=1.5, snow=0.34, pieces=2)),
        f"eboulis_{k}_a": (scree, dict(seed=331 + 40 * i, kind=k)),
        f"eboulis_{k}_b": (scree, dict(seed=337 + 40 * i, kind=k, count=7, spread=1.2, size=0.5)),
    }


def make(name: str, lod: int) -> Taille:
    fn, options = MODELS[name]
    options = dict(options)
    return fn(options.pop("seed"), lod, **options)
