"""Arbres d'hiver : résineux à palmes en couches, pins à touffes, feuillus nus.

Trois niveaux de détail d'un même tirage : 0 de près, 1 à moyenne distance, 2 avant les imposteurs.
"""
from __future__ import annotations

import math

import numpy as np

from taille import SNOW, SNOW_LOW, Taille, UP, around, hexa, mix, unit, v3

BARK = hexa("7d6f66")
NEUTRE = np.array([0.5, 0.5, 0.5])


def sub(seed: int, *key: int) -> np.random.Generator:
    """Un tirage par pièce : les niveaux de détail gardent la même silhouette."""
    return np.random.default_rng([seed, *key])


def pick(lod: int, *values):
    return values[lod]


# --- pièces communes ---------------------------------------------------------

def trunk_line(h: float, lean: float, bend: float, seed: int, steps: int = 9) -> list[np.ndarray]:
    r = sub(seed, 1)
    a, b = r.uniform(0, math.tau, 2)
    out = []
    for i in range(steps + 1):
        t = i / steps
        side = around(a) * lean * h * t * (1.4 - 0.4 * t) + around(b) * bend * h * math.sin(t * math.pi * 1.6) * 0.5
        out.append(side + UP * (h * t - (0.6 if i == 0 else 0)))
    return out


def on_line(line, t: float) -> np.ndarray:
    k = min(max(t, 0), 0.9999) * (len(line) - 1)
    i = int(k)
    return line[i] * (1 - k + i) + line[i + 1] * (k - i)


def trunk(t: Taille, line, r: float, cut: float, g, lod: int, col, layer: str, taper: float = 0.95, foot: float = 1.45) -> tuple[list, list]:
    """Fût : empattement au pied, pointe fine. Il arrête le skieur."""
    s = np.array(pick(lod, (0, 0.03, 0.08, 0.18, 0.32, 0.5, 0.7, 0.86, 1), (0, 0.06, 0.25, 0.6, 1), (0, 0.4, 1)))
    path = [on_line(line, cut * k) for k in s]
    path[0] = line[0]
    radii = [r * (1 + (foot - 1) * max(1 - k * cut / 0.07, 0) ** 1.5) * max(1 - taper * k * cut, 0.04) for k in s]
    t.tube(path, radii, pick(lod, 11, 6, 4), col, g, catch=0.25, layer=layer, cap=cut < 1 and lod < 2)
    t.solids.append(("rond", 0.0, 0.0, round(r * 1.12, 3), -0.6, round(min(float(line[-1][1]) * cut, 4.0), 2)))
    return path, radii


def splinters(t: Taille, at: np.ndarray, r: float, g, lod: int, wood=hexa("9c7a5a"), tall: float = 1.0) -> None:
    """Cime ou fût brisé : esquilles de bois."""
    for k in range(pick(lod, 9, 4, 2)):
        a = k * 2.4 + g.uniform(-0.3, 0.3)
        q = at + around(a) * r * g.uniform(0.35, 0.8)
        t.tube([q - UP * 0.2, q + UP * tall * g.uniform(0.15, 0.45), q + UP * tall * g.uniform(0.5, 1.2) + around(a) * r * 0.3], [r * 0.32, r * 0.22, 0.004],
               pick(lod, 5, 3, 3), wood * g.uniform(0.7, 1.05), g, 0.1, 0.1)


def snow_well(t: Taille, r: float, seed: int, lod: int) -> None:
    """Puits de neige : bourrelet soufflé autour du tronc, creux au pied, bord fondu dans le manteau. Sa hauteur suit sa largeur."""
    k = min(r / 0.75, 1.0)
    n = pick(lod, 18, 9, 6)
    g = sub(seed, 2)
    a = np.linspace(0, math.tau, n + 1)
    ph = g.uniform(0, math.tau, 2)
    amp = 1 + 0.18 * np.sin(2 * a + ph[0]) + 0.12 * np.sin(3 * a + ph[1])
    rows = np.array(((0.25, -0.16), (0.55, -0.03), (0.85, 0.11), (1.15, 0.13), (1.5, 0.0), (1.9, -0.45)) if lod == 0 else ((0.3, -0.12), (1.0, 0.13), (1.85, -0.45)))
    q = np.stack([np.cos(a) * amp * rows[:, :1] * r, np.where(rows[:, 1:] > -0.3, rows[:, 1:] * k, rows[:, 1:]) * (0.7 + 0.3 * amp), np.sin(a) * amp * rows[:, :1] * r], -1)
    shade = np.where((rows[:, 0] < 0.7)[:, None, None], SNOW_LOW, SNOW)
    t.sheet(q, shade, 0.0, None, np.full(q.shape[:2], 0.006), 0.0, 1.0, None, UP, True)


