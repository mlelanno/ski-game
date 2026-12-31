"""Routes, parkings, lampadaires, arrêts, cheminements et pistes éclairées -> game/data/stations/*/routes.bin.

    python -m pipeline.routes [station ...]
    python -m pipeline.routes --arbres [station ...]   ne refait que la liste des arbres écartés, sans réseau

Source : OpenStreetMap (ODbL). Une route fermée l'hiver n'est pas gardée : elle est sous la neige, parfois sous une
piste. Les chaussées sont coupées à leurs carrefours pour former un graphe que les voitures suivent.
À relancer après pipeline.nature : la liste des arbres écartés dépend de nature.bin.
"""
from __future__ import annotations

import json
import math
import re
import sys

import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

from .config import OUTPUT, STATIONS, Station, load_station
from .formats import ecrire_json, lire_arbres, lire_json
from .osm import fetch

LARGEUR = {"motorway": 11.0, "trunk": 8.0, "primary": 7.0, "secondary": 6.4, "tertiary": 5.8, "unclassified": 5.0,
           "residential": 5.0, "living_street": 4.6, "service": 3.8, "pedestrian": 4.5}
VITESSE = {"motorway": 90, "trunk": 70, "primary": 60, "secondary": 50, "tertiary": 45, "unclassified": 35,
           "residential": 25, "living_street": 15, "service": 15, "pedestrian": 10}
A_PIED = {"footway", "path", "steps", "pedestrian"}
HIVER = re.compile(r"no\s*@\s*\(?\s*(nov|dec|week 4)", re.I)
PRIVE = {"no", "private", "military"}
PAS = 6.0

# Pistes éclairées, heures d'ouverture du soir (None : la lumière sert au damage, la piste est fermée) et source.
# Zermatt : aucun projecteur, seulement des descentes accompagnées à la frontale (zermatt.swiss, « Pistenzauber bei
# Nacht »). Jackson Hole : pas de ski nocturne (snowpak.com/wyoming/jackson-hole) ; c'est Snow King, en ville, qui éclaire.
SOIR = {
    "niseko": {"pistes": ["Family", "Kogen", "Boyo", "Alpen", "Kokutai", "Super", "Furiko", "Holiday", "Center", "Juicy Fruit", "Colly's Folly"],
               "ski": [16.0, 19.0], "source": "https://www.niseko.ne.jp/en/map/grand-hirafu/"},
    "poiana_brasov": {"pistes": ["Bradul"], "ski": [18.0, 21.0], "source": "https://www.schipoianabrasov.ro/"},
    "markstein": {"pistes": ["La Fédérale", "Stade de slalom"], "ski": [18.0, 22.0],
                  "source": "https://visitgrandest.fr/activites/ski-markstein/"},
    "tignes_val_disere": {"pistes": ["Bollin", "Dahu", "Chemin vers le Lavachet"], "ski": None, "source": "OpenStreetMap, lit=yes"},
}


def ferme_l_hiver(t: dict) -> bool:
    if any(HIVER.search(v) for k, v in t.items() if k.endswith(":conditional")):
        return True
    return t.get("winter_road") == "no" or t.get("seasonal", "yes") not in ("yes", "no", "winter")


def lisse(pts: np.ndarray, pas: float = PAS) -> np.ndarray:
    """Rééchantillonne une ligne et adoucit ses angles sans déplacer ses bouts."""
    l = LineString(pts)
    n = max(round(l.length / pas), 1)
    q = np.array([l.interpolate(i / n, normalized=True).coords[0][:2] for i in range(n + 1)])
    for _ in range(2):
        if len(q) > 2:
            q[1:-1] = q[1:-1] * 0.5 + (q[:-2] + q[2:]) * 0.25
    return q


def arrondi(p) -> list:
    return [round(float(p[0]), 1), round(float(p[1]), 1)]


def cote(q: np.ndarray, i: int) -> np.ndarray:
    """Vecteur unitaire vers la droite de la marche (x est, z sud)."""
    d = q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)]
    d = d / max(np.hypot(*d), 1e-6)
    return np.array((-d[1], d[0]))


