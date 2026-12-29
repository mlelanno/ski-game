"""Arbres d'hiver : résineux à branches en couches, pins à touffes, feuillus nus."""
from __future__ import annotations

import math

import numpy as np

from taille import Taille, UP, around, hexa, mix, unit, v3

SPRUCE, SPRUCE_LIT = hexa("1f4a48"), hexa("3f7566")
BARK = hexa("4a3a3d")
SNOW, SNOW_LOW = hexa("fdf9f0"), hexa("c3d1ee")
DEEP = hexa("122c36")


def sub(seed: int, *key: int) -> np.random.Generator:
    """Un tirage par pièce : les niveaux de détail gardent la même silhouette."""
    return np.random.default_rng([seed, *key])


# --- pièces communes ---------------------------------------------------------

def trunk_line(h: float, lean: float, bend: float, seed: int, steps: int = 7) -> list[np.ndarray]:
    r = sub(seed, 1)
    a, b = r.uniform(0, math.tau, 2)
    out = []
    for i in range(steps + 1):
        t = i / steps
        side = around(a) * lean * h * t * (1.4 - 0.4 * t) + around(b) * bend * h * math.sin(t * math.pi * 1.6) * 0.5
        out.append(side + UP * (h * t - (0.35 if i == 0 else 0)))
    return out


def on_line(line: list[np.ndarray], t: float) -> np.ndarray:
    k = min(max(t, 0), 0.9999) * (len(line) - 1)
    i = int(k)
    return line[i] * (1 - k + i) + line[i + 1] * (k - i)


def snow_well(t: Taille, r: float, seed: int, lod: int) -> None:
    """Puits de neige : bourrelet soufflé autour du tronc, creux bleu au pied."""
    n = 13 if lod == 0 else 6
    g = sub(seed, 2)
    amp = g.uniform(0.7, 1.3, n)
    inner, crest, outer = [], [], []
    for i in range(n):
        d = around(math.tau * i / n + 0.2)
        inner.append(d * r * 0.42 + UP * 0.02)
        crest.append(d * r * 1.0 * (0.8 + 0.2 * amp[i]) + UP * (0.07 + 0.10 * amp[i]))
        outer.append(d * r * 1.9 * (0.8 + 0.2 * amp[i]) - UP * 0.35)
    for i in range(n):
        j = (i + 1) % n
        t.quad(inner[i], inner[j], crest[j], crest[i], mix(SNOW_LOW, SNOW, 0.15), facing=UP)
        t.quad(crest[i], crest[j], outer[j], outer[i], mix(SNOW, SNOW_LOW, 0.12), facing=UP)


def pad(t: Taille, spine: list[np.ndarray], widths: list[float], thick: float, out: np.ndarray, g, lod: int) -> None:
    """Coussin de neige posé en épaisseur le long d'une branche."""
    side = unit(np.cross(out, UP))
    n = len(spine)
    rows = []
    for i, (p, w) in enumerate(zip(spine, widths)):
        k = 0.45 if i in (0, n - 1) else 1.0
        top = thick * k * g.uniform(0.75, 1.25)
        off = side * w * g.uniform(-0.2, 0.2)
        rows.append((p - side * w * g.uniform(0.8, 1.15) - UP * w * 0.25, p + off + UP * top, p + side * w * g.uniform(0.8, 1.15) - UP * w * 0.25, top))
    for (l0, c0, r0, h0), (l1, c1, r1, h1) in zip(rows, rows[1:]):
        for e0, e1, s in ((l0, l1, -1), (r0, r1, 1)):
            n_side = unit(UP * 1.0 + side * s * 0.55 + out * 0.15)
            t.tri(e0, e1, c0, [SNOW_LOW, SNOW_LOW, SNOW], 1.0, normal=n_side, snow=(0.06, 0.06, h0 + 0.05), flex=(0.4, 0.5, 0.4), facing=UP)
            t.tri(e1, c1, c0, [SNOW_LOW, SNOW, SNOW], 1.0, normal=n_side, snow=(0.06, h1 + 0.05, h0 + 0.05), flex=(0.5, 0.5, 0.4), facing=UP)
    if lod == 0:  # bout arrondi
        l, c, r, h = rows[-1]
        tip = spine[-1] + out * widths[-1] * 1.1 - UP * widths[-1] * 0.4
        for a, b in ((l, c), (c, r)):
            t.tri(a, b, tip, SNOW, 1.0, normal=unit(UP + out * 0.8), snow=(0.06, 0.06, 0.08), flex=(0.5, 0.5, 0.6), facing=UP)


# --- résineux ----------------------------------------------------------------

