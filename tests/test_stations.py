"""Garde la fidélité au réel des stations générées : python -m pytest tests

Les témoins de tests/reference viennent d'OSM et des reliefs sources : ces tests tournent sans le cache.
"""
import gzip
import json
import math

import numpy as np
import pytest
import shapely
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import substring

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
TWO_TRACKS = {"1104054318", "333301451", "359525370", "30014567"}  # Perce-Neige, Matterhorn Express 3, Leisee-Shuttle, Bergbanan (Åre)
# Raideurs regardées une par une : de vrais couloirs non damés, aussi raides dans le relief source.
STEEP = {("tignes_val_disere", "Couloir de petite balme"), ("tignes_val_disere", "Couloir de la Table d'orientation"),
    ("whistler", "DOA (Down, Over, and Around)")}
# Remontées d'OSM absentes du jeu, une par une ; la raison est recalculée par le test.
# "bord" : une gare à moins de 95 m du bord de la carte, donc hors d'atteinte. "tapis" : tapis de moins de 20 m.
ABSENT_EDGE_M, SHORT_M = 95.0, 20.0
ABSENTES = {
    "la_bresse": {
        38073447: ("Schlucht", "bord"),
        205001708: ("Montabeu", "bord"),
    },
    "chamonix": {
        4821009: ("TPH Plan de l'Aiguille", "bord"),
        231454630: ("Ligne de service Aiguille du Midi 1", "bord"),
    },
    "val_thorens": {
        22463141: ("Roc 1", "bord"),
        30892133: ("Stade", "bord"),
        53513552: ("Preyerand", "bord"),
        141917124: ("Côte Brune", "bord"),
        844436979: ("Pointe de la Masse", "bord"),
        1222284606: ("Télécabine d'Orelle", "bord"),
    },
    "alpe_dhuez": {
        23256201: ("Le Villarais", "bord"),
        23424100: ("Louvets", "bord"),
        23424332: ("Fontfroide", "bord"),
        184501659: ("Vaujany-Alpette", "bord"),
        184653566: ("Langaret", "bord"),
        222119599: ("Clos Giraud", "bord"),
        799307375: ("Eau d'Olle Express", "bord"),
        1380345720: ("tapis sans nom", "tapis"),
    },
    "kitzbuehel": {
        30853972: ("Hochsaukaser", "bord"),
        30854221: ("3S Bahn", "bord"),
        156335491: ("Gaisberg", "bord"),
        331711776: ("Übungslift Aschau", "bord"),
    },
    "val_gardena": {
        28461144: ("Sasso Levante", "bord"),
        48443865: ("Furnes - Seceda", "bord"),
        172645946: ("Forcella del Sassolungo", "bord"),
        245618869: ("Parallel", "bord"),
        245618870: ("Puntea", "bord"),
        245618871: ("Cendevaves", "bord"),
    },
    "are": {
        32647615: ("B41 - Lokattsliften", "bord"),
        32647635: ("B42 - Vargenliften", "bord"),
    },
    "aspen": {
        99948700: ("Summit Express", "bord"),
    },
    "hakuba": {
        309728746: ("かも１", "bord"),
    },
    "yongpyong": {
        477491141: ("télésiège sans nom", "bord"),
        477491142: ("télésiège sans nom", "bord"),
        477491143: ("télésiège sans nom", "bord"),
    },
    "cardrona": {
        966063734: ("Kindy Conveyor", "tapis"),
    },
}
# Points hauts ou bas éloignés du chiffre publié, un par un : (altitude du jeu, raison, source).
ECARTS = {
    ("val_thorens", "bottom_m"): (1722, "télécabine Croisette, aux Menuires : la carte déborde sur ce domaine voisin, plus bas que Val Thorens",
        "https://www.openstreetmap.org/way/29419493"),
    ("kitzbuehel", "top_m"): (1968, "Steinbergkogel, 1 969 m ; la remontée la plus haute du domaine, Zweitausender, est hors de la carte",
        "https://www.lift-world.info/de/lifts/place/kitzbuehel/index.htm"),
    ("kitzbuehel", "bottom_m"): (775, "tapis Mini Streif, en ville ; Hahnenkammbahn part à 770 m, le chiffre publié est arrondi à 800 m",
        "https://valpino.com/de/resort/kitzski/runs"),
    ("val_gardena", "bottom_m"): (1389, "télésiège Santa Cristina - Monte Pana, 1 390 m ; Ortisei, à 1 236 m, est hors de la carte",
        "https://valpino.com/resort/val-gardena/runs"),
    ("wengen", "bottom_m"): (847, "funiculaire souterrain sans nom, réservé à des clients, compté par OSM ; la plus basse remontée de ski est à 937 m",
        "https://www.openstreetmap.org/way/232936352"),
    ("grand_tourmalet", "top_m"): (2844, "téléphérique du Pic du Midi (sommet 2 877 m), sans piste sécurisée : hors du chiffre publié de 2 500 m",
        "https://www.skiresort.fr/domaine-skiable/grand-tourmalet-pic-du-midi-la-mongie-bareges/"),
    ("grand_tourmalet", "bottom_m"): (1459, "Tournaboup, 1 450 m sur le plan ; 1 250 m est l'altitude du village de Barèges",
        "https://www.valleesdegavarnie.com/wp-content/uploads/2023/12/plan-pistes-grand-tourmalet.pdf"),
    ("shymbulak", "bottom_m"): (1623, "télécabine d'accès depuis Medeo, 1 626 m ; 2 260 m est la base de la station",
        "https://charyn.kz/eng/where-to-go/almaty-cable-cars/"),
}
TREES_PER_HA = 100  # au moins, dans la forêt cartographiée sous la limite des arbres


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


