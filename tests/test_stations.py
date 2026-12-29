"""Vérifie les stations générées et les fonctions de base du pipeline : python -m pytest tests"""
import gzip
import json
import math

import numpy as np
import pytest
from shapely.geometry import LineString

from pipeline.build import along, pick_run
from pipeline.config import OUTPUT, all_ids, load_station
from pipeline.network import split_names
from pipeline.validate import MAX_SLOPE, check, gap

IDS = all_ids()


@pytest.fixture(params=IDS)
def doc(request):
    return json.loads((OUTPUT / request.param / "station.json").read_text(encoding="utf-8"))


def raw(doc, name):
    return gzip.decompress((OUTPUT / doc["id"] / name).read_bytes())


def test_six_stations():
    assert len(IDS) == 6
    assert len({load_station(i).raw["order"] for i in IDS}) == 6


def test_grids_have_the_announced_size(doc):
    n = doc["cols"] * doc["rows"]
    h = np.frombuffer(raw(doc, "height.bin"), "<f4")
    assert h.size == n and np.isfinite(h).all()
    assert len(raw(doc, "surface.bin")) == n * 4
    assert len(raw(doc, "detail.bin")) == n * 4


def test_trees_match_their_chunks(doc):
    total = len(raw(doc, "trees.bin")) // 4
    end = 0
    for cx, cz, start, count, *kinds in doc["tree_chunks"]:
        assert start == end and sum(kinds) == count
        end = start + count
    assert end == total


def test_runs_go_down_and_stay_inside(doc):
    half_x, half_z = doc["size"][0] / 2, doc["size"][1] / 2
    for p in doc["pistes"]:
        for line in p["lines"]:
            assert all(abs(x) <= half_x and abs(z) <= half_z for x, z, *_ in line)
        if p["tracked"]:
            assert p["length_m"] > 0 and p["vertical_m"] >= 0


def test_lifts_have_two_ends(doc):
    for lift in doc["lifts"]:
        assert len(lift["points"]) >= 2
        assert all(math.isfinite(v) for point in lift["points"] for v in point)


def test_sources_are_given(doc):
    assert doc["official"]["sources"], "chiffres officiels sans source"
    assert len(check(doc)) >= 4


def test_alerts_are_the_known_ones():
    """Une nouvelle alerte doit être regardée par un humain, pas ignorée."""
    alerts = set()
    for i in IDS:
        d = json.loads((OUTPUT / i / "station.json").read_text(encoding="utf-8"))
        alerts |= {(i, r["key"]) for r in check(d) if r["alert"]}
        alerts |= {(i, p["name"]) for p in d["pistes"] if p["tracked"] and p["max_slope_pct"] > MAX_SLOPE}
    assert alerts == {("niseko", "bottom_m"), ("markstein", "vertical_m"), ("markstein", "top_m"),
                      ("tignes_val_disere", "Couloir de petite balme")}


def test_along_and_gap():
    x, z, a = along(LineString([(0, 0), (100, 0)]), 40)
    assert (round(x), round(z), round(a, 3)) == (40, 0, 0)
    assert gap(110, 100) == pytest.approx(0.1)


def test_pick_run_prefers_named_run():
    runs = [{"name": "Longue", "tracked": True, "length_m": 5000}, {"name": "Voulue", "tracked": True, "length_m": 900}]
    assert pick_run(runs, ["voulue"])["name"] == "Voulue"
    assert pick_run(runs, ["absente"])["name"] == "Longue"


def test_split_names_handles_empty():
    assert split_names(None) == []