def frond(t: Taille, root: np.ndarray, az: float, length: float, p: dict, g, lod: int, level: float) -> None:
    """Branche en palme : arête courbe et rameaux pointus de chaque côté, dessous laissé sombre par le shader."""
    out = around(az)
    side = unit(np.cross(out, UP))
    rise, droop, curl = p["rise"] * g.uniform(0.7, 1.3), p["droop"] * g.uniform(0.75, 1.3), p["curl"]
    n = p["teeth"] if lod == 0 else 2
    at = lambda s: root + out * length * s + UP * length * (rise * s - droop * s * s + curl * s ** 4)
    wide = p["wide"] * length * g.uniform(0.85, 1.15)
    dark, lit = p["dark"], p["lit"]
    tone = g.uniform(-0.12, 0.12) + 0.18 * level
    vol = lambda q, f: unit(out * 0.62 + UP * 0.62 + f * 0.30)
    for k in range(n):
        s = k / n
        back, mid, end = at(max(s * 0.92 + 0.03, 0)), at((k + 0.55) / n * 0.95), at((k + 1.25) / n * 0.92)
        w = wide * math.sin(math.pi * min(0.20 + 0.68 * (k + 0.6) / n, 1)) * 1.05
        for sg in (-1, 1):
            reach = w * g.uniform(0.78, 1.25)
            tip = mid + side * sg * reach + out * length * (0.62 / n + 0.05) - UP * reach * p["fold"] * g.uniform(0.7, 1.5)
            c0 = mix(DEEP, dark, 0.35 + 0.6 * s)
            c1 = mix(dark, lit, min(max(0.35 + 0.65 * s + tone + g.uniform(-0.1, 0.1), 0), 1))
            f = side * sg
            back2 = mix(back, end, p.get("thin", 0.0))
            t.tri(back2, end, tip, [c0, mix(c0, c1, 0.4), c1], 0.8, normal=[vol(0, f * 0.2), vol(0, f * 0.2), vol(0, f)],
                  flex=(0.2 + 0.5 * s, 0.3 + 0.6 * s, 0.6 + 0.4 * s), facing=UP)
    tip0, tip1 = at(0.74), at(1.06)
    w = wide * 0.20
    c1 = mix(dark, lit, min(max(0.85 + tone, 0), 1))
    for sg in (-1, 1):
        t.tri(tip0, tip0 + side * sg * w + out * length * 0.04 - UP * w * p["fold"], tip1, [mix(dark, lit, 0.4), c1, c1], 0.8,
              normal=vol(0, side * sg * 0.6), flex=(0.8, 0.9, 1.0), facing=UP)
    snow = p["snow"] * g.uniform(0.6, 1.35)
    if g.random() < p["snowy"] and length > 0.35:
        pts = (0.28, 0.58, 0.90) if lod == 0 else (0.34, 0.92)
        ws = [wide * 0.34 * f for f in ((0.55, 1.0, 0.55) if lod == 0 else (0.8, 0.7))]
        pad(t, [at(s) + UP * 0.02 for s in pts], ws, min(0.06 + snow * length * 0.17, 0.42), out, g, lod)


def bare_bough(t: Taille, root: np.ndarray, az: float, length: float, p: dict, g, lod: int, level: float) -> None:
    """Branche nue de mélèze : bois tortueux d'un seul tenant, rameaux fins et pendants accrochés dessus."""
    out = around(az)
    side = unit(np.cross(out, UP))
    n = 3 if lod == 0 else 2
    path = [root]
    for i in range(1, n + 1):
        s = i / n
        path.append(root + out * length * s + side * length * g.uniform(-0.09, 0.09)
                    + UP * length * (p["rise"] * s - p["droop"] * s * s + p["curl"] * s ** 4 + g.uniform(-0.04, 0.04)))

    def at(s: float) -> np.ndarray:
        i = min(int(s * n), n - 1)
        return mix(path[i], path[i + 1], s * n - i)

    thick = (0.022 + length * 0.011) * (1.0 if lod == 0 else 1.3)
    for i in range(n):
        d = unit(path[i + 1] - path[i])
        w = unit(np.cross(d, UP))
        r0, r1 = (thick * (1 - 0.9 * k / n) for k in (i, i + 1))
        for e in (w, np.cross(w, d)):
            face = unit(np.cross(e, d))
            face = face if face[1] + 0.3 * face[0] >= 0 else -face
            k = p["wood"] * g.uniform(0.85, 1.2)
            m = dict(catch=0.3, normal=unit(face + UP * 0.35), facing=face)
            f0, f1 = 0.6 * i / n, 0.6 * (i + 1) / n
            t.tri(path[i] - e * r0, path[i] + e * r0, path[i + 1] + e * r1, k, flex=(f0, f0, f1), **m)
            if i < n - 1:  # le dernier tronçon finit en pointe
                t.tri(path[i] - e * r0, path[i + 1] + e * r1, path[i + 1] - e * r1, k, flex=(f0, f1, f1), **m)
    twigs = max(round((3 + 2.8 * length) * g.uniform(0.75, 1.2)), 4) if lod == 0 else 4
    for k in range(twigs):
        s = min(0.16 + 0.84 * (k + g.uniform(0.1, 0.9)) / twigs, 0.98)
        reach = min(p["wide"] * length, 1.15) * (1.1 - 0.55 * s) * g.choice([0.45, 0.7, 1.0, 1.25]) + 0.12
        d = unit(out * g.uniform(0.25, 0.9) + side * g.choice([-1, 1]) * g.uniform(0.35, 1.0) + UP * g.uniform(-0.85, 0.25))
        t.spike(at(s), at(s) + d * reach, 0.014 if lod == 0 else 0.024, mix(p["dark"], p["lit"], g.uniform(0.25, 1.0)), (0.6 * s, 0.6 + 0.4 * s), 0.6, k % 2 if lod == 0 else 1)
    if g.random() < p["snowy"] and length > 0.35:  # la neige ne tient que par paquets courts
        s0 = g.uniform(0.05, 0.55)
        steps = (0, 0.15, 0.3) if lod == 0 else (0, 0.32)
        w = thick * 1.7 + 0.012
        pad(t, [at(s0 + k) + UP * thick * 0.6 for k in steps], [w * k for k in ((0.6, 1.0, 0.6) if lod == 0 else (0.9, 0.7))],
            0.05 + p["snow"] * length * 0.05, out, g, lod)


