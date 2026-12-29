"""Pistes et remontées (OpenSkiMap, dérivé d'OSM) + bâtiments et POI (Overpass)."""
from __future__ import annotations

import json
import time
from typing import Any

import requests

from .config import CACHE, Station

UA = {"User-Agent": "ski-game/1.0 (projet personnel, github.com/mlelanno)"}
OPENSKIMAP = "https://tiles.openskimap.org/geojson/{kind}.geojson"
# Les instances publiques tombent souvent : on les essaie dans l'ordre.
OVERPASS = (
    "https://overpass.private.coffee/api/interpreter",
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
)


def _download(url: str, path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".part")
    with requests.get(url, headers=UA, stream=True, timeout=120) as r:
        r.raise_for_status()
        with open(tmp, "wb") as f:
            for chunk in r.iter_content(1 << 20):
                f.write(chunk)
    tmp.rename(path)


def _first_point(coords: Any) -> list[float]:
    while isinstance(coords[0], list):
        coords = coords[0]
    return coords


def fetch_ski(st: Station) -> dict[str, list[dict]]:
    """Extrait les pistes et remontées de la bbox. L'export mondial est mis en cache."""
    cached = CACHE / st.id / "ski.json"
    if cached.exists():
        return json.loads(cached.read_text(encoding="utf-8"))
    west, south, east, north = st.bounds_lonlat()
    out: dict[str, list[dict]] = {}
    for kind in ("runs", "lifts"):
        world = CACHE / f"{kind}.geojson"
        if not world.exists():
            print(f"  téléchargement OpenSkiMap {kind}…")
            _download(OPENSKIMAP.format(kind=kind), world)
        found = []
        with open(world, encoding="utf-8") as f:
            for line in f:  # une entité par ligne : pas besoin de tout charger
                line = line.strip().rstrip(",")
                if not line.startswith('{"geometry"'):
                    continue
                feat = json.loads(line)
                lon, lat = _first_point(feat["geometry"]["coordinates"])[:2]
                if south <= lat <= north and west <= lon <= east:
                    feat["properties"].pop("skiAreas", None)
                    found.append(feat)
        out[kind] = found
    cached.parent.mkdir(parents=True, exist_ok=True)
    cached.write_text(json.dumps(out), encoding="utf-8")
    return out


def overpass(query: str, attempts: int = 12) -> list[dict]:
    last = ""
    for i in range(attempts):
        url = OVERPASS[i % len(OVERPASS)]
        try:
            r = requests.post(url, data={"data": query}, headers=UA, timeout=100)
            if r.status_code == 200:
                data = r.json()
                if "remark" not in data:
                    return data["elements"]
                last = data["remark"]
            else:
                last = f"HTTP {r.status_code}"
        except (requests.RequestException, ValueError) as err:
            last = type(err).__name__
        time.sleep(4)
    raise RuntimeError(f"Overpass indisponible ({last})")


def fetch_places(st: Station) -> dict[str, list[dict]]:
    """Bâtiments, sommets, refuges, restaurants et points de vue."""
    cached = CACHE / st.id / "places.json"
    if cached.exists():
        return json.loads(cached.read_text(encoding="utf-8"))
    west, south, east, north = st.bounds_lonlat()
    box = f"({south:.5f},{west:.5f},{north:.5f},{east:.5f})"
    poi = overpass(
        "[out:json][timeout:80];("
        f'node["natural"="peak"]["name"]{box};nwr["tourism"~"^(alpine_hut|wilderness_hut|viewpoint)$"]{box};'
        f'nwr["amenity"="restaurant"]["name"]{box};nwr["natural"="glacier"]["name"]{box};'
        f'nwr["waterway"="waterfall"]{box};nwr["amenity"="place_of_worship"]["name"]{box};'
        ");out tags center;"
    )
    buildings = overpass(f'[out:json][timeout:90];way["building"]{box};out tags geom;')
    out = {"poi": poi, "buildings": buildings}
    cached.parent.mkdir(parents=True, exist_ok=True)
    cached.write_text(json.dumps(out), encoding="utf-8")
    return out