class Voisins:
    def __init__(self, formes: list) -> None:
        self.formes = formes
        self.arbre = STRtree(formes)

    def touche(self, g, sauf=()) -> bool:
        return any(i not in sauf and self.formes[i].intersects(g) for i in self.arbre.query(g))

    def reste(self, l):
        pres = [self.formes[i] for i in self.arbre.query(l)]
        return l.difference(unary_union(pres)) if pres else l


def places(p: Polygon, gene: list[Voisins], r: np.random.Generator) -> list:
    """Rangs de places de 2,6 x 5 m, avec une allée de 6 m entre deux doubles rangs."""
    c = p.minimum_rotated_rectangle
    if c.geom_type != "Polygon":
        return []
    k = np.array(c.exterior.coords)
    a, b = k[1] - k[0], k[2] - k[1]
    long = a if np.hypot(*a) > np.hypot(*b) else b
    ang = math.degrees(math.atan2(long[1], long[0]))
    o = p.centroid
    q = affinity.rotate(p, -ang, origin=o).buffer(-0.4)
    if q.is_empty:
        return []
    x0, z0, x1, z1 = q.bounds
    out = []
    z, rang = z0, 0
    while z + 5.0 <= z1 + 0.01:
        x = x0
        while x + 2.6 <= x1:
            s = box(x + 0.1, z, x + 2.5, z + 5.0)
            if q.contains(s) and r.random() < 0.72:
                m = affinity.rotate(Point(x + 1.3, z + 2.5), ang, origin=o)
                vrai = affinity.rotate(s, ang, origin=o)
                if not any(g.touche(vrai) for g in gene):
                    out.append([*arrondi((m.x, m.y)), round(math.radians(ang + (90 if rang % 2 == 0 else -90)), 3)])
            x += 2.6
        z += 11.0 if rang % 2 == 0 else 5.0      # allée, puis dos à dos
        rang += 1
    return out


def itineraires(doc: dict) -> list:
    """Liaisons du jeu : un passage de 9 m sans arbre."""
    return [LineString(l["line"]).buffer(4.5) for l in doc.get("liaisons", [])]


def ecarter(st, vides: list) -> tuple[int, list]:
    """Nombre d'arbres de la station, et [numéro, x, z] de ceux qu'on pousse à la place libre la plus proche (au mètre, dans leur bloc de 256 m)."""
    nature = json.loads((OUTPUT / st.id / "nature.json").read_text(encoding="utf-8"))
    brut = lire_arbres(OUTPUT / st.id)
    taille = json.loads((OUTPUT / st.id / "station.json").read_text(encoding="utf-8"))["size"]    # celle du jeu, pas st.size_x : jusqu'à 5 m d'écart
    base = np.zeros((len(brut), 2))
    for bx, bz, d, n in nature["blocks"]:
        base[d:d + n] = (bx * 256.0 - taille[0] / 2, bz * 256.0 - taille[1] / 2)
    if not vides:
        return len(brut), []
    pieds = base + brut[:, :2]
    arbre = STRtree(vides)
    pris = np.unique(arbre.query(shapely.points(pieds), predicate="intersects")[0])
    r = np.arange(-120, 121)
    pas = np.array([(x, z) for x in r for z in r])
    pas = pas[np.argsort(np.hypot(*pas.T), kind="stable")]
    ecartes = []
    for i in pris:
        for lot in (pas[:250], pas[250:2500], pas[2500:]):  # presque toujours tout près
            q = brut[i, :2].astype(int) + lot
            q = q[((q >= 0) & (q <= 255)).all(1)]
            libre = np.ones(len(q), bool)
            libre[arbre.query(shapely.points(base[i] + q), predicate="intersects")[0]] = False
            if libre.any():
                ecartes.append([int(i), *map(int, q[libre.argmax()])])
                break
    return len(brut), ecartes