def conifer(seed: int, lod: int, **o) -> Taille:
    """Résineux à étages. Les réglages par défaut donnent un épicéa adulte."""
    p = dict(h=15.0, r=2.6, trunk=0.26, base=0.10, levels=15, per=8, top=4, power=0.80, belly=0.0, rise=0.10, droop=0.42, curl=0.16,
             fold=0.55, wide=0.52, teeth=6, snow=1.0, snowy=0.72, lean=0.0, bend=0.012, gaps=0.05, dark=SPRUCE, lit=SPRUCE_LIT,
             bark=BARK, cut=1.0, flag=0.0, wood=BARK, dead=0.05, irregular=0.14, well=True, tilt=0.0)
    p.update(o)
    t = Taille()
    line = trunk_line(p["h"], p["lean"], p["bend"], seed)
    cut = p["cut"]
    steps = 7 if lod == 0 else 3
    path = [on_line(line, cut * i / steps) for i in range(steps + 1)]
    radii = [p["trunk"] * (1.5 if i == 0 else 1.0) * max(1 - i / steps * cut, 0.05) for i in range(steps + 1)]
    bark = lambda i, j, g: mix(p["bark"], p["bark"] * 1.5 + 0.03, 0.75 * g.random() if j % 2 else 0.1 * g.random())
    t.tube(path, radii, 7 if lod == 0 else 4, p["bark"], sub(seed, 3), catch=0.25, paint=bark, cap=cut < 1 and lod == 0)
    if cut < 1:  # cime cassée : esquilles de bois clair
        g = sub(seed, 4)
        for k in range(5 if lod == 0 else 2):
            q = path[-1] + around(k * 1.3) * radii[-1] * 0.6
            t.spike(q - UP * 0.2, q + UP * g.uniform(0.5, 1.5) + around(k) * 0.12, radii[-1] * 0.5, mix(hexa("c99a63"), p["bark"], g.uniform(0, 0.5)), (0, 0), 0.1)
    levels = p["levels"] if lod == 0 else max(int(p["levels"] * 0.72), 4)
    flag_dir = sub(seed, 5).uniform(0, math.tau)
    for i in range(levels):
        u = i / (levels - 1)
        y = p["base"] + (0.985 - p["base"]) * u ** 0.94
        if y > cut:
            break
        g = sub(seed, 10, i)
        span = 1 - (y - p["base"]) / (1 - p["base"])
        prof = span ** p["power"] * (1 - p["belly"] * max(span - 0.62, 0) / 0.38) + 0.10
        n = round(p["per"] * (0.45 + 0.55 * span)) if lod == 0 else max(round(p["per"] * (0.42 + 0.33 * span)), 3)
        n = max(n, p["top"] if lod == 0 else 3)
        start = i * 2.399
        if not p.get("bare"):  # masse sombre au coeur : le tronc ne se voit qu'entre les étages
            c, rr = on_line(line, y), p["r"] * prof
            m = 7 if lod == 0 else 4
            ring = [c + around(start + math.tau * j / m) * rr * 0.52 * g.uniform(0.75, 1.2) - UP * rr * (0.16 + 0.42 * p["droop"]) * g.uniform(0.8, 1.3) for j in range(m)]
            for j in range(m):
                q0, q1 = ring[j], ring[(j + 1) % m]
                t.tri(c + UP * p["h"] * 0.035, q0, mix(q0, q1, 0.85), [DEEP, mix(DEEP, p["dark"], 0.8), mix(DEEP, p["dark"], 0.6)], 0.3,
                      normal=unit(around(start + math.tau * (j + 0.5) / m) + UP * 0.4), flex=(0.1, 0.3, 0.3), facing=UP)
        for k in range(n):
            b = sub(seed, 20, i, k)
            if b.random() < p["gaps"] * (1.6 if span > 0.6 else 1):
                if b.random() < 0.5 and lod == 0:
                    a = start + math.tau * k / n
                    q = on_line(line, y)
                    t.spike(q, q + around(a) * p["r"] * prof * 0.5 - UP * 0.15, 0.035, p["bark"] * 1.2, (0, 0.5))
                continue
            a = start + math.tau * (k + b.uniform(-0.28, 0.28)) / n
            length = p["r"] * prof * (1 + b.uniform(-p["irregular"], p["irregular"]))
            if p["flag"]:  # port en drapeau : le côté au vent est rasé
                length *= 1 - p["flag"] * (0.5 - 0.5 * math.cos(a - flag_dir)) ** 1.2
            y2 = y + b.uniform(-0.5, 0.5) * (1.9 if p.get("bare") else 0.7) / levels
            q = dict(p)
            q["droop"] = p["droop"] * (0.35 + 0.9 * span)
            q["rise"] = p["rise"] + 0.55 * (1 - span) ** 2
            (bare_bough if p.get("bare") else frond)(t, on_line(line, min(y2, cut)), a, length, q, b, lod, 1 - span)
    if cut >= 1:
        top = line[-1]
        for k in range(3 if lod == 0 else 2):
            a = k * 2.1
            t.tri(top - UP * p["h"] * 0.05 + around(a) * p["r"] * 0.045, top - UP * p["h"] * 0.05 + around(a + 2.1) * p["r"] * 0.045, top + UP * p["h"] * 0.018, mix(p["dark"], p["lit"], 0.7), 0.9,
                  normal=unit(around(a + 1) + UP * 0.6), flex=(0.5, 0.5, 1), facing=around(a + 1))
    if p["dead"] and lod == 0:  # bois mort sous la couronne
        g = sub(seed, 6)
        for k in range(int(p["dead"] * 100)):
            q = on_line(line, g.uniform(0.05, p["base"] + 0.04))
            t.spike(q, q + around(g.uniform(0, 6.3)) * g.uniform(0.3, 0.9) + UP * g.uniform(-0.25, 0.1), 0.03, p["bark"] * 1.25, (0, 0.4))
    if p["well"]:
        snow_well(t, max(p["trunk"] * 2.6, p["r"] * 0.33), seed, lod)
    return t


