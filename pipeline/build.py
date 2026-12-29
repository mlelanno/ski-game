"""Assemble une station : relief réel, surfaces, forêts, réseau, eau, activités.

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
from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d, map_coordinates
from scipy.spatial import cKDTree
from shapely import points
from shapely.geometry import LineString
from shapely.strtree import STRtree

from . import landcover, osm, relief
from .config import OUTPUT, Station, all_ids, load_station, sample
from .network import build_lifts, build_runs, clean_name, densify
from .water import build_water, carve_lakes, number, polygons, raster

CHUNK_M = 256   # tuile de forêt
BOUNDS_CELLS = 16  # bloc min/max pour le quadtree du terrain
SDF_RANGE = 32.0   # le canal « piste » code -32..+32 m
# Damage : une dameuse efface les bosses plus courtes qu'elle (environ 6 m), jamais la forme du terrain.
GROOM_SIGMA_M, GROOM_MAX_M = 6.0, 0.5
KINDS = ("conifer", "larch", "birch")
PEAKS_MAX, HUTS_MAX = 30, 45


# --- pistes dans le relief ---------------------------------------------------

class PisteField:
    """Distance signée au bord de piste (surface OSM, sinon largeur) et direction de l'axe."""

    def __init__(self, st: Station, runs: list[dict], areas: list[dict]) -> None:
        shape = (st.rows, st.cols)
        self.st = st
        self.sdf = np.full(shape, -SDF_RANGE, np.float32)
        self.soft = np.zeros(shape, bool)  # pistes que le damage peut lisser
        self.angle = np.zeros(shape, np.float32)
        self.axis = np.full((*shape, 2), np.nan, np.float32)  # point de l'axe le plus proche
        mapped = raster(st, [a["poly"] for a in areas if a["groomed"] is not False])
        pts, ang, half, soft = [], [], [], []
        for r in runs:
            if r.get("groomed") is False or r["difficulty"] == "itineraire":
                continue  # non damé : la neige reste naturelle
            for line in r["lines"]:
                p = densify(line, st.cell * 0.6)
                d = np.gradient(gaussian_filter1d(p, 3, axis=0, mode="nearest"), axis=0)
                c, q = st.grid_index(p[:, 0], p[:, 1])
                inside = mapped[np.clip(np.round(q).astype(int), 0, st.rows - 1), np.clip(np.round(c).astype(int), 0, st.cols - 1)]
                pts.append(p)
                ang.append(np.arctan2(d[:, 1], d[:, 0]))
                # Là où OSM dessine la surface, c'est elle qui donne le bord.
                half.append(np.where(inside, -SDF_RANGE, r["width_m"] / 2))
                soft.append(np.full(len(p), r.get("groomed") is True or r["difficulty"] != "noire"))
        if pts:
            p = np.vstack(pts)
            c, r = st.grid_index(p[:, 0], p[:, 1])
            seed = np.ones(shape, bool)
            seed[np.clip(np.round(r).astype(int), 0, st.rows - 1), np.clip(np.round(c).astype(int), 0, st.cols - 1)] = False
            rr, cc = np.nonzero(distance_transform_edt(seed) * st.cell < 90)
            dist, idx = cKDTree(p).query(np.stack([cc * st.cell - st.size_x / 2, rr * st.cell - st.size_z / 2], 1))
            self.sdf[rr, cc] = np.clip(np.concatenate(half)[idx] - dist, -SDF_RANGE, SDF_RANGE)
            self.soft[rr, cc] = np.concatenate(soft)[idx]
            self.angle[rr, cc] = np.concatenate(ang)[idx]
            self.axis[rr, cc] = p[idx]
        if mapped.any():
            inner = np.where(mapped, distance_transform_edt(mapped), -distance_transform_edt(~mapped)) * st.cell
            self.sdf = np.maximum(self.sdf, np.clip(inner - st.cell / 2, -SDF_RANGE, SDF_RANGE)).astype(np.float32)

    def groom(self, height: np.ndarray) -> np.ndarray:
        """Efface les petites bosses en travers. L'écart est nul sur l'axe : le profil en long réel ne bouge pas."""
        delta = gaussian_filter(height, GROOM_SIGMA_M / self.st.cell) - height
        near = np.isfinite(self.axis[..., 0])
        c, r = self.st.grid_index(self.axis[near][:, 0], self.axis[near][:, 1])
        delta[near] -= map_coordinates(delta, [r, c], order=1, mode="nearest")
        weight = np.clip(self.sdf / 6, 0, 1) * (near & self.soft)
        return (height + np.clip(delta, -GROOM_MAX_M, GROOM_MAX_M) * weight).astype(np.float32)


