"""Répartition des arbres : python -m pipeline.nature [station…]

Ne lit que les fichiers déjà exportés de la station (relief, surface, pistes, câbles, bâtiments).
Écrit nature.json, nature.bin (4 octets par arbre) et libre.bin (distance à tout ce qui doit rester dégagé).
À relancer après chaque export de la station : l'empreinte des sources est vérifiée par les tests.
"""
from __future__ import annotations

import json
import math
import sys
import time
import zlib
from pathlib import Path

import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

from .formats import ecrire_arbres, ecrire_gz, lire, lire_json

ROOT = Path(__file__).resolve().parent.parent
STATIONS = ROOT / "game/data/stations"
CATALOGUE = ROOT / "game/assets/models/nature/catalogue.json"
SOURCES = ("height.bin", "surface.bin")
BLOCK = 256.0
PITCH = 5.0          # maille du semis : 400 places par hectare
TRUNKS = 2.1         # écart minimal entre deux arbres, m
FREE_STEP = 0.25     # libre.bin, mètres par unité

# Mélange d'essences en bas, au milieu et à la limite des arbres (sources : docs/CREDITS_V2.md).
SPECIES: dict[str, tuple[dict[str, float], ...]] = {
    "tignes_val_disere": ({"epicea": .50, "meleze": .44, "arolle": .06}, {"epicea": .24, "meleze": .62, "arolle": .14},
                          {"meleze": .60, "arolle": .28, "crochets": .12}),
    "zermatt": ({"epicea": .34, "meleze": .56, "arolle": .07, "bouleau": .03}, {"meleze": .68, "arolle": .24, "epicea": .08},
                {"meleze": .58, "arolle": .42}),
    "jackson_hole": ({"tremble": .26, "lodgepole": .42, "epicea": .14, "subalpin": .18}, {"subalpin": .56, "lodgepole": .19, "epicea": .22, "tremble": .03},
                     {"subalpin": .60, "epicea": .20, "arolle": .20}),
    "poiana_brasov": ({"hetre": .48, "carpates": .39, "sapin": .13}, {"carpates": .75, "sapin": .17, "hetre": .08}, {"carpates": .80, "crochets": .20}),
    "niseko": ({"bouleau": .52, "sapin": .48}, {"bouleau": .66, "sapin": .34}, {"bouleau": .93, "sapin": .07}),
    # Stations ajoutées ensuite : essences dominantes de la région, avec le modèle le plus proche du catalogue.
    "chamonix": ({"epicea": .72, "meleze": .22, "bouleau": .06}, {"epicea": .52, "meleze": .42, "arolle": .06}, {"meleze": .70, "arolle": .20, "epicea": .10}),
    "val_thorens": ({"epicea": .50, "meleze": .30, "arolle": .20}, {"epicea": .30, "arolle": .40, "meleze": .30}, {"arolle": .60, "meleze": .30, "crochets": .10}),
    "alpe_dhuez": ({"epicea": .55, "meleze": .30, "hetre": .15}, {"epicea": .45, "meleze": .40, "arolle": .15}, {"crochets": .40, "arolle": .30, "meleze": .30}),
    "la_bresse": ({"hetre": .40, "sapin": .38, "epicea": .22}, {"hetre": .50, "sapin": .32, "epicea": .18}, {"hetre": .84, "sapin": .08, "epicea": .08}),
    "kitzbuehel": ({"epicea": .74, "sapin": .10, "hetre": .10, "meleze": .06}, {"epicea": .88, "meleze": .12}, {"epicea": .75, "meleze": .13, "arolle": .12}),
    "val_gardena": ({"epicea": .82, "meleze": .18}, {"epicea": .66, "meleze": .22, "arolle": .12}, {"arolle": .52, "meleze": .34, "epicea": .14}),
    "wengen": ({"epicea": .70, "sapin": .12, "hetre": .18}, {"epicea": .94, "meleze": .06}, {"epicea": .74, "arolle": .26}),
    "grand_tourmalet": ({"hetre": .52, "sapin": .48}, {"sapin": .42, "crochets": .44, "hetre": .14}, {"crochets": 1.0}),
    "are": ({"epicea": .66, "bouleau": .34}, {"epicea": .50, "bouleau": .50}, {"bouleau": .95, "epicea": .05}),
    "hemsedal": ({"epicea": .62, "bouleau": .38}, {"epicea": .38, "bouleau": .62}, {"bouleau": .97, "epicea": .03}),
    "glencoe": ({"epicea": .55, "bouleau": .45}, {"bouleau": .85, "epicea": .15}, {"bouleau": 1.0}),
    "sierra_nevada": ({"crochets": 1.0}, {"crochets": 1.0}, {"crochets": 1.0}),            # pins sylvestres et maritimes
    "gudauri": ({"hetre": .55, "bouleau": .45}, {"bouleau": .85, "hetre": .15}, {"bouleau": 1.0}),
    "afriski": ({"crochets": 1.0}, {"crochets": 1.0}, {"crochets": 1.0}),                  # prairie d'altitude, sans arbres
    "jasna": ({"epicea": .78, "hetre": .16, "sapin": .06}, {"epicea": .92, "bouleau": .08}, {"epicea": .55, "crochets": .45}),
    "whistler": ({"epicea": .55, "subalpin": .35, "lodgepole": .10}, {"subalpin": .60, "epicea": .40}, {"subalpin": .85, "epicea": .15}),
    "tremblant": ({"hetre": .46, "bouleau": .24, "sapin": .30}, {"bouleau": .34, "sapin": .48, "epicea": .18}, {"sapin": .66, "epicea": .34}),
    "aspen": ({"tremble": .62, "subalpin": .16, "epicea": .14, "lodgepole": .08}, {"subalpin": .48, "epicea": .34, "tremble": .18}, {"epicea": .54, "subalpin": .46}),
    "valle_nevado": ({"crochets": 1.0}, {"crochets": 1.0}, {"crochets": 1.0}),             # presque aucun arbre à cette altitude
    "cerro_catedral": ({"hetre": 1.0}, {"hetre": 1.0}, {"hetre": 1.0}),                    # coihues et lengas, des Nothofagus proches du hêtre
    "hakuba": ({"hetre": .40, "bouleau": .22, "sapin": .20, "meleze": .18}, {"bouleau": .46, "sapin": .36, "hetre": .18}, {"bouleau": .85, "sapin": .15}),
    "yongpyong": ({"hetre": .50, "meleze": .22, "bouleau": .16, "crochets": .12}, {"hetre": .52, "bouleau": .28, "sapin": .20}, {"bouleau": .55, "sapin": .45}),
    "shymbulak": ({"epicea": .74, "tremble": .16, "bouleau": .10}, {"epicea": 1.0}, {"epicea": 1.0}),   # épicéa de Schrenk
    "cardrona": ({"hetre": 1.0}, {"hetre": 1.0}, {"hetre": 1.0}),
    "thredbo": ({"bouleau": 1.0}, {"bouleau": 1.0}, {"bouleau": 1.0}),                     # gommier des neiges : écorce claire, faute de modèle d'eucalyptus
    "markstein": ({"hetre": .42, "sapin": .45, "epicea": .13}, {"hetre": .56, "sapin": .34, "epicea": .10}, {"hetre": .86, "sapin": .07, "epicea": .07}),
}
# Allure : poids de base, effet de la lisière, effet de l'altitude (0 en forêt basse, 1 à la limite des arbres).
SHAPES = {
    "jeune": (.16, .34, .05), "vieux": (.15, -.08, .02), "penche": (.05, .02, .09), "casse": (.035, 0, .05), "charge": (.15, 0, .02),
    "drapeau": (0, 0, .75), "tordu": (0, .02, .70), "candelabre": (.05, 0, .12), "couche": (0, .1, 1.6), "tors": (.16, 0, .30), "cepee": (.13, .10, .12),
    "bosquet": (.30, .1, 0),
}
DEFAULT_SHAPE = (.42, -.05, -.22)


