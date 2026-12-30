"""Relief réel : une fonction par source, toutes ramenées à la grille de la station."""
from __future__ import annotations

import io
import json
import math
import time
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import rasterio
import requests
from PIL import Image
from rasterio.enums import Resampling
from rasterio.io import MemoryFile
from rasterio.transform import from_bounds
from rasterio.warp import reproject, transform_bounds
from scipy.ndimage import binary_dilation, distance_transform_edt

from .config import CACHE, Station
from .osm import UA
from .remote import MissingTile, open_cog

COP = "https://copernicus-dem-30m.s3.amazonaws.com/{n}/{n}.tif"
IGN = "https://data.geopf.fr/wms-r/wms"
USGS = "https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer/exportImage"
SWISS = "https://ogd.swisstopo.admin.ch/services/swiseld/services/assets/ch.swisstopo.swissalti3d/search"
GSI = "https://cyberjapandata.gsi.go.jp/xyz/{kind}/{{z}}/{{x}}/{{y}}.png"
MAPTERHORN = "https://tiles.mapterhorn.com/{z}/{x}/{y}.webp"
FABDEM = ("https://huggingface.co/buckets/links-ads/fabdem/resolve/tiles/"
          "{sw}-{ne}_FABDEM_V1-2/{tile}_FABDEM_V1-2.tif")
NSW = "https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_5M_Elevation/ImageServer/exportImage"


# --- outils ------------------------------------------------------------------

def _empty(st: Station) -> np.ndarray:
    return np.full((st.rows, st.cols), np.nan, dtype=np.float32)


def _to_grid(st: Station, src: np.ndarray, src_transform, src_crs, dst_transform=None, shape=None,
             nodata=np.nan, how=Resampling.cubic) -> np.ndarray:
    dst = np.full(shape or (st.rows, st.cols), np.nan, dtype=np.float32)
    reproject(src.astype(np.float32), dst, src_transform=src_transform, src_crs=src_crs, src_nodata=nodata,
              dst_transform=dst_transform or st.transform, dst_crs=st.crs, dst_nodata=np.nan, resampling=how)
    return dst


def _join(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    return np.where(np.isnan(a), b, a)


def _get(url: str, path, params: dict | None = None, valid=lambda r: True, attempts: int = 5) -> bytes | None:
    """Télécharge un fichier une seule fois. None si le serveur répond 404 (tuile absente)."""
    if path.exists():
        return path.read_bytes() or None
    path.parent.mkdir(parents=True, exist_ok=True)
    for i in range(attempts):
        try:
            r = requests.get(url, params=params, headers=UA, timeout=90)
            if r.status_code == 404:
                path.write_bytes(b"")
                return None
            if r.status_code == 200 and valid(r):
                path.write_bytes(r.content)
                return r.content
        except requests.RequestException:
            pass
        time.sleep(2 + 3 * i)
    raise RuntimeError(f"service indisponible : {url.split('/')[2]}")


def _many(jobs: list, work) -> list:
    """Quatre requêtes de front au plus : ce sont des serveurs publics."""
    with ThreadPoolExecutor(4) as pool:
        return list(pool.map(work, jobs))


def _tiles(st: Station, name: str, url: str, z: int, px: int, decode, need: np.ndarray) -> np.ndarray:
    """Tuiles web (EPSG:3857) qui couvrent les cellules `need`, moyennées sur la grille."""
    rr, cc = np.nonzero(need)
    xs = np.array([cc.min(), cc.max()]) * st.cell - st.size_x / 2 + [-60, 60]
    zs = np.array([rr.min(), rr.max()]) * st.cell - st.size_z / 2 + [-60, 60]
    lon, lat = zip(*[st.to_lonlat(x, q) for x in xs for q in zs])
    n = 2 ** z

    def row(v: float) -> int:
        return int((1 - math.asinh(math.tan(math.radians(v))) / math.pi) / 2 * n)

    c0, c1 = (int((v + 180) / 360 * n) for v in (min(lon), max(lon)))
    r0, r1 = row(max(lat)), row(min(lat))
    size, half = 2 * math.pi * 6378137 / n, math.pi * 6378137

    def load(job: tuple[int, int]) -> np.ndarray | None:
        x, y = job
        path = CACHE / "tuiles" / name / f"{z}_{x}_{y}.{url.rsplit('.', 1)[1]}"
        data = _get(url.format(z=z, x=x, y=y), path)
        return decode(np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), np.float64)) if data else None

    jobs = [(x, y) for y in range(r0, r1 + 1) for x in range(c0, c1 + 1)]
    big = np.full(((r1 - r0 + 1) * px, (c1 - c0 + 1) * px), np.nan, np.float32)
    for (x, y), tile in zip(jobs, _many(jobs, load)):
        if tile is not None:
            big[(y - r0) * px:(y - r0 + 1) * px, (x - c0) * px:(x - c0 + 1) * px] = tile
    tr = from_bounds(c0 * size - half, half - (r1 + 1) * size, (c1 + 1) * size - half, half - r0 * size, big.shape[1], big.shape[0])
    return _to_grid(st, big, tr, "EPSG:3857", how=Resampling.average)


