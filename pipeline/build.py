"""Assemble une station : relief lissé, surfaces, forêts, réseau, activités.

Usage : python -m pipeline.build [station ...]   (toutes par défaut)
"""
from __future__ import annotations

import gzip
import json
import math
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image
from rasterio.features import rasterize
from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, Polygon

from . import landcover, osm, relief
from .config import OUTPUT, Station, all_ids, load_station, sample
from .network import HALF_WIDTH, build_lifts, build_runs, densify

CHUNK_M = 256   # tuile de forêt
BOUNDS_CELLS = 16  # bloc min/max pour le quadtree du terrain
SDF_RANGE = 32.0   # le canal « piste » code -32..+32 m
KINDS = ("conifer", "larch", "birch")
PEAKS_MAX, HUTS_MAX = 30, 45


# --- pistes dans le relief ---------------------------------------------------

class PisteField:
    """Distance signée au bord de piste, direction et altitude lissée de l'axe."""

    def __init__(self, st: Station, runs: list[dict], areas: list[Polygon], height: np.ndarray) -> None:
        pts, elev, ang, half = [], [], [], []
        for r in runs:
            if r["difficulty"] == "itineraire":
                continue  # non damé : la neige reste naturelle
            for line in r["lines"]:
                p = densify(line, st.cell * 0.6)
                h = gaussian_filter1d(sample(height, st, p[:, 0], p[:, 1]), 22.0 / (st.cell * 0.6), mode="nearest")
                d = np.gradient(gaussian_filter1d(p, 3, axis=0, mode="nearest"), axis=0)
                pts.append(p); elev.append(h); ang.append(np.arctan2(d[:, 1], d[:, 0]))
                half.append(np.full(len(p), HALF_WIDTH[r["difficulty"]]))
        self.st = st
        shape = (st.rows, st.cols)
        self.sdf = np.full(shape, -SDF_RANGE, np.float32)
        self.axis_h = np.zeros(shape, np.float32)
        self.angle = np.zeros(shape, np.float32)
        self.near = np.zeros(shape, bool)
        if pts:
            p = np.vstack(pts)
            tree = cKDTree(p)
            c, r = st.grid_index(p[:, 0], p[:, 1])
            seed = np.ones(shape, bool)
            seed[np.clip(np.round(r).astype(int), 0, st.rows - 1), np.clip(np.round(c).astype(int), 0, st.cols - 1)] = False
            rr, cc = np.nonzero(distance_transform_edt(seed) * st.cell < 60)
            xz = np.stack([cc * st.cell - st.size_x / 2, rr * st.cell - st.size_z / 2], 1)
            dist, idx = tree.query(xz)
            self.sdf[rr, cc] = np.clip(np.concatenate(half)[idx] - dist, -SDF_RANGE, SDF_RANGE)
            self.axis_h[rr, cc] = np.concatenate(elev)[idx]
            self.angle[rr, cc] = np.concatenate(ang)[idx]
            self.near[rr, cc] = True
        if areas:
            mask = rasterize([(_flip(a), 1) for a in areas], shape, transform=st.transform, dtype=np.uint8).astype(bool)
            inner = np.where(mask, distance_transform_edt(mask), -distance_transform_edt(~mask)) * st.cell
            self.sdf = np.maximum(self.sdf, np.clip(inner - st.cell / 2, -SDF_RANGE, SDF_RANGE)).astype(np.float32)

    def groom(self, height: np.ndarray) -> np.ndarray:
        """Rapproche la piste de l'altitude de son axe (moins de dévers), puis lisse."""
        w = np.clip((self.sdf + 14) / 22, 0, 1)
        w = w * w * (3 - 2 * w)
        delta = np.where(self.near, np.clip(self.axis_h - height, -9, 9), 0.0)
        flat = height + delta * w * 0.6
        soft = gaussian_filter(flat, 1.6)
        return (flat * (1 - w) + soft * w).astype(np.float32)


def _flip(poly: Polygon) -> Polygon:
    """Repère du jeu (z au sud) -> repère carte (y au nord) pour rasterio."""
    return Polygon([(x, -z) for x, z in poly.exterior.coords])