def read(folder: Path, name: str, dtype) -> np.ndarray:
    return np.frombuffer(lire(folder / name), dtype)


def fingerprint(folder: Path, doc: dict) -> int:
    """Somme de contrôle des entrées ; le même calcul existe dans game/tests."""
    crc = 0
    for name in SOURCES:
        crc = zlib.crc32((folder / name).read_bytes(), crc)
    return zlib.crc32(f"{len(doc['pistes'])},{len(doc['lifts'])},{len(doc['buildings'])}".encode(), crc)


def densify(line: np.ndarray, step: float) -> np.ndarray:
    line = np.asarray(line, float)
    out = [line[:1]]
    for a, b in zip(line, line[1:]):
        n = max(int(math.ceil(np.hypot(*(b - a)) / step)), 1)
        out.append(a + (b - a) * (np.arange(1, n + 1) / n)[:, None])
    return np.vstack(out)


def shortcut(line: np.ndarray, step: float = 55.0) -> np.ndarray:
    """Corde entre les points de contrôle (même pas que CHECK dans activities.gd)."""
    s = np.append(0, np.cumsum(np.hypot(*np.diff(line, axis=0).T)))
    at = np.append(np.arange(0, s[-1], step / 2), s[-1])
    q = np.stack([np.interp(at, s, line[:, k]) for k in (0, 1)], 1)
    return np.vstack([densify(q[k::2], 2.0) for k in (0, 1) if len(q[k::2])])


