"""Garde la fidélité au réel des stations générées : python -m pytest tests

Les témoins de tests/reference viennent d'OSM et des reliefs sources : ces tests tournent sans le cache.
"""
import gzip
import json
import math

import numpy as np
import pytest
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point

from pipeline.build import GROOM_MAX_M, along, passes_under, pick_run
from pipeline.config import OUTPUT, STATIONS, Station, all_ids, load_station, sample
from pipeline.nature import densify, fingerprint
from pipeline.network import GONE_NAME, clean_name, difficulty, gone_reason, run_names, supports
from pipeline.validate import MAX_SLOPE, REFERENCE, check, gap, heights, lift_shape, load, piste_shape, smooth_ground

IDS = all_ids()
EDGE_M = 85.0  # le jeu repousse le skieur dans les 90 derniers mètres de la carte
TRACE_M = 1.0  # écart horizontal admis avec OSM (simplification 0,4 m + arrondi)
MAX_FILE = 50e6
# Doubles voies et boucles de croisement : le jeu garde une voie, l'autre est à quelques mètres.
TWO_TRACKS = {"1104054318", "333301451", "359525370"}  # Perce-Neige, Matterhorn Express 3, Leisee-Shuttle
# Raideurs regardées une par une : deux vrais couloirs hors-piste.
STEEP = {("tignes_val_disere", "Couloir de petite balme"), ("tignes_val_disere", "Couloir de la Table d'orientation")}


@pytest.fixture(params=IDS, scope="module")
def doc(request):
    return load(request.param)


@pytest.fixture(scope="module")
def witness(doc):
    return json.loads(gzip.decompress((REFERENCE / f"{doc['id']}.json.gz").read_bytes()))


@pytest.fixture(scope="module")
def water(doc):
    return json.loads((OUTPUT / doc["id"] / "water.json").read_text(encoding="utf-8"))


def raw(doc, name):
    return gzip.decompress((OUTPUT / doc["id"] / name).read_bytes())


# --- fidélité au réel --------------------------------------------------------

def test_nothing_is_stretched_or_invented(doc):
    assert doc["exaggeration"] == 1.0
    assert doc["kickers"] == [], "aucun tremplin inventé"
    config = json.loads((STATIONS / f"{doc['id']}.json").read_text(encoding="utf-8"))
    assert "exaggeration" not in config
    with pytest.raises(ValueError):
        Station({**config, "exaggeration": 1.12})
    assert GROOM_MAX_M <= 0.5


def test_heights_match_the_source(doc, witness):
    st, h = load_station(doc["id"]), heights(doc)
    q = np.array(witness["sur_piste"])
    err = np.abs(sample(h, st, q[:, 0], q[:, 1]) - q[:, 2])
    assert np.percentile(err, 95) < 0.1 and err.max() < 1.5, "profil en long déplacé"
    felt = np.abs(smooth_ground(h, st, q[:, 0], q[:, 1]) - q[:, 2])
    assert np.percentile(felt, 95) < 1.0, "sol joué trop loin du relief"
    q = np.array(witness["partout"])
    err = np.abs(sample(h, st, q[:, 0], q[:, 1]) - q[:, 2])
    assert np.percentile(err, 95) < 0.3 and np.median(err) < 0.02


def test_every_osm_run_is_there_and_not_moved(doc, witness):
    owner = {i: piste_shape(p) for p in doc["pistes"] for i in p["osm"]}
    for i, pts in witness["pistes"].items():
        assert int(i) in owner, f"piste OSM {i} absente"
        assert max(owner[int(i)].distance(Point(p)) for p in pts) < TRACE_M, f"piste OSM {i} déplacée"


def test_every_osm_lift_is_there_and_not_moved(doc, witness):
    owner = {i: lift_shape(l) for l in doc["lifts"] for i in l["osm_ids"]}
    for i, pts in witness["remontees"].items():
        assert int(i) in owner, f"remontée OSM {i} absente"
        assert max(owner[int(i)].distance(Point(p)) for p in pts) < (6.5 if i in TWO_TRACKS else 3), f"remontée OSM {i} déplacée"


