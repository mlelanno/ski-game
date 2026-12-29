"""Occupation du sol ESA WorldCover 2021 (10 m) : forêt, eau, glaciers."""
from __future__ import annotations

import math

import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.warp import reproject
from scipy.ndimage import gaussian_filter

from .config import CACHE, Station
from .remote import open_cog

URL = "https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_{t}_Map.tif"
TREE, ICE, WATER = 10, 70, 80


def fetch_landcover(st: Station) -> dict[str, np.ndarray]:
    """Fractions 0..1 par cellule."""
    cached = CACHE / st.id / f"landcover_{st.cell:g}.npz"
    if cached.exists():
        return dict(np.load(cached))
    west, south, east, north = st.bounds_lonlat(100)
    out = {k: np.zeros((st.rows, st.cols), np.float32) for k in ("forest", "ice", "water")}
    for la in range(math.floor(south / 3) * 3, math.floor(north / 3) * 3 + 1, 3):
        for lo in range(math.floor(west / 3) * 3, math.floor(east / 3) * 3 + 1, 3):
            name = f"{'N' if la >= 0 else 'S'}{abs(la):02d}{'E' if lo >= 0 else 'W'}{abs(lo):03d}"
            with open_cog(URL.format(t=name)) as ds:
                win = rasterio.windows.from_bounds(
                    max(west, ds.bounds.left), max(south, ds.bounds.bottom),
                    min(east, ds.bounds.right), min(north, ds.bounds.top), ds.transform).round_offsets().round_lengths()
                data, tr = ds.read(1, window=win), ds.window_transform(win)
                for key, code in (("forest", TREE), ("ice", ICE), ("water", WATER)):
                    dst = np.zeros((st.rows, st.cols), np.float32)
                    reproject((data == code).astype(np.float32), dst, src_transform=tr, src_crs=ds.crs,
                              dst_transform=st.transform, dst_crs=st.crs, resampling=Resampling.bilinear)
                    out[key] = np.maximum(out[key], dst)
    out = {k: gaussian_filter(v, 0.8) for k, v in out.items()}
    cached.parent.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(cached, **out)
    return out
