"""Relief : une fonction par source, toutes ramenées à la grille de la station."""
from __future__ import annotations

import math
import time

import numpy as np
import rasterio
import requests
from rasterio.enums import Resampling
from rasterio.io import MemoryFile
from rasterio.transform import from_bounds
from rasterio.warp import reproject, transform_bounds
from scipy.ndimage import distance_transform_edt, gaussian_filter

from .config import CACHE, Station
from .osm import UA
from .remote import MissingTile, open_cog

COP = "https://copernicus-dem-30m.s3.amazonaws.com/{n}/{n}.tif"
IGN = "https://data.geopf.fr/wms-r/wms"
USGS = "https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer/exportImage"
SWISS = "https://ogd.swisstopo.admin.ch/services/swiseld/services/assets/ch.swisstopo.swissalti3d/search"


def _empty(st: Station) -> np.ndarray:
    return np.full((st.rows, st.cols), np.nan, dtype=np.float32)


def _to_grid(st: Station, src: np.ndarray, src_transform, src_crs, dst_transform=None, shape=None,
             nodata=np.nan, how=Resampling.cubic) -> np.ndarray:
    dst = np.full(shape or (st.rows, st.cols), np.nan, dtype=np.float32)
    reproject(src.astype(np.float32), dst, src_transform=src_transform, src_crs=src_crs, src_nodata=nodata,
              dst_transform=dst_transform or st.transform, dst_crs=st.crs, dst_nodata=np.nan, resampling=how)
    return dst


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
            out = np.where(np.isnan(out), part, out)
    return out


def _ign_tile(st: Station, x: float, y: float, step: float, n: int, attempts: int = 6) -> np.ndarray:
    """Une dalle IGN, gardée en cache : le service est parfois lent."""
    path = CACHE / st.id / f"ign_{x:.0f}_{y:.0f}_{step:.0f}.npy"
    if path.exists():
        return np.load(path)
    params = dict(SERVICE="WMS", VERSION="1.3.0", REQUEST="GetMap", STYLES="", CRS="EPSG:2154",
                  LAYERS="ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES", FORMAT="image/x-bil;bits=32",
                  BBOX=f"{x},{y},{x + step},{y + step}", WIDTH=n, HEIGHT=n)
    for i in range(attempts):
        try:
            r = requests.get(IGN, params=params, headers=UA, timeout=45)
            if r.status_code == 200 and len(r.content) == n * n * 4:
                data = np.frombuffer(r.content, dtype="<f4").reshape(n, n).copy()
                path.parent.mkdir(parents=True, exist_ok=True)
                np.save(path, data)
                return data
        except requests.RequestException:
            pass
        time.sleep(2 + 2 * i)
    raise RuntimeError("service IGN indisponible")


def rge_alti(st: Station) -> np.ndarray:
    """RGE ALTI via le WMS raster de l'IGN, en flottants 32 bits."""
    x0, y0, x1, y1 = transform_bounds("EPSG:4326", "EPSG:2154", *st.bounds_lonlat(150))
    res = min(st.cell, 5.0)
    step = 1000 * res
    out = _empty(st)
    y = y0
    while y < y1:
        x = x0
        while x < x1:
            w = h = 1000
            data = _ign_tile(st, x, y, step, w)
            data[(data < -50) | (data > 5000)] = np.nan
            part = _to_grid(st, data, from_bounds(x, y, x + step, y + step, w, h), "EPSG:2154")
            out = np.where(np.isnan(out), part, out)
            x += step - 4 * res  # léger recouvrement pour éviter les coutures
        y += step - 4 * res
    return out


def usgs_3dep(st: Station) -> np.ndarray:
    west, south, east, north = st.bounds_lonlat(150)
    w, h = min(4000, st.cols + 60), min(4000, st.rows + 60)
    r = requests.get(USGS, params=dict(
        bbox=f"{west},{south},{east},{north}", bboxSR=4326, imageSR=4326, size=f"{w},{h}", format="tiff",
        pixelType="F32", interpolation="RSP_BilinearInterpolation", f="image"), headers=UA, timeout=180)
    r.raise_for_status()
    with MemoryFile(r.content) as mem, mem.open() as ds:
        return _to_grid(st, ds.read(1), ds.transform, ds.crs, nodata=ds.nodata)