def test_no_run_without_osm(doc, witness):
    for p in doc["pistes"]:
        assert p["osm"], p["name"]
        if p["difficulty"] != "liaison":
            assert any(str(i) in witness["pistes"] for i in p["osm"]), f"{p['name']} n'est pas dans OSM"
        assert p["width_source"] in ("osm_surface", "osm_balise", "estimee")


def test_nothing_closed_for_good(doc):
    assert not [i["name"] for i in doc["pistes"] + doc["lifts"] if GONE_NAME.search(i["name"])]


def test_figures_match_published_ones(doc):
    assert doc["official"]["sources"], "chiffres officiels sans source"
    rows = check(doc)
    assert len(rows) >= 4
    bad = [r["key"] for r in rows if r["alert"] and r["key"] in ("top_m", "bottom_m")]
    assert not bad, "point haut ou bas à regarder"


def test_steep_runs_were_looked_at(doc):
    steep = {(doc["id"], p["name"]) for p in doc["pistes"] if p["max_slope_pct"] > MAX_SLOPE}
    assert steep <= STEEP


# --- eau ---------------------------------------------------------------------

def test_streams_never_climb(water):
    for s in water["streams"]:
        y = np.array(s["line"])[:, 1]
        assert (np.diff(y) <= 0.011).all(), s.get("name")


def test_lakes_are_flat_and_closed(water):
    for l in water["lakes"]:
        assert math.isfinite(l["level"]) and l["rings"] and all(len(r) >= 3 for r in l["rings"])


# --- format lu par le jeu ----------------------------------------------------

def test_six_stations():
    assert len(IDS) == 6
    assert len({load_station(i).raw["order"] for i in IDS}) == 6


def test_grids_have_the_announced_size(doc):
    n = doc["cols"] * doc["rows"]
    h = np.frombuffer(raw(doc, "height.bin"), "<f4")
    assert h.size == n and np.isfinite(h).all()
    assert len(raw(doc, "surface.bin")) == n * 4
    assert len(raw(doc, "detail.bin")) == n * 4
    assert all(p.stat().st_size < MAX_FILE for p in (OUTPUT / doc["id"]).iterdir())


def forest(doc):
    """Positions (x, z) de tous les arbres et en-tête de nature.json."""
    head = json.loads((OUTPUT / doc["id"] / "nature.json").read_text(encoding="utf-8"))
    d = np.frombuffer(raw(doc, "nature.bin"), np.uint8).reshape(-1, 4)
    end, places = 0, []
    for bx, bz, start, count in head["blocks"]:
        assert start == end and count > 0
        end = start + count
        places.append(d[start:end, :2] + np.array([bx, bz]) * head["block"] - np.array(doc["size"]) / 2)
    assert (d[end:] == 0).all(), "bourrage de fin de texture"
    return head, np.vstack(places)


def test_forest_leaves_everything_open(doc):
    head, p = forest(doc)
    assert head["source"] == fingerprint(OUTPUT / doc["id"], doc), "relancer python -m pipeline.nature"
    assert len(p) > 100_000
    tree = cKDTree(p)
    nearest = lambda lines: tree.query(np.vstack([densify(l, 2.0) for l in lines]))[0].min()
    assert nearest([l for r in doc["pistes"] for l in r["lines"]]) > 4, "arbre sur une piste"
    assert nearest([np.array(l["points"])[:, [0, 2]] for l in doc["lifts"]]) > 5, "arbre sous un câble"
    for x, z, length, width, angle, *_ in doc["buildings"]:
        q = p[tree.query_ball_point([x, z], math.hypot(length, width) / 2 + 1)] - [x, z]
        u, v = q @ [math.cos(angle), math.sin(angle)], q @ [-math.sin(angle), math.cos(angle)]
        assert not ((abs(u) < length / 2) & (abs(v) < width / 2)).any(), "arbre dans un bâtiment"