# --- éléments posés ----------------------------------------------------------

def slope_deg(st: Station, h: np.ndarray) -> np.ndarray:
    gz, gx = np.gradient(h, st.cell)
    return np.degrees(np.arctan(np.hypot(gx, gz)))


def build_buildings(st: Station, raw: list[dict]) -> list[list[float]]:
    """Rectangles orientés [x, z, longueur, largeur, angle, hauteur]."""
    out = []
    for b in raw:
        geom = b.get("geometry") or []
        if len(geom) < 4:
            continue
        poly = Polygon([st.to_xz(g["lon"], g["lat"]) for g in geom]).buffer(0)
        if poly.is_empty or poly.area < 25 or not st.inside(poly.centroid.x, poly.centroid.y, 60):
            continue
        box = list(poly.minimum_rotated_rectangle.exterior.coords)
        a, b2, c = np.array(box[0]), np.array(box[1]), np.array(box[2])
        u, v = b2 - a, c - b2
        if np.hypot(*u) < np.hypot(*v):
            u, v = v, u
        length, width = float(np.hypot(*u)), float(np.hypot(*v))
        fill = math.sqrt(poly.area / max(length * width, 1))  # formes en L : on réduit un peu
        center = poly.centroid
        try:
            levels = float(str(b.get("tags", {}).get("building:levels", "")).split(";")[0])
        except ValueError:
            levels = 2 if poly.area < 220 else (3 if poly.area < 600 else 4)
        height = min(max(levels, 1), 12) * 2.9 + 1
        out.append([round(center.x, 1), round(center.y, 1), round(length * fill, 1), round(width * fill, 1),
                    round(math.atan2(u[1], u[0]), 3), round(height, 1)])
    return out


def build_poi(st: Station, raw: list[dict], real: np.ndarray) -> list[dict]:
    kinds, seen = {}, set()
    for e in raw:
        t = e.get("tags", {})
        c = e.get("center", e)
        if "lat" not in c:
            continue
        x, z = st.to_xz(c["lon"], c["lat"])
        if not st.inside(x, z, 120):
            continue
        name = t.get("name:fr") or t.get("name:en") or t.get("name", "")
        from .network import split_names
        names = split_names(name)
        name = names[0] if names else ""
        if t.get("natural") == "peak":
            kind = "sommet"
        elif t.get("tourism") in ("alpine_hut", "wilderness_hut"):
            kind = "refuge"
        elif t.get("amenity") == "restaurant":
            kind = "restaurant"
        elif t.get("tourism") == "viewpoint":
            kind, name = "panorama", name or "Point de vue"
        elif t.get("waterway") == "waterfall":
            kind, name = "cascade", name or "Cascade gelée"
        elif t.get("natural") == "glacier":
            kind = "glacier"
        else:
            kind = "chapelle"
        if not name or (kind, name) in seen:
            continue
        seen.add((kind, name))
        alt = float(sample(real, st, x, z))
        kinds.setdefault(kind, []).append({"kind": kind, "name": name, "x": round(float(x), 1), "z": round(float(z), 1), "alt": round(alt)})
    out = []
    for kind, items in kinds.items():
        items.sort(key=lambda p: -p["alt"])
        kept: list[dict] = []
        gap = 250 if kind in ("restaurant", "panorama") else 80
        for p in items:  # évite les grappes de restaurants au village
            if all(math.hypot(p["x"] - q["x"], p["z"] - q["z"]) > gap for q in kept):
                kept.append(p)
        out += kept[:PEAKS_MAX if kind == "sommet" else HUTS_MAX]
    return out