# --- résineux ----------------------------------------------------------------

def frond(t: Taille, root: np.ndarray, az: float, length: float, p: dict, g, lod: int, level: float) -> None:
    """Palme : carte en toit le long d'une branche courbe, draperie pendante dessous, neige en bourrelet."""
    out = around(az)
    side = unit(np.cross(out, UP))
    rise, droop, curl = p["rise"] * g.uniform(0.7, 1.3), p["droop"] * g.uniform(0.75, 1.3), p["curl"]

    def at(s: float) -> np.ndarray:   # une branche basse s'étale sur la neige, elle n'y plonge pas
        q = root + out * length * s + UP * length * (rise * s - droop * s * s + curl * s ** 4)
        q[1] = max(q[1], min(0.05 + 0.07 * length * s, 0.16))
        return q

    wide = p["wide"] * length * 1.65 * g.uniform(0.88, 1.12) * pick(lod, 1.0, 1.1, 1.35)
    if lod:   # sans draperie ni rameaux de côté, la palme penchée garde de l'épaisseur vue de profil
        roll = g.uniform(0.25, 0.7) * g.choice([-1, 1]) * pick(lod, 0, 0.6, 1)
        side = side * math.cos(roll) + UP * math.sin(roll)
    spine = [at(s) for s in np.linspace(0, 1.04, pick(lod, 5, 3, 2))]
    tone = 1 + g.uniform(-0.13, 0.13) + 0.10 * level
    tint = np.array([p["tint"] * 0.62 * tone, p["tint"] * 1.06 * tone])
    tile = p["tile"][int(g.integers(len(p["tile"])))]
    flip = bool(g.random() < 0.5)
    nor = out * 0.50 + UP * 0.72
    fold = min(p["fold"], 0.6) * g.uniform(0.6, 1.1)
    t.card(spine, side, wide, tile, tint, nor, (0.15, 1.0), 0 if lod == 2 else fold, 0.8, flip=flip)
    if lod == 0 and length > 0.9:   # rameaux secondaires au-dessus de la palme : épaisseur
        for sg in (-1, 1):
            s = g.uniform(0.25, 0.5)
            d = unit(out + side * sg * g.uniform(0.6, 1.0) - UP * droop * 0.5)
            ln = length * g.uniform(0.42, 0.58)
            q = at(s) + UP * 0.03
            t.card([q, q + d * ln * 0.55 + UP * ln * 0.06, q + d * ln - UP * ln * 0.10], unit(np.cross(d, UP)), ln * p["wide"] * 1.4, tile, tint * 1.05,
                   nor + side * sg * 0.3, (0.4, 1.0), fold, 0.8, flip=not flip)
    drape = p["drape"] * length * g.uniform(0.7, 1.25)
    if drape > 0.05 and lod < 2:
        t.card([at(s) for s in np.linspace(0.12, 0.98, pick(lod, 4, 2))], -UP + out * 0.12, drape * 2, tile, tint * 0.80,
               out * 0.35 + UP * 0.35 + side * g.uniform(-0.5, 0.5), (0.3, 1.0), 0, 0.4, half=1)
    if g.random() < p["snowy"] and length > 0.35:
        thick = min(0.035 + p["snow"] * length * 0.075, 0.26)
        lo, hi = g.uniform(0.10, 0.24), g.uniform(0.80, 0.98)
        ws = [wide * f * (0.8 + 0.2 * p["snow"]) for f in (0.10, 0.20, 0.17, 0.07)]
        t.drift([at(s) - UP * 0.02 for s in np.linspace(lo, hi, 4)], ws, thick, side, g, lod, (0.3, 0.8))
        if lod == 0 and length > 1.1:   # paquets sur les rameaux de côté
            for sg in (-1, 1):
                if g.random() < 0.6 * p["snow"]:
                    q = at(g.uniform(0.35, 0.75)) + side * sg * wide * g.uniform(0.18, 0.30) - UP * fold * wide * 0.12
                    t.dome(q, length * g.uniform(0.07, 0.12), thick * 0.8, g, 1, 0.6, out * 0.6)