def test_runs_go_down_and_stay_inside(doc):
    half_x, half_z = doc["size"][0] / 2, doc["size"][1] / 2
    h, st = heights(doc), load_station(doc["id"])
    for p in doc["pistes"]:
        for line in p["lines"]:
            assert all(abs(x) <= half_x and abs(z) <= half_z for x, z in line)
        (ax, az), (bx, bz) = p["lines"][0][0], p["lines"][0][-1]
        a, b = sample(h, st, [ax, bx], [az, bz])
        assert a >= b - 1, f"{p['name']} remonte"


def test_whole_runs_stay_off_the_edge(doc):
    half = np.array(doc["size"]) / 2
    for p in doc["pistes"]:
        room = min(float((half - np.abs(np.array(l))).min()) for l in p["lines"])
        assert room > EDGE_M or room < 5, f"{p['name']} finit trop près du bord"  # moins de 5 m : coupée par la carte


def test_lifts_stay_above_ground(doc):
    h, st = heights(doc) - doc["base_alt"], load_station(doc["id"])
    for lift in doc["lifts"]:
        p = np.array(lift["points"])
        assert len(p) >= 2 and np.isfinite(p).all()
        for a, b in zip(p, p[1:]):
            q = a + (b - a) * np.linspace(0, 1, max(2, int(np.hypot(*(b - a)[[0, 2]]) / 5)))[:, None]
            assert (q[:, 1] - sample(h, st, q[:, 0], q[:, 2])).min() > -3, lift["name"]


# --- fonctions ---------------------------------------------------------------

def test_colours_follow_the_country():
    tags = {"piste:type": "downhill", "piste:difficulty": "easy"}
    assert difficulty(load_station("tignes_val_disere"), tags) == "bleue"
    assert difficulty(load_station("jackson_hole"), tags) == "verte"
    assert difficulty(load_station("niseko"), tags) == "verte"
    assert difficulty(load_station("zermatt"), {"piste:type": "downhill"}) is None


def test_closed_runs_are_seen():
    assert gone_reason({"name": "Grenzpiste (stillgelegt)"}) and gone_reason({"abandoned": "yes"}) and gone_reason({"razed": "2019"})
    # Le nom d'un itinéraire peut évoquer d'anciens téléskis sans que l'itinéraire soit fermé.
    assert not gone_reason({"name": "Anciens téléskis de Grande Balme"}) and not gone_reason({"disused": "no", "note": "Often closed"})


def test_roofs_and_bridges_are_not_walls():
    assert passes_under({"building": "roof"}) and passes_under({"building": "yes", "wall": "no"})
    assert not passes_under({"building": "yes"})


def test_names():
    assert run_names({"name": "Moosstrasse", "piste:name": "Moos", "ref": "43"}) == ("Moos", "43")
    assert run_names({"ref": "6.0"}) == ("Piste 6", "6")
    assert clean_name(None) == "" and clean_name("スーパーコース; Super") == "Super"


def test_estimated_supports_clear_a_bump():
    d = np.arange(0, 505, 5.0)
    ground = 40 * np.exp(-((d - 250) / 60) ** 2)
    pts = np.array(supports(d, ground, 130, 10, 4.5))
    assert (np.interp(d, pts[:, 0], pts[:, 1]) - ground).min() > 1


def test_along_and_gap():
    x, z, a = along(LineString([(0, 0), (100, 0)]), 40)
    assert (round(x), round(z), round(a, 3)) == (40, 0, 0)
    assert gap(110, 100) == pytest.approx(0.1)


def test_pick_run_prefers_named_run():
    runs = [{"name": "Longue", "tracked": True, "length_m": 5000}, {"name": "Voulue", "tracked": True, "length_m": 900}]
    assert pick_run(runs, ["voulue"])["name"] == "Voulue"
    assert pick_run(runs, ["absente"])["name"] == "Longue"
