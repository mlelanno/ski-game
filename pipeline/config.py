"""Lecture des configs de station et géométrie de la grille locale."""
from __future__ import annotations

import json
import math
import os
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import numpy as np
from affine import Affine
from pyproj import CRS, Transformer

ROOT = Path(__file__).resolve().parent.parent
STATIONS = ROOT / "stations"
CACHE = Path(os.environ.get("OPENSKITOUR_CACHE", "D:/OpenSkiTour/cache-donnees"))  # sources brutes, hors du dépôt
OUTPUT = ROOT / "game" / "data" / "stations"
TILE_M = 128  # taille des tuiles de végétation
REQUIRED = ("id", "name", "country", "bbox", "cell_m", "relief", "colors", "forest", "official")


@dataclass
class Station:
    """Config d'une station + grille métrique centrée sur sa bbox.

    Repère du jeu : x vers l'est, z vers le sud, origine au centre.
    """

    raw: dict[str, Any]
    cell: float = field(init=False)
    cols: int = field(init=False)
    rows: int = field(init=False)

    def __post_init__(self) -> None:
        missing = [k for k in REQUIRED if k not in self.raw]
        if missing:
            raise ValueError(f"config incomplète, champs manquants : {missing}")
        if "exaggeration" in self.raw:
            raise ValueError("le relief est réel : le champ exaggeration n'existe plus")
        s, w, n, e = self.raw["bbox"]
        if not (s < n and w < e):
            raise ValueError("bbox attendue sous la forme [sud, ouest, nord, est]")
        self.lat0, self.lon0 = (s + n) / 2, (w + e) / 2
        self.crs = CRS.from_proj4(
            f"+proj=tmerc +lat_0={self.lat0} +lon_0={self.lon0} +k=1 +datum=WGS84 +units=m +no_defs"
        )
        self._fwd = Transformer.from_crs("EPSG:4326", self.crs, always_xy=True)
        self._inv = Transformer.from_crs(self.crs, "EPSG:4326", always_xy=True)
        xw, _ = self._fwd.transform(w, self.lat0)
        _, yn = self._fwd.transform(self.lon0, n)
        self.cell = float(self.raw["cell_m"])
        self.size_x = math.ceil(2 * abs(xw) / TILE_M) * TILE_M
        self.size_z = math.ceil(2 * abs(yn) / TILE_M) * TILE_M
        # Un sommet sur chaque bord : (taille / cellule) + 1.
        self.cols = int(math.ceil(self.size_x / self.cell)) + 1
        self.rows = int(math.ceil(self.size_z / self.cell)) + 1

    @property
    def id(self) -> str:
        return self.raw["id"]

    @property
    def transform(self) -> Affine:
        """Affine raster (coin haut-gauche des pixels) dans le CRS local."""
        c = self.cell
        return Affine(c, 0, -self.size_x / 2 - c / 2, 0, -c, self.size_z / 2 + c / 2)

    def to_xz(self, lon: Any, lat: Any) -> tuple[Any, Any]:
        x, y = self._fwd.transform(lon, lat)
        return x, -np.asarray(y) if hasattr(y, "__len__") else -y

    def to_lonlat(self, x: float, z: float) -> tuple[float, float]:
        return self._inv.transform(x, -z)

    def bounds_lonlat(self, margin_m: float = 0.0) -> tuple[float, float, float, float]:
        """(ouest, sud, est, nord) couvrant toute la grille."""
        hx, hz = self.size_x / 2 + margin_m, self.size_z / 2 + margin_m
        pts = [self.to_lonlat(x, z) for x in (-hx, 0, hx) for z in (-hz, 0, hz)]
        lon, lat = zip(*pts)
        return min(lon), min(lat), max(lon), max(lat)

    def inside(self, x: float, z: float, margin: float = 0.0) -> bool:
        return abs(x) <= self.size_x / 2 - margin and abs(z) <= self.size_z / 2 - margin

    def grid_index(self, x: Any, z: Any) -> tuple[Any, Any]:
        """Position fractionnaire (colonne, ligne) dans la grille."""
        return (np.asarray(x) + self.size_x / 2) / self.cell, (np.asarray(z) + self.size_z / 2) / self.cell


def load_station(station_id: str) -> Station:
    path = STATIONS / f"{station_id}.json"
    if not path.exists():
        raise FileNotFoundError(f"station inconnue : {station_id}")
    return Station(json.loads(path.read_text(encoding="utf-8")))


def all_ids() -> list[str]:
    configs = [json.loads(p.read_text(encoding="utf-8")) for p in STATIONS.glob("*.json")]
    return [c["id"] for c in sorted(configs, key=lambda c: c.get("order", 99))]


def sample(grid: np.ndarray, st: Station, x: Any, z: Any) -> np.ndarray:
    """Lecture bilinéaire d'une grille de la station, bornée aux bords."""
    c, r = st.grid_index(x, z)
    c = np.clip(c, 0, st.cols - 1.001)
    r = np.clip(r, 0, st.rows - 1.001)
    c0, r0 = np.floor(c).astype(int), np.floor(r).astype(int)
    fc, fr = c - c0, r - r0
    return (
        grid[r0, c0] * (1 - fc) * (1 - fr) + grid[r0, c0 + 1] * fc * (1 - fr)
        + grid[r0 + 1, c0] * (1 - fc) * fr + grid[r0 + 1, c0 + 1] * fc * fr
    )