# --- éléments posés ----------------------------------------------------------

def slope_deg(st: Station, h: np.ndarray) -> np.ndarray:
    gz, gx = np.gradient(h, st.cell)
    return np.degrees(np.arctan(np.hypot(gx, gz)))


def usage(t: dict) -> int:
    """0 inconnu, 1 habitation, 2 hôtel ou appartements, 3 grange ou cabane, 4 église, 5 commerce, industrie ou gare."""
    b = t.get("building", "")
    if t.get("amenity") == "place_of_worship" or b in ("church", "chapel", "cathedral", "temple", "shrine"):
        return 4
    if t.get("tourism") in ("hotel", "hostel", "guest_house", "apartment") or b in ("hotel", "apartments", "dormitory", "residential"):
        return 2
    if b in ("house", "detached", "chalet", "semidetached_house", "terrace", "bungalow") or t.get("tourism") == "chalet":
        return 1
    if b in ("barn", "farm_auxiliary", "stable", "cabin", "hut", "shed", "cowshed", "sty", "farm"):
        return 3
    if t.get("aerialway") == "station" or t.get("shop") or t.get("public_transport") == "station" or b in (
            "commercial", "industrial", "retail", "warehouse", "train_station", "transportation", "office", "supermarket", "service"):
        return 5
    return 0


def passes_under(t: dict) -> bool:
    """Toit sans murs ou pont : on skie dessous, ce n'est pas un bloc plein."""
    return t.get("building") == "roof" or t.get("wall") == "no" or t.get("man_made") == "bridge"


def build_buildings(st: Station, raw: list[dict], runs: list[dict]) -> list[list[float]]:
    """Rectangles orientés [x, z, longueur, largeur, angle, hauteur, usage]."""
    out = []
    axes = [l for r in runs for l in r["lines"]]
    for b in raw:
        t = b.get("tags", {})
        for poly in polygons(st, b):
            if poly.area < 12 or not st.inside(poly.centroid.x, poly.centroid.y, 60):
                continue
            if passes_under(t) and any(poly.distance(l) < 3 for l in axes):
                continue
            box = [np.array(p) for p in poly.minimum_rotated_rectangle.exterior.coords]
            u, v = box[1] - box[0], box[2] - box[1]
            if np.hypot(*u) < np.hypot(*v):
                u, v = v, u
            length, width = float(np.hypot(*u)), float(np.hypot(*v))
            fill = math.sqrt(poly.area / max(length * width, 1))  # formes en L : on réduit un peu
            levels = number(t.get("building:levels")) or (2 if poly.area < 220 else 3 if poly.area < 600 else 4)
            height = number(t.get("height")) or min(max(levels, 1), 30) * 2.9 + 1
            out.append([round(poly.centroid.x, 1), round(poly.centroid.y, 1), round(length * fill, 1), round(width * fill, 1),
                        round(math.atan2(u[1], u[0]), 3), round(height, 1), usage(t)])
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
        name = clean_name(t.get("name:fr")) or clean_name(t.get("name:en")) or clean_name(t.get("name"))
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
                buildings: list, runs: list[dict], water: dict, lakes: list[dict], rng: np.random.Generator) -> tuple[bytes, list[list[int]]]:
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
    # Ni dans l'eau ni sur ses bords (2 m) ; un lit à sec l'hiver garde ses arbres.
    wet = [LineString([(p[0], p[2]) for p in s["line"]]).buffer(s["width"] / 2 + 2) for s in water["streams"] if not s["intermittent"]]
    wet += [l["poly"].buffer(2) for l in lakes]
    if wet:
        hit = np.unique(STRtree(points(x, z)).query(wet, predicate="contains")[1])
        k = np.ones(len(x), bool); k[hit] = False; x, z = x[k], z[k]
    if buildings:
        b = np.array(buildings)
        k = far_from(b[:, :2], 11); x, z = x[k], z[k]
    glade = [densify(l, 5) for r in runs if r.get("groomed") is False or r["difficulty"] == "itineraire" for l in r["lines"]]
    if glade:  # hors damage : sous-bois éclairci
        axis = np.vstack(glade)
        k = far_from(axis, 14) | (far_from(axis, 5) & (rng.random(len(x)) < 0.12))
        x, z = x[k], z[k]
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