# --- pins : touffes au bout de charpentières ----------------------------------

def tuft(t: Taille, c: np.ndarray, r: float, out: np.ndarray, p: dict, g, lod: int) -> None:
    """Touffe d'aiguilles taillée : trois couronnes de lames en dôme, fond sombre, paquet de neige à facettes."""
    tone = g.uniform(-0.15, 0.2)
    rows = ((-0.38, 0.92, 0.0, 8), (0.18, 1.0, 0.5, 8), (0.95, 0.86, 0.2, 5)) if lod == 0 else ((-0.25, 1.0, 0.0, 5), (0.65, 0.95, 0.5, 4))
    for lift, reach, turn, n in rows:
        for k in range(n):
            a = math.tau * (k + turn + g.uniform(-0.2, 0.2)) / n
            d = unit(around(a) + UP * lift + out * 0.2)
            s = unit(np.cross(d, UP)) * r * (0.40 if lod == 0 else 0.62)
            root = c + d * r * 0.10 + UP * r * 0.12
            tip = c + d * r * reach * g.uniform(0.85, 1.2)
            col = mix(p["dark"], p["lit"], min(max(0.45 + 0.45 * lift + tone, 0), 1))
            t.tri(root - s, root + s, tip, [mix(DEEP, p["dark"], 0.5 + 0.3 * max(lift, 0))] * 2 + [col], 0.8, normal=unit(d * 0.7 + UP * 0.5), flex=(0.3, 0.3, 0.9), facing=UP + d * 0.4)
    if g.random() < p["snowy"]:
        snow_block(t, c + UP * r * 0.34 + out * r * 0.08, r * g.uniform(0.55, 0.80), r * 0.34 * p["snow"] * g.uniform(0.7, 1.3), g, 6 if lod == 0 else 4)


def snow_block(t: Taille, c: np.ndarray, r: float, h: float, g, n: int = 7, flex: float = 0.4) -> None:
    """Paquet de neige anguleux : flanc court puis dessus presque plat."""
    turn = g.uniform(0, 6.3)
    low = [c + around(turn + math.tau * k / n) * r * g.uniform(0.82, 1.2) - UP * h * 0.15 for k in range(n)]
    top = [mix(q, c, g.uniform(0.18, 0.36)) + UP * h * g.uniform(0.75, 1.1) for q in low]
    crown = c + UP * h * g.uniform(1.0, 1.3)
    for k in range(n):
        j = (k + 1) % n
        side = unit((low[k] + low[j]) / 2 - c + UP * r * 0.45)
        shade = mix(SNOW_LOW, SNOW, g.uniform(0.1, 0.5))
        t.quad(low[k], low[j], top[j], top[k], shade, catch=1.0, normal=side, flex=(flex,) * 4, snow=(h * 0.6,) * 4, facing=side)
        t.tri(top[k], top[j], crown, SNOW, 1.0, normal=unit(side * 0.3 + UP), snow=(h * 1.2,) * 3, flex=(flex,) * 3, facing=UP)


