"""Lit des rivières : profil en long lissé et toujours descendant, relief raccordé aux berges.

Le relief mesuré monte et descend sous la ligne d'OpenStreetMap ; suivi tel quel, il coupe l'eau en escalier.
On garde le tracé et la largeur, et l'on corrige seulement la hauteur, près de l'eau.
Rien ne bouge sous une piste, un bâtiment ou un pylône : l'eau y passe dessous.
"""
from __future__ import annotations

import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter1d
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, Polygon

from .config import Station, sample
from .network import densify
from .water import falling, raster

STEP = 3.0
BANK = 0.55     # berge au-dessus de l'eau (m)
ROOF = 1.1      # épaisseur gardée au-dessus de l'eau sous une piste (m)
SMOOTH = 15.0   # lissage du profil en long (m)
CLIFF = 6.0          # au bord de l'eau, ce qui dépasse de plus est une paroi : elle reste (m)
STEEP = 1.4     # pente laissée au versant, depuis la berge
CALM = 0.9      # un lac ou un confluent ne tire le niveau que s'il est à portée
MERGE = 1.5     # remontée admise d'un bras jusqu'à celui qu'il recouvre (m)


def is_big(s: dict) -> bool:
    return not s["intermittent"] and (s["kind"] == "river" or s["width"] > 7) and len(s["line"]) > 1


def freedom(st: Station, sdf: np.ndarray, runs: list[dict], buildings: list[list[float]], lifts: list[dict]) -> np.ndarray:
    """1 là où le relief peut changer, 0 sur une piste, contre un bâtiment, une gare ou un pylône."""
    free = np.clip((-sdf - 2) / 8, 0, 1)
    solid = []
    for x, z, a, b, turn, *_ in buildings:
        u, v = np.array([np.cos(turn), np.sin(turn)]) * a / 2, np.array([-np.sin(turn), np.cos(turn)]) * b / 2
        solid.append(Polygon([(x, z) + u + v, (x, z) + u - v, (x, z) - u - v, (x, z) - u + v]))
    if solid:
        free = np.minimum(free, np.clip((distance_transform_edt(~raster(st, solid, touched=True)) * st.cell - 2) / 6, 0, 1))
    lines = [densify(l, 3.0) for r in runs for l in r["lines"]]
    posts = [(p[0], p[2]) for l in lifts for p in l["points"]]
    ends = [(p[0], p[2]) for l in lifts for p in (l["points"][0], l["points"][-1])]
    c, r = np.meshgrid(np.arange(st.cols), np.arange(st.rows))
    xz = np.stack([c * st.cell - st.size_x / 2, r * st.cell - st.size_z / 2], -1)
    for pts, near in ((np.vstack(lines) if lines else [], 6.0), (posts, 5.0), (ends, 14.0)):
        if len(pts):
            away = cKDTree(np.array(pts, float)).query(xz, distance_upper_bound=near + 7)[0]
            free = np.minimum(free, np.clip((away - near) / 6, 0, 1))
    return free


def profile(ground: np.ndarray, cap: np.ndarray, cuts: list[int]) -> np.ndarray:
    """Entre le profil isotone et l'enveloppe basse, lissé entre deux cascades, jamais au-dessus de `cap`."""
    y = 0.5 * falling(ground) + 0.5 * np.minimum.accumulate(ground)
    y = np.minimum.accumulate(np.minimum(y, cap))
    edges = [0, *sorted(cuts), len(y)]
    for _ in range(2):
        for a, b in zip(edges, edges[1:]):
            if b - a > 2:
                y[a:b] = gaussian_filter1d(y[a:b], SMOOTH / STEP, mode="nearest")
        y = np.minimum.accumulate(np.minimum(y, cap))
    return y