def swissalti3d(st: Station) -> np.ndarray:
    """swissALTI3D 2 m : dalles de 1 km, lues à la résolution de la grille."""
    x0, y0, x1, y1 = transform_bounds("EPSG:4326", "EPSG:2056", *st.bounds_lonlat(100))
    hrefs: list[str] = []
    x = x0
    while x < x1:  # le service limite la taille des recherches
        y = y0
        while y < y1:
            r = requests.get(SWISS, params=dict(
                format="image/tiff; application=geotiff; profile=cloud-optimized", resolution="2.0", srid=2056,
                state="current", xMin=int(x), yMin=int(y), xMax=int(min(x + 4000, x1)), yMax=int(min(y + 4000, y1))),
                headers=UA, timeout=60)
            r.raise_for_status()
            hrefs += [i["ass_asset_href"] for i in r.json()["items"]]
            y += 4000
        x += 4000
    out = _empty(st)
    for href in sorted(set(hrefs)):
        with open_cog(href) as ds:
            n = max(2, int(1000 / st.cell))
            data = ds.read(1, out_shape=(n, n), resampling=Resampling.average, masked=True).filled(np.nan)
            tr = ds.transform * rasterio.Affine.scale(ds.width / n, ds.height / n)
            part = _to_grid(st, data, tr, ds.crs, how=Resampling.bilinear)
        out = np.where(np.isnan(out), part, out)
    # Le lissage laisse un liseré vide entre dalles : on le comble avec les voisins.
    hole = np.isnan(out)
    dist, idx = distance_transform_edt(hole, return_indices=True)
    return np.where(hole & (dist <= 2), out[tuple(idx)], out)


def _fill(main: np.ndarray, backup: np.ndarray, feather_px: int) -> np.ndarray:
    """Complète `main` par `backup` avec un fondu progressif le long de la frontière."""
    hole = np.isnan(main)
    if not hole.any():
        return main
    weight = np.clip(distance_transform_edt(~hole) / feather_px, 0, 1)
    return np.where(hole, backup, np.nan_to_num(main) * weight + backup * (1 - weight)).astype(np.float32)


SOURCES = {"copernicus": copernicus, "rge_alti": rge_alti, "usgs_3dep": usgs_3dep, "swissalti3d": swissalti3d}


def fetch_relief(st: Station) -> np.ndarray:
    """Altitudes réelles (m) sur la grille, sans trou."""
    cached = CACHE / st.id / f"relief_{st.raw['relief']}_{st.cell:g}.npy"
    if cached.exists():
        return np.load(cached)
    try:
        grid = SOURCES[st.raw["relief"]](st)
    except (requests.RequestException, RuntimeError, KeyError) as err:
        # Repli honnête : la source réellement utilisée est écrite dans le rapport.
        print(f"  ALERTE relief {st.raw['relief']} indisponible ({err}) -> Copernicus")
        (CACHE / st.id).mkdir(parents=True, exist_ok=True)
        grid = copernicus(st)
        fallback = grid if np.isfinite(grid).all() else np.nan_to_num(grid)
        np.save(CACHE / st.id / f"relief_copernicus_{st.cell:g}.npy", fallback)
        return fallback
    coverage = float(np.isfinite(grid).mean())
    print(f"  relief {st.raw['relief']} : {coverage:.0%} de la zone")
    if coverage < 1.0:
        grid = _fill(grid, copernicus(st), int(200 / st.cell))
    if np.isnan(grid).any():  # mer ou bord de tuile
        idx = distance_transform_edt(np.isnan(grid), return_distances=False, return_indices=True)
        grid = grid[tuple(idx)]
    grid = gaussian_filter(grid, 0.6).astype(np.float32)
    cached.parent.mkdir(parents=True, exist_ok=True)
    np.save(cached, grid)
    return grid


def used_source(st: Station) -> str:
    """Source de relief réellement disponible en cache."""
    main = CACHE / st.id / f"relief_{st.raw['relief']}_{st.cell:g}.npy"
    return st.raw["relief"] if main.exists() else "copernicus"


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