def test_heights_match_the_source(doc, witness, water):
    st, h = load_station(doc["id"]), heights(doc)
    q = np.array(witness["sur_piste"])
    err = np.abs(sample(h, st, q[:, 0], q[:, 1]) - q[:, 2])
    assert np.percentile(err, 95) < 0.1 and err.max() < 1.5, "profil en long déplacé"
    felt = np.abs(smooth_ground(h, st, q[:, 0], q[:, 1]) - q[:, 2])
    assert np.percentile(felt, 95) < 1.0, "sol joué trop loin du relief"
    q = np.array(witness["partout"])
    err = np.abs(sample(h, st, q[:, 0], q[:, 1]) - q[:, 2])
    # Le fond des lacs est creusé exprès de 0,5 m sous la glace : il est jugé à part.
    lakes = shapely.union_all([shapely.make_valid(Polygon(l["rings"][0], l["rings"][1:])) for l in water["lakes"]])
    wet = shapely.intersects_xy(lakes, q[:, 0], q[:, 1])
    assert np.percentile(err[~wet], 95) < 0.3 and np.median(err[~wet]) < 0.02
    assert not wet.any() or np.median(err[wet]) < 0.6, "fond de lac trop profond"


def test_every_osm_run_is_there_and_not_moved(doc, witness):
    owner = {i: piste_shape(p) for p in doc["pistes"] for i in p["osm"]}
    for i, pts in witness["pistes"].items():
        assert int(i) in owner, f"piste OSM {i} absente"
        assert max(owner[int(i)].distance(Point(p)) for p in pts) < TRACE_M, f"piste OSM {i} déplacée"


def test_every_osm_lift_is_there_and_not_moved(doc, witness):
    owner = {i: lift_shape(l) for l in doc["lifts"] for i in l["osm_ids"]}
    listed = ABSENTES.get(doc["id"], {})
    assert not [i for i in listed if i in owner or str(i) not in witness["remontees"]], "liste des absentes périmée"
    half = np.array(doc["size"]) / 2
    for i, pts in witness["remontees"].items():
        if int(i) in listed:
            name, why = listed[int(i)]
            ends = np.array([pts[0], pts[-1]])
            true = (half - np.abs(ends)).min() < ABSENT_EDGE_M if why == "bord" else why == "tapis" and LineString(pts).length < SHORT_M
            assert true, f"{name} ({i}) : « {why} » n'est pas vrai"
            continue
        assert int(i) in owner, f"remontée OSM {i} absente"
        assert max(owner[int(i)].distance(Point(p)) for p in pts) < (6.5 if i in TWO_TRACKS else 3), f"remontée OSM {i} déplacée"