def construire(st: Station) -> dict:
    doc = json.loads((OUTPUT / st.id / "station.json").read_text(encoding="utf-8"))
    r = np.random.default_rng(7)
    soir = SOIR.get(st.id)
    zones = Voisins([LineString(l).buffer(p.get("width_m", 20) * 0.35) for p in doc["pistes"] for l in p["lines"] if len(l) > 1])
    murs = Voisins([affinity.translate(affinity.rotate(box(-b[2] / 2, -b[3] / 2, b[2] / 2, b[3] / 2), math.degrees(b[4]), origin=(0, 0)), b[0], b[1])
                    for b in doc["buildings"]])
    lieux = np.array([[b[0], b[1]] for b in doc["buildings"]])
    cadre = box(-st.size_x / 2 + 20, -st.size_z / 2 + 20, st.size_x / 2 - 20, st.size_z / 2 - 20)
    village = lambda p, n=3, d=70.0: np.sort(np.hypot(*(lieux - p).T))[:n].max() < d

    elements = fetch(st, "routes")
    acces = st.raw.get("acces", {})      # chemins agricoles ouverts à la voiture : au pas, sans circulation
    for e in fetch(st, "acces") if acces else []:
        elements.append({**e, "tags": {"highway": "service", "width": str(acces["chemins"][str(e["id"])]), "maxspeed": "10"}})
    usage: dict[tuple, int] = {}
    voies, pietons, parkings, lampes, arrets = [], [], [], [], []
    for e in elements:
        t = e.get("tags", {})
        genre = t.get("highway", "")
        if e["type"] == "node":
            x, z = st.to_xz(e["lon"], e["lat"])
            if cadre.contains(Point(x, z)):
                if genre == "street_lamp":
                    lampes.append((float(x), float(z)))
                elif genre == "bus_stop":
                    arrets.append([*arrondi((x, z)), t.get("name", "")])
            continue
        geo = e.get("geometry")
        if not geo or ferme_l_hiver(t) or t.get("indoor") == "yes":
            continue
        x, z = st.to_xz(np.array([p["lon"] for p in geo]), np.array([p["lat"] for p in geo]))
        pts = np.stack([x, z], 1)
        if t.get("amenity") == "parking":
            if t.get("parking") in ("underground", "multi-storey", "street_side", "lane") or len(pts) < 4 or t.get("access") in ("no", "private"):
                continue
            p = Polygon(pts).buffer(0)
            if p.geom_type == "Polygon" and p.area > 120 and cadre.contains(p) and zones.reste(p).area > p.area * 0.85:
                parkings.append(p)
        elif t.get("area") == "yes":
            continue
        elif genre in LARGEUR and not (t.get("access") in PRIVE and genre != "service"):
            voies.append((t, genre, pts))
            for k, q in enumerate(pts):
                c = tuple(np.round(q, 1))
                usage[c] = usage.get(c, 0) + (2 if k in (0, len(pts) - 1) else 1)
        if genre in A_PIED and (genre != "path" or village(pts.mean(0), 3, 60)):
            pietons.append((t, pts))

    # ---- chaussées, coupées aux carrefours
    noeuds: dict[tuple, int] = {}
    troncons = []
    for t, genre, pts in voies:
        cles = [tuple(np.round(q, 1)) for q in pts]
        tunnel = t.get("tunnel") not in (None, "no") or t.get("covered") in ("yes", "arcade")
        pont = t.get("bridge") not in (None, "no")
        debut = 0
        for i in range(1, len(pts)):
            if i < len(pts) - 1 and usage[cles[i]] < 2:
                continue
            m = LineString(pts[debut:i + 1]).intersection(cadre)
            debut = i
            if not tunnel:
                m = murs.reste(m)
                if not pont:
                    m = zones.reste(m)
            for l in (m.geoms if hasattr(m, "geoms") else [m]):
                if l.geom_type != "LineString" or l.length < 4.0:
                    continue
                q = np.array(l.coords)[:, :2]
                large = LARGEUR[genre]
                if re.fullmatch(r"[\d.]+", str(t.get("width", ""))):
                    large = min(max(float(t["width"]), 2.8), 14.0)
                elif str(t.get("lanes", "")).isdigit() and int(t["lanes"]) >= 3:
                    large = int(t["lanes"]) * 3.1
                limite = str(t.get("maxspeed", ""))
                f = {"g": genre, "p": lisse(q), "w": round(large, 1), "v": min(int(limite), 90) if limite.isdigit() else VITESSE[genre]}
                for cle, bout in (("a", q[0]), ("b", q[-1])):
                    f[cle] = noeuds.setdefault(tuple(np.round(bout, 1)), len(noeuds))
                if tunnel:
                    f["t"] = 1
                if pont:
                    f["b_"] = 1
                if t.get("oneway") in ("yes", "1"):
                    f["u"] = 1
                if t.get("name") and genre != "service":
                    f["n"] = t["name"]
                troncons.append(f)
    degre = np.zeros(len(noeuds), int)
    for f in troncons:
        degre[f["a"]] += 1
        degre[f["b"]] += 1
    # Un bout de moins de 25 m sans suite : une entrée de garage.
    troncons = [f for f in troncons if len(f["p"]) > 4 or min(degre[f["a"]], degre[f["b"]]) > 1]
    lignes = [LineString(f["p"]) for f in troncons]
    chaussees = Voisins([l.buffer(f["w"] / 2) for l, f in zip(lignes, troncons)])

    # ---- cheminements des piétons
    chemins = []
    for t, pts in pietons:
        l = murs.reste(LineString(pts).intersection(cadre)) if len(pts) > 1 else None
        for m in ([] if l is None else l.geoms if hasattr(l, "geoms") else [l]):
            if m.geom_type == "LineString" and m.length > 14 and t.get("tunnel") in (None, "no"):
                q = lisse(np.array(m.coords)[:, :2], 5.0)
                if village(q[len(q) // 2]):
                    chemins.append(q)
    sentes = Voisins([LineString(q).buffer(1.6) for q in chemins])
    aires = Voisins([p.buffer(1.0) for p in parkings])

    # ---- bourrelets de neige : interrompus aux carrefours, passages, parkings et murs
    for k, f in enumerate(troncons):
        q, marque = f["p"], []
        for i in range(len(q)):
            c = cote(q, i)
            v = 0
            if not f.get("t") and f["g"] != "pedestrian":
                for bit, s in ((1, -1.0), (2, 1.0)):
                    p = Point(q[i] + c * s * (f["w"] / 2 + 0.7)).buffer(1.6)
                    if not (chaussees.touche(p, (k,)) or sentes.touche(p) or aires.touche(p) or murs.touche(p) or zones.touche(p)):
                        v |= bit
            marque.append(str(v))
        f["m"] = "".join(marque)

    # ---- voitures garées
    garees = [g for p in parkings for g in places(p, [chaussees, murs, zones], r)]
    garees += [[*arrondi(st.to_xz(lon, lat)), cap] for lat, lon, cap in acces.get("voitures", [])]

    # ---- lampadaires : ceux de la carte, puis un tous les 34 m dans les villages où elle n'en montre pas
    posees: list[np.ndarray] = []
    pose = []

    def lampe(p: np.ndarray, vers: np.ndarray) -> None:
        if murs.touche(Point(p).buffer(0.5)) or chaussees.touche(Point(p).buffer(0.25)) or zones.touche(Point(p)) or aires.touche(Point(p)):
            return
        if posees and np.hypot(*(np.array(posees) - p).T).min() < 22:
            return
        posees.append(p)
        pose.append([*arrondi(p), round(math.atan2(vers[1], vers[0]), 2)])

    arbre_routes = STRtree(lignes)
    vraies = np.array(lampes) if lampes else np.zeros((0, 2))
    for x, z in lampes:
        p = np.array((x, z))
        i = arbre_routes.nearest(Point(p)) if lignes else None
        d = np.array((1.0, 0.0))
        if i is not None:
            pied = lignes[i].interpolate(lignes[i].project(Point(p)))
            d = np.array((pied.x, pied.y)) - p
            if 0.05 < np.hypot(*d) < troncons[i]["w"] / 2 + 0.6:
                p = np.array((pied.x, pied.y)) - d / np.hypot(*d) * (troncons[i]["w"] / 2 + 0.8)
        lampe(p, d)
    for q, w in [(f["p"], f["w"]) for f in troncons if not f.get("t") and f["g"] not in ("motorway", "trunk") and f["v"] > 10] + [(q, 1.6) for q in chemins]:
        for n, i in enumerate(range(1, len(q) - 1, 6)):
            s = 1.0 if n % 2 else -1.0
            c = cote(q, i) * s
            if village(q[i], 4, 60) and (len(vraies) == 0 or np.hypot(*(vraies - q[i]).T).min() > 60):
                lampe(q[i] + c * (w / 2 + 0.9), -c)

    # ---- projecteurs des pistes éclairées
    projecteurs = []
    for p in doc["pistes"]:
        if soir and p["name"] in soir["pistes"]:
            for l in p["lines"]:
                q = lisse(np.array(l, float)[:, :2], 21.0)
                for n in range(len(q)):
                    c = cote(q, n) * (1.0 if n % 2 else -1.0)
                    a = q[n] + c * (p.get("width_m", 20) / 2 + 3.0)
                    if not projecteurs or min(math.dist(a, x[:2]) for x in projecteurs) > 16:
                        projecteurs.append([*arrondi(a), round(math.atan2(-c[1], -c[0]), 2)])

    # ---- arbres plantés sur une chaussée ou un parking
    vides = [l.buffer(f["w"] / 2 + 2.0) for l, f in zip(lignes, troncons) if not f.get("t")] + [p.buffer(1.0) for p in parkings] + itineraires(doc)
    total, ecartes = ecarter(st, vides)

    for f in troncons:
        f["p"] = [arrondi(q) for q in f["p"]]
        if "b_" in f:
            f["pont"] = f.pop("b_")
    print(st.id, f"{len(troncons)} tronçons, {sum(l.length for l in lignes) / 1000:.1f} km, {len(garees)} voitures garées, {len(pose)} lampadaires, "
          f"{len(projecteurs)} projecteurs, {len(chemins)} chemins, {len(ecartes)} arbres écartés, {sum('pont' in f for f in troncons)} ponts")
    sortie = {"source": "OpenStreetMap, ODbL", "troncons": troncons, "chemins": [[arrondi(p) for p in q] for q in chemins],
              "aires": [[arrondi(p) for p in a.simplify(0.8).exterior.coords[:-1]] for a in parkings], "garees": garees,
              "lampes": pose, "arrets": arrets, "projecteurs": projecteurs, "arbres_total": total, "arbres": ecartes}
    if soir:
        sortie["soir"] = soir
    return sortie


def main() -> None:
    noms = [a for a in sys.argv[1:] if a != "--arbres"] or [p.stem for p in sorted(STATIONS.glob("*.json"))]
    for nom in noms:
        st = load_station(nom)
        fichier = OUTPUT / st.id / "routes.bin"
        if "--arbres" in sys.argv:
            if fichier.exists():
                doc = lire_json(fichier)
                vides = [LineString(f["p"]).buffer(f["w"] / 2 + 2.0) for f in doc["troncons"] if not f.get("t") and len(f["p"]) > 1]
                doc["arbres_total"], doc["arbres"] = ecarter(st, vides + [Polygon(a).buffer(1.0) for a in doc["aires"]] + itineraires(json.loads((OUTPUT / st.id / "station.json").read_text(encoding="utf-8"))))
                ecrire_json(fichier, doc)
                print(st.id, len(doc["arbres"]), "arbres écartés")
            continue
        ecrire_json(fichier, construire(st))


if __name__ == "__main__":
    main()