# --- sources -----------------------------------------------------------------

def copernicus(st: Station, dst_transform=None, shape=None, bounds=None, step: float = 0.0) -> np.ndarray:
    """Copernicus GLO-30. `step` > 0 lit une version réduite (utile pour l'horizon)."""
    west, south, east, north = bounds or st.bounds_lonlat(200)
    out = np.full(shape or (st.rows, st.cols), np.nan, dtype=np.float32)
    for lat in range(math.floor(south), math.floor(north) + 1):
        for lon in range(math.floor(west), math.floor(east) + 1):
            ns = f"{'N' if lat >= 0 else 'S'}{abs(lat):02d}_00"
            ew = f"{'E' if lon >= 0 else 'W'}{abs(lon):03d}_00"
            name = f"Copernicus_DSM_COG_10_{ns}_{ew}_DEM"
            try:
                ds = open_cog(COP.format(n=name))
            except MissingTile:
                continue  # pleine mer
            with ds:
                pad = 0.01
                win = rasterio.windows.from_bounds(
                    max(west - pad, ds.bounds.left), max(south - pad, ds.bounds.bottom),
                    min(east + pad, ds.bounds.right), min(north + pad, ds.bounds.top), ds.transform)
                win = win.round_offsets().round_lengths()
                if win.width < 2 or win.height < 2:
                    continue
                k = max(1, int(step / 30)) if step else 1
                h, w = max(2, int(win.height // k)), max(2, int(win.width // k))
                data = ds.read(1, window=win, out_shape=(h, w), resampling=Resampling.average)
                tr = ds.window_transform(win) * rasterio.Affine.scale(win.width / w, win.height / h)
                part = _to_grid(st, data, tr, ds.crs, dst_transform, shape, how=Resampling.bilinear if step else Resampling.cubic_spline)
            out = _join(out, part)
    return out


def fabdem(st: Station, need: np.ndarray) -> np.ndarray:
    """FABDEM : Copernicus 30 m sans les arbres ni les bâtiments."""
    def corner(lat: int, lon: int) -> str:
        return f"{'N' if lat >= 0 else 'S'}{abs(lat):02d}{'E' if lon >= 0 else 'W'}{abs(lon):03d}"

    west, south, east, north = st.bounds_lonlat(200)
    out = _empty(st)
    for lat in range(math.floor(south), math.floor(north) + 1):
        for lon in range(math.floor(west), math.floor(east) + 1):
            a, b = lat // 10 * 10, lon // 10 * 10
            path = CACHE / "fabdem" / f"{corner(lat, lon)}.tif"
            if not _get(FABDEM.format(sw=corner(a, b), ne=corner(a + 10, b + 10), tile=corner(lat, lon)), path):
                continue
            with rasterio.open(path) as ds:
                win = rasterio.windows.from_bounds(max(west, ds.bounds.left), max(south, ds.bounds.bottom), min(east, ds.bounds.right),
                                                   min(north, ds.bounds.top), ds.transform).round_offsets().round_lengths()
                out = _join(out, _to_grid(st, ds.read(1, window=win), ds.window_transform(win), ds.crs, nodata=ds.nodata, how=Resampling.cubic_spline))
    return out


def _ign(st: Station, layer: str, short: str) -> np.ndarray:
    """MNT de l'IGN lu à 2 m par le service WMS raster, en flottants 32 bits."""
    x0, y0, x1, y1 = transform_bounds("EPSG:4326", "EPSG:2154", *st.bounds_lonlat(60))
    n, step = 1000, 2000
    jobs = [(x, y) for x in range(int(x0 // step), int(x1 // step) + 1) for y in range(int(y0 // step), int(y1 // step) + 1)]

    def load(job: tuple[int, int]) -> np.ndarray:
        x, y = job[0] * step, job[1] * step
        params = dict(SERVICE="WMS", VERSION="1.3.0", REQUEST="GetMap", STYLES="", CRS="EPSG:2154", LAYERS=layer,
                      FORMAT="image/x-bil;bits=32", BBOX=f"{x},{y},{x + step},{y + step}", WIDTH=n, HEIGHT=n)
        path = CACHE / "tuiles" / f"ign_{short}" / f"{job[0]}_{job[1]}.bil"
        a = np.frombuffer(_get(IGN, path, params, lambda r: len(r.content) == n * n * 4), "<f4").reshape(n, n).copy()
        # Au bord des zones vides, le serveur mélange altitudes et « pas de donnée » : on retire 4 pixels.
        a[binary_dilation((a < 100) | (a > 5000), iterations=4)] = np.nan
        return a

    out = _empty(st)
    for (x, y), data in zip(jobs, _many(jobs, load)):
        box = from_bounds(x * step, y * step, (x + 1) * step, (y + 1) * step, n, n)
        out = _join(out, _to_grid(st, data, box, "EPSG:2154", how=Resampling.average))
    return out


def lidar_hd(st: Station, need: np.ndarray) -> np.ndarray:
    return _ign(st, "IGNF_LIDAR-HD_MNT_ELEVATION.ELEVATIONGRIDCOVERAGE.LAMB93", "lidar")


def rge_alti(st: Station, need: np.ndarray) -> np.ndarray:
    return _ign(st, "ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES", "rge")


def usgs_3dep(st: Station, need: np.ndarray) -> np.ndarray:
    """3DEP dynamique : le serveur choisit le meilleur relevé, laser 1 m quand il existe."""
    x0, y0, x1, y1 = transform_bounds("EPSG:4326", "EPSG:32612", *st.bounds_lonlat(60))
    n, step = 1500, 3000
    out = _empty(st)
    for x in range(int(x0 // step) * step, int(x1) + 1, step):
        for y in range(int(y0 // step) * step, int(y1) + 1, step):
            params = dict(bbox=f"{x},{y},{x + step},{y + step}", bboxSR=32612, imageSR=32612, size=f"{n},{n}",
                          format="tiff", pixelType="F32", interpolation="RSP_BilinearInterpolation", f="image")
            data = _get(USGS, CACHE / "tuiles" / "usgs" / f"{x}_{y}.tif", params, lambda r: r.content[:2] in (b"II", b"MM"))
            with MemoryFile(data) as mem, mem.open() as ds:
                out = _join(out, _to_grid(st, ds.read(1), ds.transform, ds.crs, nodata=ds.nodata, how=Resampling.average))
    return out


def nsw_5m(st: Station, need: np.ndarray) -> np.ndarray:
    """Nouvelle-Galles du Sud : MNT de l'État au pas de 5 m, tiré de photos aériennes stéréo."""
    x0, y0, x1, y1 = transform_bounds("EPSG:4326", "EPSG:32755", *st.bounds_lonlat(60))
    n, step = 1000, 5000
    out = _empty(st)
    for x in range(int(x0 // step) * step, int(x1) + 1, step):
        for y in range(int(y0 // step) * step, int(y1) + 1, step):
            params = dict(bbox=f"{x},{y},{x + step},{y + step}", bboxSR=32755, imageSR=32755, size=f"{n},{n}",
                          format="tiff", pixelType="F32", interpolation="RSP_BilinearInterpolation", f="image")
            data = _get(NSW, CACHE / "tuiles" / "nsw" / f"{x}_{y}.tif", params, lambda r: r.content[:2] in (b"II", b"MM"))
            with MemoryFile(data) as mem, mem.open() as ds:
                a = ds.read(1)
                out = _join(out, _to_grid(st, np.where((a < -50) | (a > 3000), np.nan, a), ds.transform, ds.crs, how=Resampling.cubic))
    return out


def swissalti3d(st: Station, need: np.ndarray) -> np.ndarray:
    """swissALTI3D : dalles de 1 km au pas de 2 m."""
    x0, y0, x1, y1 = transform_bounds("EPSG:4326", "EPSG:2056", *st.bounds_lonlat(60))
    hrefs: set[str] = set()
    for x in np.arange(x0, x1, 4000):  # le service limite la taille des recherches
        for y in np.arange(y0, y1, 4000):
            r = requests.get(SWISS, params=dict(
                format="image/tiff; application=geotiff; profile=cloud-optimized", resolution="2.0", srid=2056,
                state="current", xMin=int(x), yMin=int(y), xMax=int(min(x + 4000, x1)), yMax=int(min(y + 4000, y1))),
                headers=UA, timeout=60)
            r.raise_for_status()
            hrefs |= {i["ass_asset_href"] for i in r.json()["items"]}
    out = _empty(st)
    for data in _many(sorted(hrefs), lambda h: _get(h, CACHE / "tuiles" / "swissalti3d" / h.rsplit("/", 1)[1])):
        with MemoryFile(data) as mem, mem.open() as ds:
            out = _join(out, _to_grid(st, ds.read(1, masked=True).filled(np.nan), ds.transform, ds.crs, how=Resampling.average))
    return out


def _gsi_height(rgb: np.ndarray) -> np.ndarray:
    v = rgb @ np.array([65536.0, 256.0, 1.0])
    return np.where(v == 2 ** 23, np.nan, np.where(v > 2 ** 23, v - 2 ** 24, v) * 0.01)


def gsi_1m(st: Station, need: np.ndarray) -> np.ndarray:
    return _tiles(st, "gsi_dem1a", GSI.format(kind="dem1a_png"), 16, 256, _gsi_height, need)


def gsi_5m(st: Station, need: np.ndarray) -> np.ndarray:
    out = _empty(st)
    for kind in ("dem5a", "dem5b", "dem5c"):
        out = _join(out, _tiles(st, "gsi_" + kind, GSI.format(kind=kind + "_png"), 15, 256, _gsi_height, need))
    return out


def gsi_10m(st: Station, need: np.ndarray) -> np.ndarray:
    return _tiles(st, "gsi_dem10", GSI.format(kind="dem_png"), 14, 256, _gsi_height, need)


def mapterhorn(st: Station, need: np.ndarray) -> np.ndarray:
    """Côté italien : MNT laser 2 m de la Vallée d'Aoste, redistribué en tuiles par Mapterhorn."""
    return _tiles(st, "mapterhorn", MAPTERHORN, 15, 512, lambda c: c @ np.array([256.0, 1.0, 1 / 256]) - 32768, need)


# nom -> (fonction, libellé, licence, adresse)
SOURCES = {
    "lidar_hd": (lidar_hd, "LiDAR HD, MNT (IGN)", "Licence Ouverte Etalab 2.0", "https://geoservices.ign.fr/lidarhd"),
    "rge_alti": (rge_alti, "RGE ALTI (IGN)", "Licence Ouverte Etalab 2.0", "https://geoservices.ign.fr/rgealti"),
    "swissalti3d": (swissalti3d, "swissALTI3D 2 m (swisstopo)", "données ouvertes swisstopo, source à citer",
                    "https://www.swisstopo.admin.ch/fr/modele-altimetrique-swissalti3d"),
    "mapterhorn": (mapterhorn, "MNT laser 2 m de la Vallée d'Aoste (via Mapterhorn)", "CC BY 4.0", "https://mapterhorn.com/attribution"),
    # MNT nationaux ouverts redistribués en tuiles par Mapterhorn, lus au zoom 15. Le modèle mondial à 30 m
    # n'y existe que jusqu'au zoom 12 : une tuile absente est donc un vrai trou, comblé par la source suivante.
    **{f"mapterhorn_{k}": (mapterhorn, f"{label} (via Mapterhorn)", licence, "https://mapterhorn.com/attribution") for k, label, licence in (
        ("autriche", "MNT laser 1 m d'Autriche (BEV)", "CC BY 4.0"),
        ("bozen", "MNT laser 2,5 m de la province de Bolzano", "CC0"),
        ("espagne", "MNT laser d'Espagne, 0,5 à 2 m (IGN-CNIG)", "CC BY 4.0"),
        ("suede", "Markhöjdmodell 1 m (Lantmäteriet)", "CC0"),
        ("norvege", "MNT laser 1 m de Norvège (Kartverket)", "CC BY 4.0"),
        ("ecosse", "LiDAR for Scotland 1 m (Scottish Government)", "Open Government Licence"),
        ("canada", "HRDEM laser 2 m (Ressources naturelles Canada)", "Licence du gouvernement ouvert, Canada"),
        ("nz", "New Zealand LiDAR 1m DEM (LINZ)", "CC BY 4.0"),
        ("slovaquie", "DMR 5.0 laser 1 m (ÚGKK SR)", "CC BY 4.0"),
    )},
    "nsw_5m": (nsw_5m, "NSW 5 m Elevation (Spatial Services NSW)", "CC BY 4.0", "https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_5M_Elevation/ImageServer"),
    "usgs_3dep": (usgs_3dep, "3DEP (USGS)", "domaine public", "https://www.usgs.gov/3d-elevation-program"),
    "gsi_1m": (gsi_1m, "DEM1A laser 1 m (GSI)", "conditions GSI, crédit obligatoire", "https://maps.gsi.go.jp/development/ichiran.html"),
    "gsi_5m": (gsi_5m, "DEM5 5 m (GSI)", "conditions GSI, crédit obligatoire", "https://maps.gsi.go.jp/development/ichiran.html"),
    "gsi_10m": (gsi_10m, "DEM10B 10 m (GSI)", "conditions GSI, crédit obligatoire", "https://maps.gsi.go.jp/development/ichiran.html"),
    "fabdem": (fabdem, "FABDEM V1-2 30 m", "CC BY-NC-SA 4.0 (usage non commercial)",
               "https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn"),
    "copernicus": (lambda st, need: copernicus(st), "Copernicus GLO-30", "licence Copernicus, crédit obligatoire",
                   "https://spacedata.copernicus.eu/collections/copernicus-digital-elevation-model"),
}


# --- assemblage --------------------------------------------------------------

def _fill(main: np.ndarray, backup: np.ndarray, feather_px: int) -> np.ndarray:
    """Complète `main` par `backup` avec un fondu le long de la frontière."""
    hole = np.isnan(main)
    weight = np.clip(distance_transform_edt(~hole) / max(feather_px, 1), 0, 1)
    mix = np.where(np.isnan(backup), main, np.nan_to_num(main) * weight + np.nan_to_num(backup) * (1 - weight))
    return np.where(hole, backup, mix).astype(np.float32)


def _paths(st: Station):
    stem = f"relief_{'-'.join(st.raw['relief'])}_{st.cell:g}"
    return CACHE / st.id / f"{stem}.npy", CACHE / st.id / f"{stem}.json"


def fetch_relief(st: Station) -> np.ndarray:
    """Altitudes réelles (m) sur la grille. Ni exagération, ni lissage ajouté."""
    grid_path, info_path = _paths(st)
    if grid_path.exists():
        return np.load(grid_path)
    grid, parts = _empty(st), {}
    for name in st.raw["relief"]:
        hole = np.isnan(grid)
        if not hole.any():
            break
        part = SOURCES[name][0](st, hole)
        used = float((hole & np.isfinite(part)).mean())
        print(f"  relief {name} : {used:.2%} de la zone", flush=True)
        if used > 0:
            # Fondu court entre deux relevés fins, plus long vers un modèle à 30 m.
            grid = _fill(grid, part, int((200 if name in ("copernicus", "fabdem") else 60) / st.cell)) if parts else part
            parts[name] = round(used, 5)
    if np.isnan(grid).any():
        raise RuntimeError(f"relief incomplet pour {st.id}")
    grid_path.parent.mkdir(parents=True, exist_ok=True)
    np.save(grid_path, grid.astype(np.float32))
    info_path.write_text(json.dumps(parts), encoding="utf-8")
    return grid


def used_sources(st: Station) -> dict[str, float]:
    """Part de la zone couverte par chaque source réellement utilisée."""
    return json.loads(_paths(st)[1].read_text(encoding="utf-8"))


def fetch_horizon(st: Station, half_m: float = 32000, cell: float = 160) -> np.ndarray:
    """Montagnes environnantes (64 km), pour un panorama reconnaissable."""
    cached = CACHE / st.id / "horizon.npy"
    if cached.exists():
        return np.load(cached)
    n = int(2 * half_m / cell) + 1
    tr = rasterio.Affine(cell, 0, -half_m - cell / 2, 0, -cell, half_m + cell / 2)
    pts = [st.to_lonlat(x, z) for x in (-half_m, half_m) for z in (-half_m, half_m)]
    lon, lat = zip(*pts)
    grid = np.nan_to_num(copernicus(st, tr, (n, n), (min(lon), min(lat), max(lon), max(lat)), step=120))
    cached.parent.mkdir(parents=True, exist_ok=True)
    np.save(cached, grid)
    return grid
