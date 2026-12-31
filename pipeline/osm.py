"""Données OpenStreetMap brutes, lues par Overpass et gardées en cache : ski, pylônes, eau, bâtiments, lieux."""
from __future__ import annotations

import json
import time

import requests

from .config import CACHE, Station

UA = {"User-Agent": "ski-game/1.0 (projet personnel, github.com/mlelanno)"}
# Les instances publiques tombent souvent : on les essaie à tour de rôle.
OVERPASS = (
    "https://overpass-api.de/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
)
# {b} = zone de la station
QUERIES = {
    "osm_brut": '(way["piste:type"]{b};relation["piste:type"]{b};way["aerialway"]{b};'
                'way["railway"~"^(funicular|rack|narrow_gauge)$"]{b};);out meta geom;',
    "pylones": 'node["aerialway"]{b};out;',
    "eau_brut": '(way["natural"="water"]{b};relation["natural"="water"]{b};'
                'way["waterway"~"^(river|stream|canal|ditch|drain|riverbank)$"]{b};'
                'nwr["waterway"="waterfall"]{b};way["landuse"="reservoir"]{b};);out geom;',
    "batiments": '(way["building"]{b};relation["building"]["type"="multipolygon"]{b};);out geom;',
    "lieux": '(node["natural"="peak"]["name"]{b};nwr["tourism"~"^(alpine_hut|wilderness_hut|viewpoint)$"]{b};'
             'nwr["amenity"="restaurant"]["name"]{b};nwr["natural"="glacier"]["name"]{b};'
             'nwr["waterway"="waterfall"]{b};nwr["amenity"="place_of_worship"]["name"]{b};);out tags center;',
    "routes": '(way["highway"~"^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|service|pedestrian|footway|steps|path)(_link)?$"]{b};'
              'nwr["amenity"="parking"]{b};node["highway"~"^(bus_stop|street_lamp)$"]{b};);out geom;',
}


def overpass(query: str, attempts: int = 8) -> list[dict]:
    last = ""
    for i in range(attempts):
        try:
            r = requests.post(OVERPASS[i % len(OVERPASS)], data={"data": query}, headers=UA, timeout=130)
            if r.status_code == 200:
                data = r.json()
                if "remark" not in data:
                    return data["elements"]
                last = data["remark"]
            else:
                last = f"HTTP {r.status_code}"
        except (requests.RequestException, ValueError) as err:
            last = type(err).__name__
        time.sleep(6 + 4 * i)
    raise RuntimeError(f"Overpass indisponible ({last})")


def fetch(st: Station, what: str) -> list[dict]:
    """Un des jeux de `QUERIES` pour la zone de la station."""
    cached = CACHE / st.id / f"{what}.json"
    if not cached.exists():
        west, south, east, north = st.bounds_lonlat()
        box = f"({south:.5f},{west:.5f},{north:.5f},{east:.5f})"
        query = "way(id:%s);out tags geom;" % ",".join(st.raw["acces"]["chemins"]) if what == "acces" else QUERIES[what].replace("{b}", box)
        data = overpass("[out:json][timeout:110];" + query)
        cached.parent.mkdir(parents=True, exist_ok=True)
        cached.write_text(json.dumps(data), encoding="utf-8")
        time.sleep(2)
    return json.loads(cached.read_text(encoding="utf-8"))