def build_trees(st: Station, cover: dict, field: PisteField, slope: np.ndarray, lifts: list[dict],
                buildings: list, runs: list[dict], rng: np.random.Generator) -> tuple[bytes, list[list[int]]]:
    """Arbres groupés par tuile de 256 m, 4 octets chacun : x, z (m), taille, essence + rotation."""
    n = int(st.size_x * st.size_z / 62)
    x = rng.uniform(-st.size_x / 2, st.size_x / 2, n)
    z = rng.uniform(-st.size_z / 2, st.size_z / 2, n)
    dens = sample(cover["forest"], st, x, z)
    # Bosquets naturels : bruit doux qui ouvre des clairières skiables.
    noise = gaussian_filter(rng.standard_normal((st.rows, st.cols)), 28 / st.cell)
    clear = np.clip(0.85 + sample(noise / noise.std(), st, x, z) * 0.35, 0.25, 1)
    keep = rng.random(n) < np.clip((dens - 0.12) * 1.5, 0, 1) * clear
    keep &= sample(field.sdf, st, x, z) < -3
    keep &= sample(slope, st, x, z) < 52
    keep &= sample(cover["water"], st, x, z) < 0.2
    x, z = x[keep], z[keep]

    def far_from(points: np.ndarray, radius: float) -> np.ndarray:
        return cKDTree(points).query(np.stack([x, z], 1), distance_upper_bound=radius)[0] == np.inf

    axes = [densify(l["line"], 4) for l in lifts]
    if axes:
        k = far_from(np.vstack(axes), 9); x, z = x[k], z[k]
    if buildings:
        b = np.array(buildings)
        k = far_from(b[:, :2], 11); x, z = x[k], z[k]
    glade = [densify(l, 5) for r in runs if r["difficulty"] == "itineraire" for l in r["lines"]]
    if glade:  # itinéraires : sous-bois éclairci
        k = far_from(np.vstack(glade), 14) | (rng.random(len(x)) < 0.12); x, z = x[k], z[k]
    mix = np.array([st.raw["forest"].get(k, 0) for k in KINDS])
    kind = rng.choice(3, len(x), p=mix / mix.sum())
    size = np.clip(rng.normal(0.5, 0.2, len(x)), 0.05, 1)
    # tri par tuile, puis essence, puis ordre aléatoire (le LOD lointain ne garde que le début de chaque essence)
    nx, nz = math.ceil(st.size_x / CHUNK_M), math.ceil(st.size_z / CHUNK_M)
    cx = np.minimum(((x + st.size_x / 2) // CHUNK_M).astype(int), nx - 1)
    cz = np.minimum(((z + st.size_z / 2) // CHUNK_M).astype(int), nz - 1)
    order = np.lexsort((rng.random(len(x)), kind, cz * nx + cx))
    x, z, kind, size, cx, cz = (a[order] for a in (x, z, kind, size, cx, cz))
    data = np.stack([
        (x + st.size_x / 2 - cx * CHUNK_M).clip(0, 255), (z + st.size_z / 2 - cz * CHUNK_M).clip(0, 255),
        size * 255, kind * 64 + rng.integers(0, 64, len(x))], 1).astype(np.uint8)
    ids, start, count = np.unique(cz * nx + cx, return_index=True, return_counts=True)
    return data.tobytes(), [[int(i % nx), int(i // nx), int(s), int(c), *np.bincount(kind[s:s + c], minlength=3).tolist()]
                            for i, s, c in zip(ids, start, count)]


def matches(name: str, wanted: list[str]) -> bool:
    return any(w.lower() in name.lower() for w in wanted)


def pick_run(runs: list[dict], wanted: list[str], min_len: float = 400) -> dict | None:
    """Première piste nommée de la liste, sinon la plus longue rouge/bleue."""
    named = [r for r in runs if r["tracked"] and r["length_m"] >= min_len]
    for w in wanted:
        hit = [r for r in named if w.lower() in r["name"].lower()]
        if hit:
            return max(hit, key=lambda r: r["length_m"])
    return max(named, key=lambda r: r["length_m"], default=None)


def along(line: LineString, d: float) -> tuple[float, float, float]:
    """Point et cap (radians) à la distance d."""
    a, b = line.interpolate(max(d - 8, 0)), line.interpolate(min(d + 8, line.length))
    p = line.interpolate(d)
    return p.x, p.y, math.atan2(b.y - a.y, b.x - a.x)


def clear_start(line: LineString, lifts: list[dict], buildings: list) -> tuple[float, float, float]:
    """Premier point de la piste dégagé des gares et des bâtiments, pour que la caméra voie le skieur."""
    solids = [(p[0], p[2], 34.0) for l in lifts for p in (l["points"][0], l["points"][-1])]
    solids += [(b[0], b[1], 20.0 + max(b[2], b[3]) / 2) for b in buildings]
    end = min(line.length * 0.4, 240)
    for d in range(12, max(13, int(end)), 6):
        x, z, a = along(line, d)
        if all(math.hypot(x - sx, z - sz) > r for sx, sz, r in solids):
            return x, z, a
    return along(line, 12)


def build_slaloms(st: Station, runs: list[dict], real: np.ndarray) -> list[dict]:
    chosen = []
    first = pick_run(runs, st.raw.get("slalom_piste", []), 350)
    pool = sorted((r for r in runs if r["tracked"] and r["difficulty"] in ("bleue", "rouge") and r["length_m"] > 500
                   and 14 < 100 * r["vertical_m"] / r["length_m"] < 34), key=lambda r: -r["vertical_m"])
    for r in ([first] if first else []) + pool[::max(1, len(pool) // 4)]:
        if r not in chosen and len(chosen) < 3:
            chosen.append(r)
    out = []
    for r in chosen:
        line, count = r["main"], 14
        gap = min(30.0, (line.length - 80) / (count + 1))
        start = min(line.length * 0.2, line.length - gap * (count + 1) - 30)
        gates = []
        for i in range(count):
            x, z, a = along(line, max(start, 20) + gap * (i + 1))
            side = 5.0 if i % 2 else -5.0
            gates.append([round(x - math.sin(a) * side, 1), round(z + math.cos(a) * side, 1), round(a, 3)])
        x, z, a = along(line, max(start, 20))
        out.append({"name": r['name'] if 'slalom' in r['name'].lower() else f"Slalom {r['name']}", "start": [round(x, 1), round(z, 1), round(a, 3)], "gates": gates})
    return out


def build_kickers(st: Station, runs: list[dict], rng: np.random.Generator) -> list[list[float]]:
    """Tremplins sur le côté des pistes moyennes : [x, z, cap]."""
    out: list[list[float]] = []
    pool = [r for r in runs if r["tracked"] and r["difficulty"] in ("bleue", "rouge", "verte") and r["length_m"] > 450
            and 100 * r["vertical_m"] / r["length_m"] > 12]
    for i in rng.permutation(len(pool)):
        line = pool[i]["main"]
        for f in (0.3, 0.65):
            x, z, a = along(line, line.length * f)
            side = 8.5 * rng.choice([-1, 1])
            p = [round(x - math.sin(a) * side, 1), round(z + math.cos(a) * side, 1), round(a, 3)]
            if all(math.hypot(p[0] - q[0], p[1] - q[1]) > 350 for q in out):
                out.append(p)
        if len(out) >= 14:
            break
    return out


def scatter(st: Station, count: int, ok: np.ndarray, gap: float, rng: np.random.Generator) -> list[list[float]]:
    """Positions tirées au hasard dans les cellules autorisées, espacées de `gap`."""
    rr, cc = np.nonzero(ok)
    out: list[list[float]] = []
    for i in rng.permutation(len(rr))[:6000]:
        x, z = cc[i] * st.cell - st.size_x / 2, rr[i] * st.cell - st.size_z / 2
        if st.inside(x, z, 250) and all(math.hypot(x - q[0], z - q[1]) > gap for q in out):
            out.append([round(float(x), 1), round(float(z), 1)])
            if len(out) >= count:
                break
    return out


# --- sorties -----------------------------------------------------------------

def map_image(st: Station, h: np.ndarray, cover: dict, field: PisteField) -> Image.Image:
    """Fond de carte dessiné par nos soins : neige ombrée, forêts, eau, courbes."""
    gz, gx = np.gradient(gaussian_filter(h, 1.2), st.cell)
    n = np.stack([-gx, np.ones_like(h), -gz], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    light = np.array([-0.55, 0.62, -0.56])
    shade = np.clip(n @ light, 0, 1)[..., None]
    lo, hi = np.array([150, 170, 214.0]), np.array([255, 250, 242.0])
    img = lo + (hi - lo) * np.clip(shade * 1.25, 0, 1)
    f = np.clip(cover["forest"] * 1.3, 0, 1)[..., None] * (field.sdf < 0)[..., None]
    img = img * (1 - 0.62 * f) + np.array([74, 128, 122.0]) * (0.55 + 0.6 * shade) * 0.62 * f
    rock = np.clip((slope_deg(st, h) - 42) / 12, 0, 1)[..., None] * 0.55
    img = img * (1 - rock) + np.array([128, 112, 132.0]) * rock
    w = np.clip(cover["water"] * 1.6, 0, 1)[..., None]
    img = img * (1 - w) + np.array([142, 200, 226.0]) * w
    line = np.abs(((h / 100) + 0.5) % 1 - 0.5) * 100 / np.maximum(np.hypot(gx, gz) * st.cell, 0.4)
    img -= (np.clip(1 - line, 0, 1) * 20)[..., None]
    pic = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    k = 2048 / max(pic.size)
    return pic.resize((round(pic.width * k), round(pic.height * k)), Image.LANCZOS)


def bounds(h: np.ndarray) -> np.ndarray:
    """Min / max par bloc de 16 cellules (bords partagés)."""
    b = BOUNDS_CELLS
    nr, nc = math.ceil((h.shape[0] - 1) / b), math.ceil((h.shape[1] - 1) / b)
    out = np.zeros((nr, nc, 2), np.float32)
    for r in range(nr):
        for c in range(nc):
            part = h[r * b:r * b + b + 1, c * b:c * b + b + 1]
            out[r, c] = part.min(), part.max()
    return out


def gz(path: Path, data: bytes) -> None:
    path.write_bytes(gzip.compress(data, 9, mtime=0))


def u8(a: np.ndarray) -> np.ndarray:
    return np.clip(np.round(a * 255), 0, 255).astype(np.uint8)


def build(station_id: str) -> dict:
    t0 = time.time()
    st = load_station(station_id)
    print(f"== {st.raw['name']} ({st.cols} x {st.rows} cellules de {st.cell:g} m)", flush=True)
    rng = np.random.default_rng(sum(map(ord, st.id)))
    real = relief.fetch_relief(st)
    cover = landcover.fetch_landcover(st)
    ski, places = osm.fetch_ski(st), osm.fetch_places(st)
    runs, areas = build_runs(st, ski["runs"], real)

    ex, base = float(st.raw["exaggeration"]), float(math.floor(real.min()))
    # Lissage de 6,5 m : efface les vaguelettes dues au rééchantillonnage des sources.
    # La validation, elle, garde le relief brut.
    raw_game = gaussian_filter((real - base) * ex, 6.5 / st.cell)
    field = PisteField(st, runs, areas, raw_game)
    game = field.groom(raw_game)
    water = np.clip(cover["water"], 0, 1)
    game = np.round(game * 64) / 64  # 1,5 cm : compresse bien mieux
    slope = slope_deg(st, game)

    lifts = build_lifts(st, ski["lifts"], real, game)
    buildings = build_buildings(st, places["buildings"])
    poi = build_poi(st, places["poi"], real)
    trees, chunks = build_trees(st, cover, field, slope, lifts, buildings, runs, rng)
    slaloms, kickers = build_slaloms(st, runs, real), build_kickers(st, runs, rng)
    wild = (field.sdf <= -SDF_RANGE + 1) & (slope < 24) & (water < 0.1)
    # Les secrets restent à portée : entre 45 et 260 m d'une piste.
    reach = distance_transform_edt(field.sdf < 0) * st.cell
    secrets = scatter(st, st.raw.get("secrets", 10), wild & (reach > 45) & (reach < 260), 450, rng)
    fauna = scatter(st, 9, wild & (reach > 60) & (reach < 420), 500, rng)

    spawn_run = pick_run(runs, st.raw.get("spawn_piste", []))
    sx, sz, sa = clear_start(spawn_run["main"], lifts, buildings) if spawn_run else (0.0, 0.0, 0.0)

    out = OUTPUT / st.id
    out.mkdir(parents=True, exist_ok=True)
    gz(out / "height.bin", game.astype("<f4").tobytes())
    gz(out / "bounds.bin", bounds(game).astype("<f4").tobytes())
    built = np.zeros_like(real)
    if buildings:
        b = np.array(buildings)
        c, r = st.grid_index(b[:, 0], b[:, 1])
        np.add.at(built, (np.round(r).astype(int), np.round(c).astype(int)), 1)
        built = np.clip(gaussian_filter(built, 22 / st.cell) * (22 / st.cell) ** 2 * 3, 0, 1)
    surf = np.stack([u8(field.sdf / (2 * SDF_RANGE) + 0.5), u8(cover["forest"]), u8(water), u8(cover["ice"])], -1)
    detail = np.stack([u8(np.cos(2 * field.angle) / 2 + 0.5), u8(np.sin(2 * field.angle) / 2 + 0.5), u8(built),
                       np.zeros_like(surf[..., 0])], -1)
    gz(out / "surface.bin", surf.tobytes())
    gz(out / "detail.bin", detail.tobytes())
    gz(out / "trees.bin", trees)
    horizon = (relief.fetch_horizon(st) - base) * ex
    gz(out / "horizon.bin", (np.round(horizon * 4) / 4).astype("<f4").tobytes())
    map_image(st, game, cover, field).save(out / "map.jpg", quality=86)

    def pts(line: LineString, tol: float = 1.0) -> list[list[float]]:
        return [[round(x, 1), round(z, 1)] for x, z in line.simplify(tol).coords]

    source = relief.used_source(st)
    doc = {
        **{k: st.raw[k] for k in ("id", "name", "short_name", "country", "region", "tagline", "order", "official", "season_sun_deg")},
        "forest": st.raw["forest"], "treeline_m": st.raw.get("treeline_m", 1800), "fauna_kinds": st.raw.get("fauna", ["renard"]),
        "relief_source": source, "exaggeration": ex, "base_alt": base,
        "lat": round(st.lat0, 4), "lon": round(st.lon0, 4), "origin_note": "x = est, z = sud, mètres",
        "cols": st.cols, "rows": st.rows, "cell": st.cell, "size": [(st.cols - 1) * st.cell, (st.rows - 1) * st.cell],
        "bounds_cells": BOUNDS_CELLS, "horizon": {"n": horizon.shape[0], "cell": 160},
        "alt_min": round(float(real.min())), "alt_max": round(float(real.max())),
        "spawn": [round(sx, 1), round(sz, 1), round(sa, 3)],
        "pistes": [{"name": r["name"], "difficulty": r["difficulty"], "tracked": r["tracked"],
                    "length_m": r["length_m"], "vertical_m": r["vertical_m"], "max_slope_pct": r["max_slope_pct"],
                    "lines": [pts(l) for l in r["lines"]]} for r in runs],
        "lifts": [{k: v for k, v in l.items() if k != "line"} for l in lifts],
        "buildings": buildings, "poi": poi, "slaloms": slaloms, "kickers": kickers, "secrets": secrets, "fauna": fauna,
        "tree_chunk": CHUNK_M, "tree_chunks": chunks,
    }
    (out / "station.json").write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    size = sum(p.stat().st_size for p in out.iterdir()) / 1e6
    print(f"   {sum(r['tracked'] for r in runs)} pistes, {len(lifts)} remontées, {len(trees) // 4} arbres, "
          f"{len(buildings)} bâtiments, {len(poi)} lieux, {size:.1f} Mo, {time.time() - t0:.0f} s", flush=True)
    return doc


def main() -> None:
    from .validate import write_report
    for i in sys.argv[1:] or all_ids():
        build(i)
    write_report()


if __name__ == "__main__":
    main()