def bare_bough(t: Taille, root: np.ndarray, az: float, length: float, p: dict, g, lod: int, level: float) -> None:
    """Branche nue de mélèze : bois tortueux, ramilles blondes à petits bourrelets."""
    out = around(az)
    side = unit(np.cross(out, UP))
    n = pick(lod, 4, 2, 1)
    p["rise"] += g.uniform(-0.18, 0.18)
    path = [root + out * length * s + side * length * g.uniform(-0.05, 0.05) * (s > 0) + UP * length * (p["rise"] * s - p["droop"] * s * s + p["curl"] * s ** 4)
            for s in np.linspace(0, 1, 5)]
    path = [on_line(path, s) * [1, 0, 1] + UP * max(on_line(path, s)[1], 0.06 + 0.1 * s) for s in np.linspace(0, 1, n + 1)]
    thick = 0.014 + length * 0.011
    if lod < 2:
        t.tube(path, [thick * (1 - 0.85 * k / n) for k in range(n + 1)], pick(lod, 5, 3, 3), p["bark"] * 0.95, g, 0.4, flex=(0, 0.6))
    tone = p["tint"] * g.uniform(0.85, 1.2)
    nor = UP * 0.75 + out * 0.4
    wide = p["wide"] * length * 1.5
    spine = [on_line(path, s) for s in np.linspace(0.04, 1, pick(lod, 4, 3, 2))]
    spine[-1] = spine[-1] + (spine[-1] - spine[-2]) * 0.15
    roll = g.uniform(-0.45, 0.45)
    flat, up = side * math.cos(roll) + UP * math.sin(roll), UP * math.cos(roll) - side * math.sin(roll)
    t.card(spine, flat, wide, "meleze", tone, nor, (0.1, 1.0), 0, 0.6, flip=bool(g.random() < 0.5))
    t.card(spine, up, wide * 0.85, "meleze", tone * 0.92, nor, (0.1, 1.0), 0, 0.5, flip=bool(g.random() < 0.5))
    if g.random() < p["snowy"] and length > 0.35 and lod < 2:   # la neige ne tient que par paquets courts
        s0 = g.uniform(0.05, 0.45)
        t.drift([on_line(path, s0 + k) + UP * thick * 0.5 for k in (0, 0.15, 0.3)], [thick * 1.5 + 0.012] * 3, 0.03 + p["snow"] * length * 0.03, side, g, lod + 1, (0.2, 0.5))


def conifer(seed: int, lod: int, **o) -> Taille:
    """Résineux à étages. Les réglages par défaut donnent un épicéa adulte."""
    p = dict(h=15.0, r=2.6, trunk=0.26, base=0.10, levels=17, per=9, top=4, power=0.80, belly=0.0, rise=0.10, droop=0.42, curl=0.16,
             fold=0.55, wide=0.54, drape=0.28, snow=1.0, snowy=0.72, lean=0.0, bend=0.012, gaps=0.05, tint=NEUTRE, tile=("epicea_a", "epicea_b"),
             bark=BARK, layer="ecorce", cut=1.0, flag=0.0, dead=0.05, irregular=0.14, well=True, bare=False)
    p.update(o)
    t = Taille()
    line = trunk_line(p["h"], p["lean"], p["bend"], seed)
    cut = p["cut"]
    path, radii = trunk(t, line, p["trunk"], cut, sub(seed, 3), lod, p["bark"], p["layer"])
    if cut < 1:
        splinters(t, path[-1], radii[-1], sub(seed, 4), lod, tall=1.3)
    levels = p["levels"] if lod == 0 else max(int(p["levels"] * pick(lod, 1, 0.85, 0.75)), 5)
    flag_dir = sub(seed, 5).uniform(0, math.tau)
    for i in range(levels):
        u = i / (levels - 1)
        y = p["base"] + (0.975 - p["base"]) * u ** 0.94
        if y > cut:
            break
        g = sub(seed, 10, i)
        span = 1 - (y - p["base"]) / (1 - p["base"])
        prof = span ** p["power"] * (1 - p["belly"] * max(span - 0.62, 0) / 0.38) + 0.07
        n = max(round(p["per"] * (0.50 + 0.55 * span) * pick(lod, 1.0, 0.9, 0.8)), p["top"] if lod == 0 else 3)
        start = i * 2.399
        if not p["bare"]:   # coeur sombre : le tronc ne se voit qu'entre les étages
            m = pick(lod, 4, 4, 3)
            for k in range(m):
                a = start + math.tau * (k + 0.5) / m
                q, ln = on_line(line, y), p["r"] * prof * g.uniform(0.5, 0.7) * pick(lod, 1, 1.1, 1.3)
                e = q + around(a) * ln - UP * ln * (0.25 + 0.5 * p["droop"])
                e[1] = max(e[1], 0.03)
                t.card([q + UP * 0.05, e], unit(np.cross(around(a), UP)), ln * 1.1, p["tile"][0], p["tint"] * 0.42, around(a) + UP * 0.2, (0.1, 0.3), 0, 0.1)
        for k in range(n):
            b = sub(seed, 20, i, k)
            if b.random() < p["gaps"] * (1.6 if span > 0.6 else 1):
                continue
            a = start + math.tau * (k + b.uniform(-0.28, 0.28)) / n
            length = p["r"] * prof * (1 + b.uniform(-p["irregular"], p["irregular"]))
            if p["flag"]:  # port en drapeau : le côté au vent est rasé
                length *= 1 - p["flag"] * (0.5 - 0.5 * math.cos(a - flag_dir)) ** 1.2
            y2 = y + b.uniform(-0.5, 0.5) * (1.9 if p["bare"] else 0.8) / levels
            q = dict(p)
            q["droop"] = p["droop"] * (0.35 + 0.9 * span)
            q["rise"] = p["rise"] + 0.55 * (1 - span) ** 2
            (bare_bough if p["bare"] else frond)(t, on_line(line, min(y2, cut)), a, length, q, b, lod, 1 - span)
    if cut >= 1:   # flèche
        ln = p["h"] * 0.055 + 0.18
        q = line[-1] - UP * ln * 0.55
        m = pick(lod, 3, 2, 2)
        for k in range(m):
            a = k * math.pi / m
            t.card([q, q + UP * ln * 0.5, q + UP * ln], around(a), ln * 0.42, "meleze" if p["bare"] else p["tile"][-1], p["tint"] * 1.05,
                   UP * 0.4 + around(a + 1.57) * 0.2, (0.4, 1.0))
        if p["snowy"] > 0.6 and lod < 2 and not p["bare"]:
            t.dome(line[-1] - UP * ln * 0.30, 0.05 + ln * 0.08, 0.10 * p["snow"], sub(seed, 8), 1)
    if p["dead"] and lod == 0:  # bois mort sous la couronne
        g = sub(seed, 6)
        for k in range(int(p["dead"] * 160)):
            q = on_line(line, g.uniform(0.05, p["base"] + 0.05))
            d = around(g.uniform(0, 6.3)) + UP * g.uniform(-0.35, 0.05)
            e = q + d * g.uniform(0.35, 1.0) * min(p["trunk"] * 4, 1.0)
            t.tube([q, mix(q, e, 0.5) + UP * 0.03, e], [0.020, 0.013, 0.003], 3, p["bark"] * 0.95, g, 0.3, flex=(0, 0.4))
    if p["well"]:
        snow_well(t, min(max(p["trunk"] * 2.2, p["r"] * 0.28), p["trunk"] * 1.4 + 0.35), seed, lod)
    return t