def pine(seed: int, lod: int, **o) -> Taille:
    """Arolle, pin à crochets, pin tordu : charpente visible et touffes denses."""
    p = dict(h=12.0, r=2.3, trunk=0.32, base=0.12, boughs=24, sub=1, tuft=1.18, power=0.55, rise=0.32, snow=1.0, snowy=0.8, lean=0.0, bend=0.03,
             dark=hexa("1c4540"), lit=hexa("4a7a5c"), bark=hexa("5a453f"), cut=1.0, flag=0.0, stems=1, belly=0.35, well=True, dead=0)
    p.update(o)
    t = Taille()
    for stem in range(p["stems"]):
        s = seed + stem * 101
        lean = p["lean"] + (0.28 if stem else 0)
        hs = p["h"] * (1 if stem == 0 else 0.72)
        line = trunk_line(hs, lean, p["bend"], s)
        steps = 7 if lod == 0 else 3
        path = [on_line(line, p["cut"] * i / steps) for i in range(steps + 1)]
        radii = [p["trunk"] * (1.55 if i == 0 else 1.0) * max(1 - 0.92 * i / steps * p["cut"], 0.06) for i in range(steps + 1)]
        bark = lambda i, j, g: mix(p["bark"], hexa("9a7560"), 0.7 * g.random() if j % 2 else 0.12)
        t.tube(path, radii, 7 if lod == 0 else 4, p["bark"], sub(s, 3), paint=bark, cap=p["cut"] < 1 and lod == 0)
        flag_dir = sub(seed, 5).uniform(0, math.tau)
        n = p["boughs"] // (1 if stem == 0 else 2)
        for i in range(n):
            g = sub(s, 30, i)
            u = i / max(n - 1, 1)
            y = p["base"] + (0.97 - p["base"]) * u
            if y > p["cut"]:
                break
            span = 1 - u
            reach = p["r"] * (span ** p["power"] * (1 - p["belly"] * max(span - 0.55, 0) / 0.45) + 0.06) * g.uniform(0.72, 1.18)
            a = i * 2.399 + g.uniform(-0.3, 0.3)
            if p["flag"]:
                reach *= 1 - p["flag"] * (0.5 - 0.5 * math.cos(a - flag_dir))
            out = around(a)
            q = on_line(line, y)
            tip = q + out * reach + UP * reach * p["rise"] * (0.5 + 0.9 * u)
            knee = q + out * reach * 0.5 - UP * reach * 0.04
            br = max(p["trunk"] * 0.26 * (0.4 + span), 0.03)
            if lod == 0:
                t.tube([q, knee, tip], [br, br * 0.7, br * 0.3], 3, p["bark"], g, flex=(0.0, 0.5))
            else:
                t.spike(q, tip, br, p["bark"], (0, 0.4))
            size = p["tuft"] * (0.55 + 0.5 * span) * g.uniform(0.82, 1.2)
            tuft(t, tip, size, out, p, g, lod)
            for k in range(p["sub"] if lod == 0 else max(p["sub"] - 1, 0)):
                w = around(a + (0.9 if k % 2 else -0.9)) * size * 0.95
                c = mix(q, tip, 0.52 + 0.18 * k) + w * 0.75 - UP * size * 0.10
                if lod == 0:
                    t.spike(mix(q, tip, 0.35), c, br * 0.5, p["bark"], (0.2, 0.5))
                tuft(t, c, size * 0.86, unit(out + w), p, g, lod)
        if p["cut"] >= 1:
            tuft(t, line[-1], p["tuft"] * 0.5, UP * 0.2, p, sub(s, 7), lod)
        else:
            g = sub(s, 8)
            for k in range(6 if lod == 0 else 2):
                q = path[-1] + around(k * 1.1) * radii[-1] * 0.6
                t.spike(q - UP * 0.3, q + UP * g.uniform(0.5, 1.7), radii[-1] * 0.5, mix(hexa("b58a5e"), hexa("8b8088"), g.random()), (0, 0), 0.1)
        for k in range(p["dead"] if lod == 0 else p["dead"] // 2):  # charpentières mortes, argentées
            g = sub(s, 9, k)
            q = on_line(line, g.uniform(0.25, 0.95) * p["cut"])
            d = around(g.uniform(0, 6.3)) + UP * g.uniform(-0.1, 0.5)
            e = q + d * p["r"] * g.uniform(0.4, 0.8)
            t.spike(q, e, 0.07, hexa("a3989a"), (0, 0.2), 0.5)
            t.spike(mix(q, e, 0.6), mix(q, e, 0.75) + UP * 0.5 + around(k) * 0.3, 0.035, hexa("a3989a"), (0.1, 0.3))
    if p["well"]:
        snow_well(t, max(p["trunk"] * 2.8, p["r"] * 0.35), seed, lod)
    return t


# --- feuillus nus ------------------------------------------------------------

def broadleaf(seed: int, lod: int, **o) -> Taille:
    """Feuillu d'hiver : charpente ramifiée, pinceau de rameaux, neige couchée sur les fourches."""
    p = dict(h=14.0, trunk=0.30, fork=0.34, spread=0.62, limbs=13, twigs=5, brush=6, crook=0.10, up=0.50, bark=hexa("8f8a92"), light=hexa("bdb6ba"),
             mark=None, twig=hexa("7a5f66"), tip=hexa("a98a8a"), leaf=None, leaves=0.0, snowy=0.7, lean=0.0, bend=0.04, stems=1, wind=0.0, crown=1.0, well=True, cut=1.0)
    p.update(o)
    t = Taille()
    wind_dir = around(sub(seed, 5).uniform(0, math.tau))

    def paint(i, j, g):
        if p["mark"] is not None and g.random() < 0.04:
            return p["mark"] * g.uniform(0.9, 1.3)
        return mix(p["bark"], p["light"], g.random())

    def limb(path, r0, r1, g, depth):
        n = len(path) - 1
        sides = (6 if depth == 0 else 4 if depth == 1 else 3) if lod == 0 else 3
        t.tube(path, [r0 + (r1 - r0) * i / n for i in range(n + 1)], sides, p["bark"], g, catch=0.75, paint=paint if depth < 2 else None,
               flex=(0.0 if depth == 0 else 0.15 * depth, 0.2 + 0.2 * depth))
        if depth > 0 and lod == 0 and g.random() < p["snowy"]:  # neige sur le dessus des branches peu inclinées
            d = unit(path[-1] - path[0])
            if d[1] < 0.80:
                lift = [mix(path[k], path[k + 1], 0.5) + UP * r0 * 0.75 for k in range(n)]
                if len(lift) > 1:
                    pad(t, lift, [r0 * 1.15] * len(lift), r0 * 0.9 + 0.03, unit(v3(d[0], 0, d[2])), g, 1)

    def grow(a, d, length, r, g, depth, key):
        """Branche tordue, puis ses rameaux."""
        steps = (4 if depth == 0 else 3 if depth == 1 else 2) if lod == 0 else (2 if depth < 2 else 1)
        pts, here, dirn = [a], a, d
        for i in range(steps):
            dirn = unit(dirn + g.normal(0, p["crook"] * (1 + depth * 0.6), 3) + UP * 0.07 * depth + wind_dir * p["wind"] * 0.22)
            here = here + dirn * length / steps
            pts.append(here)
        limb(pts, r, r * 0.42, g, depth)
        return pts, dirn

    for stem in range(p["stems"]):
        s = seed + stem * 77
        g = sub(s, 40)
        lean = p["lean"] + (0.20 if p["stems"] > 1 else 0)
        line = trunk_line(p["h"] * (1 - 0.13 * stem), lean, p["bend"], s)
        if p["wind"]:
            line = [q + wind_dir * p["wind"] * p["h"] * 0.35 * (i / (len(line) - 1)) ** 2 for i, q in enumerate(line)]
        steps = 8 if lod == 0 else 4
        top = 0.86 * p["cut"]
        path = [on_line(line, top * i / steps) for i in range(steps + 1)]
        radii = [p["trunk"] * (1.6 if i == 0 else 1) * (1 - 0.82 * i / steps * p["cut"]) for i in range(steps + 1)]
        t.tube(path, radii, 7 if lod == 0 else 4, p["bark"], g, catch=0.3, paint=paint, flex=(0, 0.1), cap=p["cut"] < 1 and lod == 0)
        for k in range(16 if p["mark"] is not None and lod == 0 else 0):  # lenticelles et cicatrices noires, en travers du tronc
            m = sub(s, 45, k)
            y, a = m.uniform(0.02, 0.62) * top, m.uniform(0, 6.3)
            r = p["trunk"] * (1 - 0.82 * y / top * p["cut"]) * (1.0 + 0.5 * max(1 - y / top * 8, 0)) * 1.03
            c, w, hh = on_line(line, y), m.uniform(0.35, 0.8), m.uniform(0.05, 0.16)
            q0, q1 = c + around(a - w) * r, c + around(a + w) * r
            t.tri(q0, q1 + UP * hh * 0.4, c + around(a) * r * 1.05 - UP * hh, p["mark"], 0.2, facing=around(a))
            t.tri(q0, c + around(a) * r * 1.05 + UP * hh, q1 + UP * hh * 0.4, p["mark"], 0.2, facing=around(a))
        limbs = p["limbs"] if stem == 0 else int(p["limbs"] * 0.7)
        for i in range(limbs):
            b = sub(s, 50, i)
            u = (i + b.uniform(-0.3, 0.3)) / max(limbs - 1, 1)
            y = min(max(p["fork"] + (top - p["fork"]) * u, p["fork"] * 0.8), top)
            a = i * 2.399 + b.uniform(-0.4, 0.4)
            d = unit(around(a) * p["spread"] + UP * (p["up"] + 0.55 * u) + wind_dir * p["wind"])
            dome = math.sin(math.pi * (0.28 + 0.60 * u))
            length = p["h"] * 0.36 * p["crown"] * dome * b.uniform(0.8, 1.2)
            r0 = p["trunk"] * 0.42 * (1 - 0.55 * u)
            pts, dirn = grow(on_line(line, y), d, length, r0, b, 1, i)
            for k in range(p["twigs"]):
                e = sub(s, 60, i, k)
                f = 0.35 + 0.65 * (k + 0.5) / p["twigs"]
                q = on_line(pts, f)
                d2 = unit(dirn + around(e.uniform(0, math.tau)) * 0.75 + UP * 0.25 + wind_dir * p["wind"] * 0.8)
                l2 = length * 0.46 * e.uniform(0.7, 1.25)
                if lod == 0:
                    pts2, d3 = grow(q, d2, l2, r0 * 0.42, e, 2, k)
                    end = pts2[-1]
                else:
                    end, d3, pts2 = q + d2 * l2, d2, [q, q + d2 * l2]
                    if k % 2 == 0:
                        t.spike(q, end, r0 * 0.4, mix(p["bark"], p["twig"], 0.5), (0.2, 0.6))
                for m in range(p["brush"] if lod == 0 else 2):  # rameaux : coups de pinceau effilés
                    w = sub(s, 70, i, k, m)
                    st = on_line(pts2, w.uniform(0.15, 1.0))
                    dd = unit(d3 + w.normal(0, 0.55, 3) + UP * 0.15 + wind_dir * p["wind"] * 0.6)
                    ln = l2 * w.uniform(0.55, 1.15) * (1 if lod == 0 else 1.25)
                    col = mix(p["twig"], p["tip"], w.random())
                    wd = (0.012 + 0.006 * ln) if lod == 0 else 0.026 * ln + 0.014
                    s1 = unit(np.cross(dd, w.normal(0, 1, 3))) * wd
                    nn = unit(UP * 0.7 + dd * 0.5)
                    t.tri(st - s1, st + s1, st + dd * ln, [mix(p["bark"], col, 0.6)] * 2 + [mix(col, hexa("dfe6f4"), 0.35)], 0.55, normal=nn, flex=(0.5, 0.5, 1))
                    if p["leaf"] is not None and w.random() < p["leaves"]:
                        for z in range(2 if lod == 0 else 1):
                            c = st + dd * ln * w.uniform(0.3, 1)
                            r = w.uniform(0.09, 0.17) * (1 if lod == 0 else 2.0)
                            x1, x2 = unit(w.normal(0, 1, 3)) * r, unit(w.normal(0, 1, 3)) * r
                            t.tri(c - x1, c + x1, c + x2 * 1.8, p["leaf"] * w.uniform(0.75, 1.2), 0.4, normal=nn, flex=(0.7, 0.7, 1))
    if p["well"]:
        snow_well(t, max(p["trunk"] * 2.6, 0.75), seed, lod)
    return t


# --- catalogue ----------------------------------------------------------------

FIR, FIR_LIT = hexa("1d4446"), hexa("4f8379")
LARCH, LARCH_LIT = hexa("85603f"), hexa("cfa566")
CARPATH, CARPATH_LIT = hexa("1b443c"), hexa("3c7258")
SUBALP, SUBALP_LIT = hexa("28505a"), hexa("5c8d90")

TREES: dict[str, tuple] = {}


def add(family: str, make, base: dict, variants: dict[str, dict]) -> None:
    for i, (name, extra) in enumerate(variants.items()):
        TREES[f"{family}_{name}"] = (make, {"seed": sum(map(ord, family)) * 7 + i * 13, **base, **extra})


# Épicéa commun : branches tombantes, extrémités relevées, longues draperies.
add("epicea", conifer, {}, {
    "jeune": dict(h=5.2, r=1.45, trunk=0.10, base=0.03, levels=10, per=7, droop=0.22, rise=0.2, snow=0.9),
    "adulte": dict(h=15.5, r=2.6),
    "elance": dict(h=19.0, r=2.45, levels=18, per=7, trunk=0.28, power=0.95, base=0.14, irregular=0.2),
    "vieux": dict(h=21.0, r=3.4, levels=17, trunk=0.42, base=0.17, droop=0.6, fold=0.95, gaps=0.13, irregular=0.28, teeth=7, power=0.7, belly=0.15),
    "penche": dict(h=14.0, r=2.3, lean=0.13, bend=0.05, gaps=0.12, irregular=0.25),
    "casse": dict(h=17.0, r=2.8, cut=0.62, gaps=0.16, irregular=0.3, base=0.12),
    "charge": dict(h=14.5, r=2.0, droop=0.85, rise=0.02, snow=2.3, snowy=1.0, fold=0.8, per=8),
})
# Sapin pectiné (et sapin de Sakhaline) : étages plats, cime en nid, bleu vert.
add("sapin", conifer, dict(droop=0.16, rise=0.05, curl=0.06, fold=0.22, wide=0.60, dark=FIR, lit=FIR_LIT, bark=hexa("7d7880"), power=0.62, belly=0.12, levels=13, per=8), {
    "jeune": dict(h=4.6, r=1.55, trunk=0.10, base=0.03, levels=8, per=7),
    "adulte": dict(h=15.0, r=2.7),
    "vieux": dict(h=20.0, r=3.2, power=0.42, base=0.25, trunk=0.44, gaps=0.12, irregular=0.25, levels=13),
    "charge": dict(h=13.0, r=2.35, droop=0.5, snow=2.4, snowy=1.0),
    "penche": dict(h=13.5, r=2.5, lean=0.10, bend=0.06, gaps=0.14, irregular=0.3),
})
# Sapin subalpin des Tetons : flèche étroite, branches courtes.
add("subalpin", conifer, dict(r=1.35, h=15.0, droop=0.55, rise=0.06, fold=0.7, wide=0.68, teeth=5, dark=SUBALP, lit=SUBALP_LIT, levels=19, per=7, power=0.75, trunk=0.20, bark=hexa("6e666b")), {
    "jeune": dict(h=5.0, r=0.95, levels=10, trunk=0.09, base=0.03, per=6),
    "fleche": dict(),
    "large": dict(h=16.5, r=1.8, levels=18, base=0.05),
    "vieux": dict(h=18.5, r=1.6, gaps=0.2, irregular=0.3, base=0.13, levels=20),
    "charge": dict(h=13.0, r=1.35, droop=0.95, snow=2.6, snowy=1.0, levels=16),
    "penche": dict(h=12.5, r=1.25, lean=0.12, gaps=0.12, levels=16),
})
# Épicéa des Carpates : colonne serrée et haute.
add("carpates", conifer, dict(h=19.0, r=2.05, levels=20, per=7, power=0.6, belly=0.1, droop=0.5, dark=CARPATH, lit=CARPATH_LIT, trunk=0.29, base=0.12, teeth=5, wide=0.60), {
    "jeune": dict(h=6.0, r=1.3, levels=11, trunk=0.11, base=0.03, teeth=5),
    "colonne": dict(),
    "haut": dict(h=23.0, r=2.2, base=0.20, levels=20, irregular=0.2),
    "vieux": dict(h=22.0, r=2.7, gaps=0.15, irregular=0.28, trunk=0.4, base=0.2, droop=0.7),
    "casse": dict(h=19.5, r=2.1, cut=0.7, gaps=0.15, irregular=0.25),
    "charge": dict(h=17.0, r=1.8, droop=0.9, snow=2.3, snowy=1.0, levels=17),
})
# Mélèze d'Europe en hiver : nu, blond, rameaux pendants.
add("meleze", conifer, dict(h=16.0, r=2.9, bare=True, wide=0.40, droop=0.22, rise=0.10, curl=0.16, levels=20, per=8, dark=hexa("6b4b3a"), lit=hexa("b18a5c"),
                             wood=hexa("5d4137"), bark=hexa("65483f"), power=0.8, snow=0.55, snowy=0.5, gaps=0.17, irregular=0.42, trunk=0.28, base=0.14, dead=0.08), {
    "jeune": dict(h=6.2, r=1.7, levels=13, trunk=0.10, base=0.05, dead=0),
    "adulte": dict(),
    "elance": dict(h=20.0, r=2.6, levels=25, base=0.22, trunk=0.32),
    "vieux": dict(h=18.0, r=4.0, levels=18, trunk=0.52, power=0.5, base=0.2, gaps=0.2, irregular=0.45, bend=0.05, dead=0.12),
    "penche": dict(h=13.0, r=2.7, lean=0.16, bend=0.08, gaps=0.15),
    "drapeau": dict(h=9.5, r=2.9, flag=0.8, lean=0.08, bend=0.07, trunk=0.30, levels=16),
    "casse": dict(h=17.0, r=3.2, cut=0.6, gaps=0.2, irregular=0.4, trunk=0.38, levels=24),
})
# Arolle : houppier dense et arrondi, candélabres et cimes foudroyées. Sert aussi de pin à écorce blanche aux Tetons.
add("arolle", pine, {}, {
    "jeune": dict(h=4.2, r=0.95, boughs=13, trunk=0.12, tuft=0.72, sub=0, base=0.05),
    "adulte": dict(h=12.5, r=2.1),
    "vieux": dict(h=14.5, r=3.0, trunk=0.58, boughs=25, bend=0.07, base=0.2, tuft=1.42, belly=0.1, dead=4),
    "candelabre": dict(h=11.0, r=2.6, stems=2, boughs=18, trunk=0.44, bend=0.09, dead=3, sub=1, tuft=1.15),
    "casse": dict(h=12.0, r=3.0, cut=0.66, trunk=0.55, boughs=25, dead=7, tuft=1.25),
    "tordu": dict(h=6.5, r=2.4, flag=0.7, lean=0.2, bend=0.13, trunk=0.38, boughs=17, dead=5, tuft=1.05),
})
# Pin à crochets, et sa forme couchée (pin mugo).
add("crochets", pine, dict(h=8.5, r=2.0, dark=hexa("20413a"), lit=hexa("46704f"), bark=hexa("4b4046"), tuft=0.92, rise=0.6, power=0.7, boughs=26, trunk=0.22, belly=0.2, base=0.08), {
    "jeune": dict(h=3.2, r=1.1, boughs=12, trunk=0.10, tuft=0.62, sub=1),
    "adulte": dict(),
    "tordu": dict(h=6.0, r=2.4, lean=0.16, bend=0.15, boughs=20, dead=3),
    "couche": dict(h=2.1, r=2.6, stems=3, bend=0.12, trunk=0.15, boughs=15, rise=0.5, tuft=0.85, sub=1, power=0.3, belly=0, base=0.12, well=False),
})
# Pin tordu (lodgepole) : fût nu et houppier court.
add("lodgepole", pine, dict(h=17.0, r=1.5, base=0.42, trunk=0.22, boughs=26, tuft=0.88, bark=hexa("7a5a4c"), lit=hexa("5f8157"), dark=hexa("284a3c"), power=0.5, bend=0.015, dead=6), {
    "fut": dict(), "court": dict(h=11.5, r=1.6, base=0.25, dead=4),
})
# Hêtre nu : écorce d'argent, feuilles sèches retenues sur les jeunes.
add("hetre", broadleaf, dict(leaf=hexa("b8733a"), leaves=0.05), {
    "jeune": dict(h=6.0, trunk=0.10, limbs=11, twigs=3, brush=5, leaves=0.75, fork=0.15),
    "adulte": dict(h=17.0, trunk=0.34, limbs=9),
    "vieux": dict(h=19.0, trunk=0.60, limbs=13, spread=0.95, fork=0.24, crook=0.16, crown=1.15),
    "cepee": dict(h=12.0, trunk=0.22, stems=3, limbs=8, twigs=3, crook=0.14),
    "drapeau": dict(h=6.5, trunk=0.30, limbs=13, wind=0.75, fork=0.14, crook=0.2, bend=0.1, leaves=0.12),
    "charge": dict(h=13.0, trunk=0.28, snowy=1.0, spread=0.85, up=0.35, twig=hexa("aab4cf"), tip=hexa("e6ecf8"), leaves=0),
})
# Bouleau d'Erman : troncs clairs et tors, écorce qui pèle.
add("bouleau", broadleaf, dict(bark=hexa("cdbba8"), light=hexa("eee3d6"), mark=hexa("5a423d"), twig=hexa("54383f"), tip=hexa("865c62"), crook=0.17, bend=0.08), {
    "jeune": dict(h=6.0, trunk=0.09, limbs=10, twigs=3, brush=5),
    "adulte": dict(h=12.0, trunk=0.28, limbs=9),
    "tors": dict(h=10.0, trunk=0.36, bend=0.16, crook=0.26, spread=0.95, fork=0.2),
    "cepee": dict(h=10.5, trunk=0.22, stems=3, limbs=8, twigs=3, fork=0.25),
    "vieux": dict(h=13.0, trunk=0.52, spread=1.0, crook=0.22, fork=0.22, crown=1.2),
    "charge": dict(h=9.5, trunk=0.26, snowy=1.0, spread=0.9, up=0.3, twig=hexa("a9b4d2"), tip=hexa("eaf0fb")),
})
# Tremble : fûts droits, pâles, marqués d'yeux noirs.
add("tremble", broadleaf, dict(bark=hexa("d9d8c6"), light=hexa("f1efe0"), mark=hexa("2f2c33"), twig=hexa("80695f"), tip=hexa("b09a88"), fork=0.5, spread=0.5, up=0.75, crown=0.62, bend=0.02, crook=0.12), {
    "jeune": dict(h=6.5, trunk=0.08, limbs=10, twigs=3, brush=5, fork=0.35),
    "adulte": dict(h=15.0, trunk=0.22, limbs=9),
    "bosquet": dict(h=13.5, trunk=0.17, stems=3, limbs=8, twigs=3),
    "penche": dict(h=12.0, trunk=0.19, lean=0.14, bend=0.05, limbs=8),
})


def make_tree(name: str, lod: int) -> Taille:
    make, options = TREES[name]
    options = dict(options)
    return make(options.pop("seed"), lod, **options)