def carve(st: Station, game: np.ndarray, water: dict, lakes: list[dict], free: np.ndarray) -> np.ndarray:
    """Corrige `water["streams"][..]["line"][..][1]` et renvoie le relief creusé."""
    beds = []
    for k, s in enumerate(water["streams"]):
        if not is_big(s):
            continue
        line = np.array(s["line"], float)
        geom = LineString(line[:, [0, 2]])
        n = max(3, int(geom.length / STEP) + 1)
        at = np.linspace(0, geom.length, n)
        p = np.array([geom.interpolate(d).coords[0] for d in at])
        t = np.gradient(p, axis=0)
        side = np.stack([t[:, 1], -t[:, 0]], 1) / np.maximum(np.hypot(*t.T), 1e-6)[:, None] * s["width"] / 2
        rows = [sample(game, st, q[:, 0], q[:, 1]) for q in (p, p + side, p - side)]
        low = np.min(rows, 0)
        room = np.min([sample(free, st, q[:, 0], q[:, 1]) for q in (p, p + side * 1.6, p - side * 1.6)], 0)
        cap = np.where(room > 0.98, np.inf, low - ROOF)
        cuts = [int(np.argmin(np.hypot(*(p - (f[e][0], f[e][2])).T))) for f in water["falls"] if f["stream"] == k for e in ("top", "bottom")]
        beds.append({"s": s, "geom": geom, "at": at, "p": p, "y": profile(low - BANK * 0.5, cap, cuts), "cap": cap, "line": line})
    if not beds:
        return game
    for _ in range(4):
        _join(beds, lakes)
        _merge(beds)

    pts = np.vstack([b["p"] for b in beds])
    level = np.concatenate([b["y"] for b in beds])
    half = np.concatenate([np.full(len(b["p"]), b["s"]["width"] / 2) for b in beds])
    c, r = np.meshgrid(np.arange(st.cols), np.arange(st.rows))
    xz = np.stack([c * st.cell - st.size_x / 2, r * st.cell - st.size_z / 2], -1)
    dist, idx = cKDTree(pts).query(xz, distance_upper_bound=80)
    ok = np.isfinite(dist)
    i, d = idx[ok], dist[ok]
    edge = half[i] + 0.7 * st.cell
    target, old = level[i] + BANK, game[ok]
    # Un versant réel reste haut près de l'eau : on taille seulement ce qui surplombe la berge, et pas plus loin
    # (une falaise ou un barrage gardent leur face).
    # Un creux plus bas que l'eau remonte en pente douce.
    out_ = np.maximum(d - edge, 0)
    w = np.clip(1 - out_ / (2.5 * st.cell + 3.0 * np.maximum(target - old, 0)), 0, 1)
    near = np.clip(1 - (out_ - st.cell) / (1.5 * st.cell), 0, 1)
    near *= np.where(d > half[i] + 0.35 * st.cell, np.clip(2 - (old - target) / CLIFF, 0, 1), 1)
    new = np.where(old > target, old - np.maximum(old - target - STEEP * out_, 0) * near, old + (target - old) * w * w * (3 - 2 * w))
    out = game.copy()
    out[ok] += (new - old) * free[ok]
    for b in beds:
        d = [b["geom"].project(Point(x, z)) for x, _, z in b["line"]]
        for q, v in zip(b["s"]["line"], np.minimum.accumulate(np.interp(d, b["at"], b["y"]))):
            q[1] = round(float(v), 2)
    return out.astype(np.float32)


def _join(beds: list[dict], lakes: list[dict]) -> None:
    """Bout d'une rivière : même niveau que le lac ou la rivière qui la reçoit."""
    for b in beds:
        goal = next((l["level"] for l in lakes if l["poly"].distance(Point(b["p"][-1])) < 1), None)
        if goal is None:
            for o in beds:
                d = np.hypot(*(o["p"] - b["p"][-1]).T)
                if o is not b and d.min() < 2.5:
                    goal = float(o["y"][d.argmin()])
        y = b["y"]
        if goal is not None and -CALM < y[-1] - goal < 3:
            y = np.maximum(y, goal)
            y -= (y[-1] - goal) * np.clip(1 - (b["at"][-1] - b["at"]) / 40, 0, 1)
        top = next((l["level"] for l in lakes if l["poly"].distance(Point(b["p"][0])) < 1), None)
        if top is not None and abs(top - y[0]) < 3:
            y = np.minimum(y, top)
        b["y"] = np.minimum.accumulate(y)


def _merge(beds: list[dict]) -> None:
    """Deux bras qui se recouvrent sont une même eau : le plus court prend le niveau du plus long, sur toute la longueur commune."""
    order = sorted(beds, key=lambda b: -b["geom"].length)
    for i, b in enumerate(order):
        # Une rivière qui en prolonge une autre ne part pas plus haut que son arrivée.
        for o in beds:
            d = np.hypot(*(o["p"] - b["p"][0]).T)
            if o is not b and d.min() < 2.5:
                b["y"] = np.minimum(b["y"], o["y"][d.argmin()])
        for o in order[:i]:
            d, j = cKDTree(o["p"]).query(b["p"])
            want = o["y"][j]
            gap = want - b["y"]
            take = (d < (b["s"]["width"] + o["s"]["width"]) * 0.45) & (gap < MERGE)
            if not take.any():
                continue
            y = np.where(take, want, b["y"])
            # En amont du contact : jamais plus bas que lui, et une descente en rampe plutôt qu'une marche.
            y = np.maximum(y, np.maximum.accumulate(np.where(take, want, -np.inf)[::-1])[::-1])
            low = np.where(take & (gap < 0), want + 0.3 * b["at"], np.inf)
            y = np.minimum(y, np.minimum.accumulate(low[::-1])[::-1] - 0.3 * b["at"])
            b["y"] = np.minimum.accumulate(y)