# --- pins : touffes au bout de charpentières ----------------------------------

def tuft(t: Taille, c: np.ndarray, r: float, out: np.ndarray, p: dict, g, lod: int) -> None:
    """Touffe d'aiguilles : cartes en éventail autour du rameau, coussin de neige dessus."""
    axis = unit(out + UP * 0.55)
    n = pick(lod, 7, 4, 3)
    turn = g.uniform(0, 6.3)
    for k in range(n):
        a = turn + math.tau * k / n
        d = unit(around(a) * (1.0 if k % 2 else 0.6) + axis * 0.75 + UP * (0.1 if k % 2 else 0.5)) if lod < 2 else unit(axis + around(a) * 0.4)
        w = unit(np.cross(d, around(a + 1.1) + UP * 0.6))
        root = c - d * r * 0.35
        size = r * g.uniform(1.45, 1.75)
        spine = [root, root + d * size * 0.55, root + d * size - UP * size * 0.08] if lod == 0 else [root, root + d * size]
        tint = p["tint"] * g.uniform(0.85, 1.12)
        t.card(spine, w, size * 1.05, ("pin_a", "pin_b")[k % 2], np.array([tint * 0.62, tint * 1.08]), d * 0.6 + UP * 0.6, (0.3, 0.9))
    if g.random() < p["snowy"]:
        for k in range(pick(lod, 3, 2, 1)):   # coussins enfouis : les aiguilles percent autour
            q = c + UP * r * g.uniform(0.24, 0.40) + (out * 0.25 + around(turn + k * 2.1) * (0.36 if lod < 2 else 0)) * r
            t.dome(q, r * g.uniform(0.28, 0.42) * pick(lod, 1, 1.15, 1.25), r * 0.17 * p["snow"] * g.uniform(0.7, 1.3), g, min(lod + 1, 2), 0.4, around(turn + k) * 0.5, 0.28)