class Grid:
    def __init__(self, doc: dict) -> None:
        self.cols, self.rows, self.cell = int(doc["cols"]), int(doc["rows"]), float(doc["cell"])
        self.half = np.array(doc["size"], float) / 2
        self.shape = (self.rows, self.cols)

    def at(self, a: np.ndarray, x: np.ndarray, z: np.ndarray) -> np.ndarray:
        return map_coordinates(a, [(z + self.half[1]) / self.cell, (x + self.half[0]) / self.cell], order=1, mode="nearest")

    def noise(self, rng: np.random.Generator, metres: float) -> np.ndarray:
        n = gaussian_filter(rng.standard_normal(self.shape).astype(np.float32), metres / self.cell)
        return n / n.std()

    def points(self) -> tuple[np.ndarray, np.ndarray]:
        return np.meshgrid(np.arange(self.cols) * self.cell - self.half[0], np.arange(self.rows) * self.cell - self.half[1])


def near(points: list[np.ndarray], gx: np.ndarray, gz: np.ndarray, reach: float = 64.0) -> np.ndarray:
    """Distance de chaque point de grille au semis de points, plafonnée."""
    if not points:
        return np.full(gx.shape, reach, np.float32)
    d = cKDTree(np.vstack(points)).query(np.stack([gx.ravel(), gz.ravel()], 1), distance_upper_bound=reach, workers=-1)[0]
    return np.minimum(d, reach).reshape(gx.shape).astype(np.float32)