def reached(doc, tops):
    """Pistes que l'on peut prendre depuis ces gares hautes, directement ou en passant d'une piste à l'autre."""
    lines = [piste_shape(p) for p in doc["pistes"]]
    upper = [substring(LineString(p["lines"][0]), 0, 0.75, normalized=True) for p in doc["pistes"]]
    todo = [i for i, u in enumerate(upper) if any(u.distance(Point(t)) < 150 for t in tops)]
    seen = set(todo)
    while todo:
        line = lines[todo.pop()]
        new = [i for i, u in enumerate(upper) if i not in seen and u.distance(line) < 40]
        seen.update(new)
        todo += new
    return seen


def test_no_playable_run_loses_its_only_lift(doc, witness):
    st, h = load_station(doc["id"]), heights(doc)
    tops = [(l["points"][-1][0], l["points"][-1][2]) for l in doc["lifts"]]
    gone = []
    for i in ABSENTES.get(doc["id"], {}):
        ends = np.array([witness["remontees"][str(i)][k] for k in (0, -1)])
        gone.append(tuple(ends[np.argmax(sample(h, st, ends[:, 0], ends[:, 1]))]))
    lost = reached(doc, tops + gone) - reached(doc, tops)
    assert not [doc["pistes"][i]["name"] for i in lost if doc["pistes"][i]["tracked"]]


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
    partial = load_station(doc["id"]).raw.get("partial", False)  # la carte ne couvre que le cœur d'un domaine plus grand
    assert len(rows) >= (2 if partial else 4)
    bad = {(doc["id"], r["key"]): r["value"] for r in rows if r["alert"] and r["key"] in ("top_m", "bottom_m")}
    assert set(bad) == {k for k in ECARTS if k[0] == doc["id"]}, "point haut ou bas à regarder, ou liste périmée"
    for key, value in bad.items():
        seen, why, source = ECARTS[key]
        assert abs(value - seen) < 2 and why and source.startswith("https://"), key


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

def test_thirty_stations():
    assert len(IDS) == 30
    assert len({load_station(i).raw["order"] for i in IDS}) == 30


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
        places.append(d[start:end, :2].astype(float) + np.array([bx, bz]) * head["block"] - np.array(doc["size"]) / 2)
    assert (d[end:] == 0).all(), "bourrage de fin de texture"
    return head, np.vstack(places) if places else np.empty((0, 2))


def mapped_forest_ha(doc):
    """Hectares de forêt cartographiée (canal 1 de surface.bin) sous la limite des arbres de la station."""
    shape = doc["rows"], doc["cols"]
    wood = np.frombuffer(raw(doc, "surface.bin"), np.uint8).reshape(*shape, 4)[..., 1] > 127
    return (wood & (heights(doc) < doc["treeline_m"])).sum() * load_station(doc["id"]).cell ** 2 / 1e4


def test_forest_leaves_everything_open(doc):
    head, p = forest(doc)
    assert head["source"] == fingerprint(OUTPUT / doc["id"], doc), "relancer python -m pipeline.nature"
    assert len(p) >= TREES_PER_HA * mapped_forest_ha(doc)
    if not len(p):
        return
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
    played = (OUTPUT.parent / "objectifs.json").read_text(encoding="utf-8") + json.dumps(doc["slaloms"], ensure_ascii=False)
    tracked = {p["name"] for p in doc["pistes"] if p["tracked"]}
    for p in doc["pistes"]:
        if not p["tracked"]:  # dessinée seulement : ni objectif, ni épreuve
            assert not p["name"] or p["name"] in tracked or f'{p["name"]}"' not in played, f"{p['name']} sert dans une épreuve"
            continue
        room = min(float((half - np.abs(np.array(l))).min()) for l in p["lines"])
        assert room > EDGE_M or room < 5, f"{p['name']} finit trop près du bord"  # moins de 5 m : coupée par la carte


def test_start_and_slaloms_use_tracked_runs(doc):
    lines = [piste_shape(p) for p in doc["pistes"] if p["tracked"]]
    for x, z, *_ in [doc["spawn"], *(s["start"] for s in doc["slaloms"])]:
        assert min(l.distance(Point(x, z)) for l in lines) < 30
    code = (OUTPUT.parents[1] / "activities" / "activities.gd").read_text(encoding="utf-8")
    assert "if not r.tracked:\n\t\t\tcontinue" in code.replace("\r\n", "\n"), "les épreuves ignorent les pistes non suivies"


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