def pine(seed: int, lod: int, **o) -> Taille:
    """Arolle, pin à crochets, pin tordu : charpente visible et touffes denses."""
    p = dict(h=12.0, r=2.3, trunk=0.32, base=0.12, boughs=30, sub=2, tuft=1.05, power=0.55, rise=0.32, snow=1.0, snowy=0.8, lean=0.0, bend=0.03,
             tint=NEUTRE, bark=hexa("84705f"), layer="vieille", cut=1.0, flag=0.0, stems=1, belly=0.35, well=True, dead=0)
    p.update(o)
    t = Taille()
    for stem in range(p["stems"]):
        s = seed + stem * 101
        lean = p["lean"] + (0.28 if stem else 0)
        hs = p["h"] * (1 if stem == 0 else 0.72)
        line = trunk_line(hs, lean, p["bend"], s)
        path, radii = trunk(t, line, p["trunk"] * (1 if stem == 0 else 0.75), p["cut"], sub(s, 3), lod, p["bark"], p["layer"], 0.92)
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
            br = max(p["trunk"] * 0.22 * (0.4 + span), 0.018)
            if lod < 2:
                t.tube([q, knee, tip], [br, br * 0.7, br * 0.3], pick(lod, 6, 3), p["bark"], g, flex=(0.0, 0.5), layer=p["layer"])
            size = p["tuft"] * (0.55 + 0.5 * span) * g.uniform(0.82, 1.2) * pick(lod, 1, 1.1, 1.5)
            tuft(t, tip, size, out, p, g, lod)
            for k in range(pick(lod, p["sub"], min(p["sub"], 1), 0)):
                w = around(a + (0.9 if k % 2 else -0.9)) * size * 0.95
                c = mix(q, tip, 0.52 + 0.18 * k) + w * 0.75 - UP * size * 0.10
                if lod == 0:
                    e = mix(q, tip, 0.35)
                    t.tube([e, mix(e, c, 0.5) + UP * 0.04, c], [br * 0.5, br * 0.35, br * 0.15], 4, p["bark"], g, flex=(0.2, 0.5))
                tuft(t, c, size * 0.82, unit(out + w), p, g, lod)
        if p["cut"] >= 1:
            tuft(t, line[-1], p["tuft"] * 0.5, UP * 0.2, p, sub(s, 7), lod)
        else:
            splinters(t, path[-1], radii[-1], sub(s, 8), lod, hexa("a08a72"), 1.5)
        for k in range(pick(lod, p["dead"], p["dead"] // 2, 0)):  # charpentières mortes, argentées
            g = sub(s, 9, k)
            q = on_line(line, g.uniform(0.25, 0.95) * p["cut"])
            d = around(g.uniform(0, 6.3)) + UP * g.uniform(-0.1, 0.5)
            e = q + d * p["r"] * g.uniform(0.4, 0.8)
            grey = hexa("9a948c")
            t.tube([q, mix(q, e, 0.5) - UP * 0.05, e], [0.055, 0.035, 0.006], pick(lod, 5, 3), grey, g, 0.5, flex=(0, 0.2))
            if lod == 0:
                f = mix(q, e, 0.6)
                t.tube([f, f + UP * 0.25 + around(k) * 0.2, f + UP * 0.55 + around(k) * 0.3], [0.028, 0.018, 0.004], 4, grey, g, 0.3, flex=(0.1, 0.3))
    if p["well"]:
        snow_well(t, min(max(p["trunk"] * 2.2, p["r"] * 0.28), p["trunk"] * 1.4 + 0.30), seed, lod)
    return t


# --- feuillus nus ------------------------------------------------------------

def broadleaf(seed: int, lod: int, **o) -> Taille:
    """Feuillu d'hiver : charpente ramifiée, ramilles en cartes croisées, neige couchée sur les fourches."""
    p = dict(h=14.0, trunk=0.30, fork=0.34, spread=0.62, limbs=15, twigs=6, crook=0.13, up=0.50, bark=hexa("858078"), layer="hetre",
             tint=NEUTRE, leaf=None, leaves=0.0, snowy=0.7, snow=1.0, lean=0.0, bend=0.04, stems=1, wind=0.0, crown=1.0, well=True, cut=1.0)
    p.update(o)
    t = Taille()
    wind_dir = around(sub(seed, 5).uniform(0, math.tau))

    def grow(a, d, length, r, g, depth):
        """Branche tordue, et sa neige si elle est peu inclinée."""
        steps = pick(lod, 5 - depth, 2, 1)
        pts, here, dirn = [a], a, d
        for i in range(4):
            dirn = unit(dirn + g.normal(0, p["crook"] * (1 + depth * 0.4), 3) + UP * 0.05 * depth + wind_dir * p["wind"] * 0.18)
            here = here + dirn * length / 4
            pts.append(here)
        path = [on_line(pts, s) for s in np.linspace(0, 1, steps + 1)]
        flex = (0.15 * depth, 0.2 + 0.2 * depth)
        if lod < 2 or depth == 1:
            t.tube(path, [r * (1 - 0.72 * k / steps) for k in range(steps + 1)], pick(lod, 7 - 2 * (depth - 1), 3, 3), p["bark"], g, catch=0.75, flex=flex, layer=p["layer"])
        if lod < 2 and g.random() < p["snowy"] and unit(pts[-1] - pts[0])[1] < 0.80:
            along = unit((pts[-1] - pts[0]) * v3(1, 0, 1))
            t.drift([on_line(pts, s) + UP * r * 0.6 for s in (0.05, 0.3, 0.6, 0.85)], [r * k * p["snow"] for k in (1.0, 0.95, 0.75, 0.5)],
                    (r * 0.7 + 0.025) * p["snow"], unit(np.cross(along, UP)), g, lod, flex)
        return pts, dirn

    for stem in range(p["stems"]):
        s = seed + stem * 77
        g = sub(s, 40)
        lean = p["lean"] + (0.20 if p["stems"] > 1 else 0)
        line = trunk_line(p["h"] * (1 - 0.13 * stem), lean, p["bend"], s)
        if p["wind"]:
            line = [q + wind_dir * p["wind"] * p["h"] * 0.35 * (i / (len(line) - 1)) ** 2 for i, q in enumerate(line)]
        top = 0.90 * p["cut"]
        trunk(t, line, p["trunk"], top, g, lod, p["bark"], p["layer"], 0.88)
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
            pts, dirn = grow(on_line(line, y), d, length, r0, b, 1)
            twigs = max(round(p["twigs"] * (1 - 0.6 * max(u, 0) ** 1.5) * (1 - 0.35 * p["wind"])), 1)   # la cime s'éclaircit
            for k in range(twigs + 1):
                e = sub(s, 60, i, k)
                last = k == twigs
                q = on_line(pts, 0.98 if last else 0.32 + 0.66 * (k + 0.5) / twigs)
                d2 = unit(dirn + (0 if last else around(e.uniform(0, math.tau)) * 0.95) + UP * 0.22 + wind_dir * p["wind"] * 0.8)
                l2 = length * 0.46 * e.uniform(0.7, 1.3)
                pts2, d3 = grow(q, d2, l2, r0 * 0.36, e, 2) if not last and lod < 2 else ([q, q + d2 * l2 * 0.2], d2)
                ln = l2 * 1.10 + 0.45
                for m in range(pick(lod, 4, 3, 2) - (1 if u > 0.7 or p["wind"] else 0)):   # ramilles
                    st = on_line(pts2, 0.98 if m == 0 else e.uniform(0.2, 0.75))
                    dd = unit(d3 + e.normal(0, 0.12 if m == 0 else 0.55, 3) + wind_dir * p["wind"] * 0.5)
                    w = unit(np.cross(dd, e.normal(0, 1, 3)))
                    size = ln * (1 if m == 0 else e.uniform(0.6, 0.9)) * pick(lod, 1, 1.12, 1.3)
                    tint = p["tint"] * e.uniform(0.85, 1.15)
                    nn = UP * 0.6 + dd * 0.45
                    mid = st + dd * size * 0.5 + e.normal(0, 0.03, 3) * size
                    spine = [st, mid, st + dd * size + UP * size * 0.05] if lod == 0 else [st, st + dd * size]
                    t.card(spine, w, size * 0.68, "ramille", tint, nn, (0.4, 1.0), 0, 0.55, flip=bool(e.random() < 0.5))
                    if m == 0 and lod < 2 or m == 1 and lod == 0:
                        t.card(spine, unit(np.cross(dd, w)), size * 0.60, "ramille", tint * 0.93, nn, (0.4, 1.0), 0, 0.55)
                    if p["leaf"] is not None and p["leaves"] and lod < 2:   # feuilles sèches retenues, pliées
                        for z in range(int(p["leaves"] * pick(lod, 26, 9))):
                            c = st + dd * size * e.uniform(0.15, 0.95) + (w * e.normal(0, 0.12) + np.cross(dd, w) * e.normal(0, 0.12)) * size
                            r = e.uniform(0.028, 0.045) * pick(lod, 1, 1.9)
                            x1, x2 = unit(e.normal(0, 1, 3)) * r, unit(e.normal(0, 1, 3) - UP * 0.8) * r
                            brown = p["leaf"] * e.uniform(0.75, 1.2)
                            t.tri(c - x1, c + x2 * 1.9, c + x1, brown, 0.4, normal=unit(nn + x1 * 8), flex=(0.7, 1, 0.7))
                            t.tri(c - x1, c + x1, c - x2 * 1.3, brown * 0.85, 0.4, normal=unit(nn - x1 * 8), flex=(0.7, 0.7, 1))
    if p["well"]:
        snow_well(t, p["trunk"] * 1.5 + 0.12, seed, lod)
    return t


# --- catalogue ----------------------------------------------------------------

FIR, SUBALP, CARPATH = np.array([0.50, 0.50, 0.49]), np.array([0.50, 0.53, 0.60]), np.array([0.47, 0.49, 0.46])
MELEZE, PIN = np.array([0.56, 0.52, 0.47]), np.array([0.52, 0.50, 0.46])

TREES: dict[str, tuple] = {}


def add(family: str, make, base: dict, variants: dict[str, dict]) -> None:
    for i, (name, extra) in enumerate(variants.items()):
        TREES[f"{family}_{name}"] = (make, {"seed": sum(map(ord, family)) * 7 + i * 13, **base, **extra})


# Épicéa commun : branches tombantes, extrémités relevées, longues draperies.
add("epicea", conifer, {}, {
    "jeune": dict(h=5.2, r=1.45, trunk=0.10, base=0.03, levels=14, per=7, droop=0.22, rise=0.2, snow=0.9),
    "adulte": dict(h=15.5, r=2.6),
    "elance": dict(h=19.0, r=2.45, levels=18, per=7, trunk=0.28, power=0.95, base=0.14, irregular=0.2),
    "vieux": dict(h=21.0, r=3.4, levels=17, trunk=0.42, base=0.17, droop=0.6, fold=0.95, gaps=0.13, irregular=0.28, power=0.7, belly=0.15),
    "penche": dict(h=14.0, r=2.3, lean=0.13, bend=0.05, gaps=0.12, irregular=0.25),
    "casse": dict(h=17.0, r=2.8, cut=0.62, gaps=0.16, irregular=0.3, base=0.12),
    "charge": dict(h=14.5, r=2.0, droop=0.85, rise=0.02, snow=2.3, snowy=1.0, fold=0.8, per=8),
})
# Sapin pectiné (et sapin de Sakhaline) : étages plats, cime en nid, bleu vert.
add("sapin", conifer, dict(droop=0.16, rise=0.05, curl=0.06, fold=0.22, wide=0.60, tint=FIR, tile=("sapin",), drape=0.0, bark=hexa("8a867f"), power=0.62, belly=0.12, levels=13, per=8), {
    "jeune": dict(h=4.6, r=1.55, trunk=0.10, base=0.03, levels=12, per=7),
    "adulte": dict(h=15.0, r=2.7),
    "vieux": dict(h=20.0, r=3.2, power=0.42, base=0.25, trunk=0.44, gaps=0.12, irregular=0.25, levels=13),
    "charge": dict(h=13.0, r=2.35, droop=0.5, snow=2.4, snowy=1.0),
    "penche": dict(h=13.5, r=2.5, lean=0.10, bend=0.06, gaps=0.14, irregular=0.3),
})
# Sapin subalpin des Tetons : flèche étroite, branches courtes.
add("subalpin", conifer, dict(r=1.35, h=15.0, droop=0.55, rise=0.06, fold=0.7, wide=0.68, tint=SUBALP, tile=("sapin", "epicea_b"), drape=0.14, levels=19, per=7, power=0.75, trunk=0.20, bark=hexa("87827b")), {
    "jeune": dict(h=5.0, r=0.95, levels=13, trunk=0.09, base=0.03, per=6),
    "fleche": dict(),
    "large": dict(h=16.5, r=1.8, levels=18, base=0.05),
    "vieux": dict(h=18.5, r=1.6, gaps=0.2, irregular=0.3, base=0.13, levels=20),
    "charge": dict(h=13.0, r=1.35, droop=0.95, snow=2.6, snowy=1.0, levels=16),
    "penche": dict(h=12.5, r=1.25, lean=0.12, gaps=0.12, levels=16),
})
# Épicéa des Carpates : colonne serrée et haute.
add("carpates", conifer, dict(h=19.0, r=2.05, levels=20, per=7, power=0.6, belly=0.1, droop=0.5, tint=CARPATH, trunk=0.29, base=0.12, wide=0.60), {
    "jeune": dict(h=6.0, r=1.3, levels=14, trunk=0.11, base=0.03),
    "colonne": dict(),
    "haut": dict(h=23.0, r=2.2, base=0.20, levels=20, irregular=0.2),
    "vieux": dict(h=22.0, r=2.7, gaps=0.15, irregular=0.28, trunk=0.4, base=0.2, droop=0.7),
    "casse": dict(h=19.5, r=2.1, cut=0.7, gaps=0.15, irregular=0.25),
    "charge": dict(h=17.0, r=1.8, droop=0.9, snow=2.3, snowy=1.0, levels=17),
})
# Mélèze d'Europe en hiver : nu, blond, rameaux pendants.
add("meleze", conifer, dict(h=16.0, r=2.9, bare=True, wide=0.40, droop=0.22, rise=0.10, curl=0.16, levels=20, per=8, tint=MELEZE, layer="vieille", bark=hexa("83695a"), power=0.8, snow=0.55, snowy=0.5, gaps=0.17, irregular=0.42, trunk=0.28, base=0.14, dead=0.08), {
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
    "jeune": dict(h=4.2, r=0.95, boughs=16, trunk=0.12, tuft=0.65, sub=1, base=0.05),
    "adulte": dict(h=12.5, r=2.1),
    "vieux": dict(h=14.5, r=3.0, trunk=0.58, boughs=31, bend=0.07, base=0.2, tuft=1.28, belly=0.1, dead=4),
    "candelabre": dict(h=11.0, r=2.6, stems=2, boughs=22, trunk=0.44, bend=0.09, dead=3, sub=2, tuft=1.03),
    "casse": dict(h=12.0, r=3.0, cut=0.66, trunk=0.55, boughs=31, dead=7, tuft=1.12),
    "tordu": dict(h=6.5, r=2.4, flag=0.7, lean=0.2, bend=0.13, trunk=0.38, boughs=21, dead=5, tuft=0.95),
})
# Pin à crochets, et sa forme couchée (pin mugo).
add("crochets", pine, dict(h=8.5, r=2.0, tint=PIN * 0.94, bark=hexa("6e655d"), tuft=0.83, rise=0.6, power=0.7, boughs=32, trunk=0.22, belly=0.2, base=0.08), {
    "jeune": dict(h=3.2, r=1.1, boughs=15, trunk=0.10, tuft=0.56, sub=2),
    "adulte": dict(),
    "tordu": dict(h=6.0, r=2.4, lean=0.16, bend=0.15, boughs=25, dead=3),
    "couche": dict(h=2.1, r=2.6, stems=3, bend=0.12, trunk=0.15, boughs=19, rise=0.5, tuft=0.77, sub=2, power=0.3, belly=0, base=0.12, well=False),
})
# Pin tordu (lodgepole) : fût nu et houppier court.
add("lodgepole", pine, dict(h=17.0, r=1.5, base=0.42, trunk=0.22, boughs=32, tuft=0.79, tint=PIN * 1.08, bark=hexa("8a6f5d"), power=0.5, bend=0.015, dead=6), {
    "fut": dict(), "court": dict(h=11.5, r=1.6, base=0.25, dead=4),
})
# Hêtre nu : écorce d'argent, feuilles sèches retenues sur les jeunes.
add("hetre", broadleaf, dict(leaf=hexa("9c6a42"), leaves=0.04), {
    "jeune": dict(h=6.0, trunk=0.10, limbs=11, twigs=3, leaves=0.75, fork=0.15),
    "adulte": dict(h=17.0, trunk=0.34, limbs=9),
    "vieux": dict(h=19.0, trunk=0.60, limbs=13, spread=0.95, fork=0.24, crook=0.16, crown=1.15),
    "cepee": dict(h=12.0, trunk=0.22, stems=3, limbs=8, twigs=3, crook=0.14),
    "drapeau": dict(h=6.5, trunk=0.30, limbs=13, wind=0.75, fork=0.14, crook=0.2, bend=0.1, leaves=0.12),
    "charge": dict(h=13.0, trunk=0.28, snowy=1.0, spread=0.85, up=0.35, snow=1.7, leaves=0),
})
# Bouleau d'Erman : troncs clairs et tors, écorce qui pèle.
add("bouleau", broadleaf, dict(bark=hexa("cfc4b6"), layer="bouleau", tint=np.array([0.47, 0.45, 0.45]), crook=0.17, bend=0.08), {
    "jeune": dict(h=6.0, trunk=0.09, limbs=10, twigs=3),
    "adulte": dict(h=12.0, trunk=0.28, limbs=9),
    "tors": dict(h=10.0, trunk=0.36, bend=0.16, crook=0.26, spread=0.95, fork=0.2),
    "cepee": dict(h=10.5, trunk=0.22, stems=3, limbs=8, twigs=3, fork=0.25),
    "vieux": dict(h=13.0, trunk=0.52, spread=1.0, crook=0.22, fork=0.22, crown=1.2),
    "charge": dict(h=9.5, trunk=0.26, snowy=1.0, spread=0.9, up=0.3, snow=1.7),
})
# Tremble : fûts droits, pâles, marqués d'yeux noirs.
add("tremble", broadleaf, dict(bark=hexa("cbc9b8"), layer="bouleau", tint=np.array([0.52, 0.51, 0.50]), fork=0.5, spread=0.5, up=0.75, crown=0.62, bend=0.02, crook=0.12), {
    "jeune": dict(h=6.5, trunk=0.08, limbs=10, twigs=3, fork=0.35),
    "adulte": dict(h=15.0, trunk=0.22, limbs=9),
    "bosquet": dict(h=13.5, trunk=0.17, stems=3, limbs=8, twigs=3),
    "penche": dict(h=12.0, trunk=0.19, lean=0.14, bend=0.05, limbs=8),
})


def make_tree(name: str, lod: int) -> Taille:
    make, options = TREES[name]
    options = dict(options)
    return make(options.pop("seed"), lod, **options)