def free_space(doc: dict, g: Grid, surface: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Mètres libres avant une piste, un câble, un bâtiment ou un itinéraire ; négatif = interdit."""
    gx, gz = g.points()
    free = -(surface[..., 0].astype(np.float32) / 255 - 0.5) * 64
    cables, ends = [], []
    for l in doc["lifts"]:
        p = np.array(l["points"], float)[:, [0, 2]]
        cables.append(densify(p, 2.0))
        ends += [p[:1], p[-1:]]
    free = np.minimum(free, near(cables, gx, gz) - 7)
    free = np.minimum(free, near(ends, gx, gz) - 17)
    for x, z, length, width, angle, *_ in doc["buildings"]:
        reach = math.hypot(length, width) / 2 + 40
        c0, r0 = ((np.array([x, z]) - reach + g.half) / g.cell).astype(int).clip(0)
        c1, r1 = ((np.array([x, z]) + reach + g.half) / g.cell).astype(int) + 2
        dx, dz = gx[r0:r1, c0:c1] - x, gz[r0:r1, c0:c1] - z
        u = np.abs(dx * math.cos(angle) + dz * math.sin(angle)) - length / 2
        v = np.abs(-dx * math.sin(angle) + dz * math.cos(angle)) - width / 2
        d = np.hypot(np.maximum(u, 0), np.maximum(v, 0)) + np.minimum(np.maximum(u, v), 0)
        free[r0:r1, c0:c1] = np.minimum(free[r0:r1, c0:c1], d - 2)
    # itinéraires et pistes non damées : absents du canal « piste », ils gardent leur passage ouvert
    routes = [densify(l, 3.0) for r in doc["pistes"] if r["difficulty"] == "itineraire" or r.get("groomed") is False
              for l in r["lines"]]
    route = near(routes, gx, gz)
    free = np.minimum(free, route - 7)
    # le jeu pose un point de contrôle tous les 55 m : couper droit de l'un à l'autre doit rester possible
    cuts = [shortcut(densify(l, 3.0)) for r in doc["pistes"] for l in r["lines"] if len(l) > 1]
    free = np.minimum(free, near(cuts, gx, gz) - 5)
    # l'axe peut longer le bord de la surface tracée dans OSM : il garde aussi son passage
    axes = [densify(l, 2.0) for r in doc["pistes"] for l in r["lines"] if len(l) > 1]
    free = np.minimum(free, near(axes, gx, gz) - 2.5)
    return free, route


def dry_land(folder: Path, g: Grid, surface: np.ndarray, free: np.ndarray) -> np.ndarray:
    """1 là où un arbre peut pousser : hors des lacs (+ 2 m) et des cours d'eau permanents (+ 2 m).
    Le lit des cours d'eau est aussi retiré de l'espace libre : ni rocher ni buisson dans l'eau."""
    lake = surface[..., 2] > 100
    dry = np.ones(g.shape, bool)
    if lake.any():
        dry &= distance_transform_edt(~lake) * g.cell > 2 + g.cell / 2
    path = folder / "water.bin"
    if path.exists():
        gx, gz = g.points()
        by_width: dict[float, list[np.ndarray]] = {}
        for s in lire_json(path)["streams"]:
            if not s["intermittent"] and len(s["line"]) > 1:
                by_width.setdefault(float(s["width"]), []).append(densify(np.array(s["line"], float)[:, [0, 2]], 2.0))
        for width, lines in by_width.items():
            away = near(lines, gx, gz, max(64.0, width / 2 + 16))  # un fleuve est plus large que la portée habituelle
            dry &= away > width / 2 + 2 + g.cell / 2
            np.minimum(free, away - width / 2 + 1.2, out=free)
    return dry.astype(np.float32)


def shape_weights(names: list[str], edge: np.ndarray, high: np.ndarray) -> np.ndarray:
    w = []
    for n in names:
        a, b, c = SHAPES.get(n.split("_", 1)[1], DEFAULT_SHAPE)
        w.append(np.clip(a + b * edge + c * high ** 2, 0.004 if a else 0, None))
    return np.stack(w, 1)


def pick(rng: np.random.Generator, w: np.ndarray, roll: np.ndarray | None = None) -> np.ndarray:
    c = np.cumsum(w, 1)
    return ((rng.random(len(w)) if roll is None else roll)[:, None] * c[:, -1:] > c).sum(1).clip(0, w.shape[1] - 1)


def rangement(data: np.ndarray, blocs) -> np.ndarray:
    """Ordre de rangement : par position dans le premier tiers de chaque bloc, puis dans le reste. Le fichier en est bien plus petit."""
    ordre = []
    for debut, n in blocs:
        k = -(-n // 3)
        for a, b in ((debut, debut + k), (debut + k, debut + n)):
            ordre.append(a + np.lexsort((data[a:b, 0], data[a:b, 1])))
    return np.concatenate(ordre) if ordre else np.arange(0)


def write(folder: Path) -> None:
    t0 = time.time()
    doc = json.loads((folder / "station.json").read_text(encoding="utf-8"))
    names_all = json.loads(CATALOGUE.read_text(encoding="utf-8"))
    g = Grid(doc)
    height = read(folder, "height.bin", np.float32).reshape(g.shape)
    surface = read(folder, "surface.bin", np.uint8).reshape(*g.shape, 4)
    rng = np.random.default_rng(zlib.crc32(doc["id"].encode()))
    free, route = free_space(doc, g, surface)
    dry = dry_land(folder, g, surface, free)
    wood = surface[..., 1].astype(np.float32) / 255
    dz, dx = np.gradient(gaussian_filter(height, 1.0), g.cell)
    slope = np.degrees(np.arctan(np.hypot(dx, dz)))
    south = dz / np.maximum(np.hypot(dx, dz), 1e-3)  # +1 : versant qui descend vers le nord
    alt = height / float(doc["exaggeration"]) + float(doc["base_alt"])
    limit = float(doc["treeline_m"]) - 45 * south * (1 if doc.get("lat", 45) >= 0 else -1)  # l'arbre monte plus haut au soleil
    high = np.clip((alt - (limit - 650)) / 650, 0, 1)
    over = np.clip((alt - limit) / 160, 0, 1)
    solid = wood > 0.45
    inside = distance_transform_edt(solid).astype(np.float32) * g.cell
    outside = distance_transform_edt(~solid).astype(np.float32) * g.cell
    edge = np.clip(1 - inside / 28, 0, 1)
    groves, glades = g.noise(rng, 15), g.noise(rng, 42)
    # Forêt serrée, trouée de clairières ; bosquets serrés puis arbres isolés en montant.
    dense = np.clip((wood - 0.12) * 1.6, 0, 1) * np.clip(1.05 + 0.42 * glades + 0.16 * groves, 0.06, 1)
    dense *= 1 - np.clip(high * 1.9 - 1.15, 0, 0.75) * np.clip(0.75 - 0.75 * groves, 0, 1)
    dense *= 1 - 0.8 * over
    scatter = np.clip(1 - outside / 130, 0, 1) ** 2 * np.clip(groves - 0.35, 0, 1.2) * 0.32
    scatter = np.where(solid | (alt > limit + 170) | (alt < limit - 900), 0, scatter) * np.where(high > 0.45, 1, 0.45)
    dense = np.maximum(dense, scatter) * np.clip((56 - slope) / 12, 0, 1)
    dense *= np.where(route < 15, 0.14, 1) * dry

    nx, nz = int(2 * g.half[0] / PITCH), int(2 * g.half[1] / PITCH)
    keep_x, keep_z = [], []
    for row in range(0, nz, 200):  # par bandes : la grille entière ne tient pas confortablement en mémoire
        j, i = np.mgrid[row:min(row + 200, nz), 0:nx]
        x = ((i + 0.5 * (j % 2) + 0.5 + rng.uniform(-0.46, 0.46, i.shape)) * PITCH - g.half[0]).ravel()
        z = ((j + 0.5 + rng.uniform(-0.46, 0.46, i.shape)) * PITCH - g.half[1]).ravel()
        x, z = np.floor(x + g.half[0]) - g.half[0], np.floor(z + g.half[1]) - g.half[1]  # au mètre, comme dans le fichier
        k = (rng.random(x.size) < g.at(dense, x, z)) & (g.at(free, x, z) > 2.6) & (g.at(dry, x, z) > 0.99)
        k &= (np.abs(x) < g.half[0] - 8) & (np.abs(z) < g.half[1] - 8)
        keep_x.append(x[k]); keep_z.append(z[k])
    x, z = np.concatenate(keep_x), np.concatenate(keep_z)
    apart = np.ones(len(x), bool)  # deux troncs ne se touchent jamais
    apart[cKDTree(np.stack([x, z], 1)).query_pairs(TRUNKS, output_type="ndarray")[:, 1]] = False
    x, z = x[apart], z[apart]

    hi, ed, room = g.at(high, x, z), g.at(edge, x, z), g.at(free, x, z)
    lone = g.at(solid.astype(np.float32), x, z) < 0.4
    low, mid, top = SPECIES[doc["id"]]
    kinds = list(dict.fromkeys([*low, *mid, *top]))
    table = np.array([[s.get(k, 0) for k in kinds] for s in (low, mid, top)])
    t = hi * 2
    w = np.where(t[:, None] < 1, table[0] * (1 - t)[:, None] + table[1] * t[:, None], table[1] * (2 - t)[:, None] + table[2] * (t - 1)[:, None])
    stand = 0.5 + 0.5 * np.tanh(0.9 * g.at(g.noise(rng, 34), x, z))  # peuplements : les voisins se ressemblent
    kind = pick(rng, w, np.clip(0.62 * stand + 0.38 * rng.random(len(x)), 0, 0.9999))
    models = [n for k in kinds for n in names_all if n.split("_")[0] == k]
    if len(models) > 32:
        raise ValueError(f"{doc['id']} : {len(models)} modèles, 32 au plus")
    model = np.zeros(len(x), np.uint8)
    for i, k in enumerate(kinds):
        sel = np.flatnonzero(kind == i)
        own = [n for n in models if n.split("_")[0] == k]
        weights = shape_weights(own, np.maximum(ed[sel], lone[sel] * 0.6), np.maximum(hi[sel], lone[sel] * 0.75))
        tight = room[sel] < 4.5  # au bord des passages, des sujets jeunes et étroits
        for c, n in enumerate(own):
            weights[tight, c] *= 3.0 if n.endswith("_jeune") else 0.6
        model[sel] = np.array([models.index(n) for n in own], np.uint8)[pick(rng, weights)]
    size = np.clip(rng.normal(0.52, 0.19, len(x)) - 0.26 * np.clip(hi * 1.6 - 0.7, 0, 1) + 0.10 * g.at(g.noise(rng, 55), x, z), 0, 1)

    # Blocs de 256 m ; ordre aléatoire dans le bloc : le premier tiers sert de forêt lointaine.
    bx, bz = ((x + g.half[0]) // BLOCK).astype(int), ((z + g.half[1]) // BLOCK).astype(int)
    width = int(2 * g.half[0] // BLOCK) + 1
    order = np.lexsort((rng.random(len(x)), bz * width + bx))
    x, z, bx, bz, model, size = (a[order] for a in (x, z, bx, bz, model, size))
    data = np.stack([x + g.half[0] - bx * BLOCK, z + g.half[1] - bz * BLOCK, (size * 15).round() * 16 + rng.integers(0, 16, len(x)),
                     model * 8 + rng.integers(0, 8, len(x))], 1).clip(0, 255).astype(np.uint8)
    ids, first, count = np.unique(bz * width + bx, return_index=True, return_counts=True)
    data = data[rangement(data, zip(first, count))]
    head = {"source": fingerprint(folder, doc), "block": BLOCK, "models": models, "trunk": [names_all[n]["trunk"] for n in models],
            "blocks": [[int(i % width), int(i // width), int(f), int(c)] for i, f, c in zip(ids, first, count)]}
    (folder / "nature.json").write_text(json.dumps(head, separators=(",", ":")), encoding="utf-8", newline="\n")
    ecrire_arbres(folder / "nature.bin", data)
    ecrire_gz(folder / "libre.bin", (free / FREE_STEP).clip(0, 255).astype(np.uint8).tobytes())
    ha = float(solid.sum()) * g.cell ** 2 / 1e4
    print(f"   {doc['id']} : {len(x)} arbres, {len(x) / max(ha, 1):.0f} par hectare boisé, {lone.mean():.1%} isolés, "
          f"{(folder / 'nature.bin').stat().st_size / 1e6:.1f} Mo, {time.time() - t0:.0f} s", flush=True)
    print("     " + ", ".join(f"{k} {np.mean(kind == i):.0%}" for i, k in enumerate(kinds)))


def main() -> None:
    for i in sys.argv[1:] or sorted(p.name for p in STATIONS.iterdir() if (p / "station.json").exists()):
        write(STATIONS / i)


if __name__ == "__main__":
    main()