def build_slaloms(st: Station, runs: list[dict]) -> list[dict]:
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
    raw = osm.fetch(st, "osm_brut")
    runs, areas = build_runs(st, raw, real)
    base = float(math.floor(real.min()))
    water, lakes = build_water(st, osm.fetch(st, "eau_brut"), real, base, runs)
    cover["water"] = raster(st, [l["poly"] for l in lakes], touched=True).astype(np.float32)

    field = PisteField(st, runs, areas)
    # Un seul écart au relief réel : le lissage du damage, puis le sol passé sous les lacs.
    game = carve_lakes(st, field.groom(real - base), lakes)
    game = np.round(game * 64) / 64  # 1,5 cm : compresse bien mieux
    slope = slope_deg(st, game)

    lifts = build_lifts(st, raw, osm.fetch(st, "pylones"), real, game)
    buildings = build_buildings(st, osm.fetch(st, "batiments"), runs)
    poi = build_poi(st, osm.fetch(st, "lieux"), real)
    trees, chunks = build_trees(st, cover, field, slope, lifts, buildings, runs, water, lakes, rng)
    wild = (field.sdf <= -SDF_RANGE + 1) & (slope < 24) & (cover["water"] < 0.1)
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
    surf = np.stack([u8(field.sdf / (2 * SDF_RANGE) + 0.5), u8(cover["forest"]), u8(cover["water"]), u8(cover["ice"])], -1)
    detail = np.stack([u8(np.cos(2 * field.angle) / 2 + 0.5), u8(np.sin(2 * field.angle) / 2 + 0.5), u8(built),
                       np.zeros_like(surf[..., 0])], -1)
    gz(out / "surface.bin", surf.tobytes())
    gz(out / "detail.bin", detail.tobytes())
    gz(out / "trees.bin", trees)
    horizon = relief.fetch_horizon(st) - base
    gz(out / "horizon.bin", (np.round(horizon * 4) / 4).astype("<f4").tobytes())
    map_image(st, game, cover, field).save(out / "map.jpg", quality=86)
    write_json(out / "water.json", water)

    def pts(line: LineString, tol: float = 0.4) -> list[list[float]]:
        return [[round(x, 1), round(z, 1)] for x, z in line.simplify(tol).coords]

    def zone(a: dict) -> dict:
        rings = [[[round(x, 1), round(z, 1)] for x, z in r.simplify(0.4).coords[:-1]] for r in (a["poly"].exterior, *a["poly"].interiors)]
        return {"kind": "snow_park" if a["park"] else "piste", "name": a["name"], "difficulty": a["diff"] or "inconnue",
                "rings": rings, "osm": f"{a['type']}/{a['id']}"}

    doc = {
        **{k: st.raw[k] for k in ("id", "name", "short_name", "country", "region", "tagline", "order", "official", "season_sun_deg")},
        "forest": st.raw["forest"], "treeline_m": st.raw.get("treeline_m", 1800), "fauna_kinds": st.raw.get("fauna", ["renard"]),
        "relief_source": st.raw["relief"][0], "relief_sources": relief.used_sources(st), "exaggeration": 1.0, "base_alt": base,
        "lat": round(st.lat0, 4), "lon": round(st.lon0, 4), "origin_note": "x = est, z = sud, mètres",
        "cols": st.cols, "rows": st.rows, "cell": st.cell, "size": [(st.cols - 1) * st.cell, (st.rows - 1) * st.cell],
        "bounds_cells": BOUNDS_CELLS, "horizon": {"n": horizon.shape[0], "cell": 160},
        "alt_min": round(float(real.min())), "alt_max": round(float(real.max())),
        "spawn": [round(sx, 1), round(sz, 1), round(sa, 3)],
        "pistes": [{**{k: v for k, v in r.items() if k not in ("main", "lines")}, "lines": [pts(l) for l in r["lines"]]} for r in runs],
        "areas": [zone(a) for a in areas],
        "lifts": [{k: v for k, v in l.items() if k != "line"} for l in lifts],
        "buildings": buildings, "poi": poi, "slaloms": build_slaloms(st, runs), "kickers": [], "secrets": secrets, "fauna": fauna,
        "tree_chunk": CHUNK_M, "tree_chunks": chunks,
    }
    write_json(out / "station.json", doc)
    size = sum(p.stat().st_size for p in out.iterdir()) / 1e6
    print(f"   {len(runs)} pistes dont {sum(r['tracked'] for r in runs)} suivies, {len(lifts)} remontées, {len(water['lakes'])} plans d'eau, "
          f"{len(water['streams'])} cours d'eau, {len(buildings)} bâtiments, {len(poi)} lieux, {size:.1f} Mo, {time.time() - t0:.0f} s", flush=True)
    return doc


def write_json(path: Path, doc: dict) -> None:
    path.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8", newline="\n")


def main() -> None:
    from .validate import write_report
    for i in sys.argv[1:] or all_ids():
        build(i)
    write_report()


if __name__ == "__main__":
    main()
