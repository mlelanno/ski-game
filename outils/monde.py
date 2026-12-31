"""Fabrique la carte du monde du menu : game/data/monde/ (une dizaine de Mo en tout).

Relief : ETOPO 2022 (NOAA, domaine public), 60 secondes d'arc pour le monde, 15 pour les massifs des stations.
Côtes, lacs, fleuves, glaciers, frontières, noms : Natural Earth 1:10 000 000 (domaine public).
Tout est peint ici, à la gouache du jeu, en projection de Mercator : les formes d'un massif restent justes.
Trois finesses : le monde, des régions autour des stations, puis un massif par groupe de stations.
Massifs et régions suivent stations/*.json : relancer après chaque ajout (tests/test_monde.py le vérifie).
    python outils/monde.py            (demande pyshp ; télécharge ce qui manque dans D:/OpenSkiTour/cache-donnees/monde)
"""
import io
import json
import math
import urllib.request
from pathlib import Path

import numpy as np
import rasterio
import shapefile
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates, uniform_filter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "data" / "monde"
CACHE = Path("D:/OpenSkiTour/cache-donnees/monde")
NE = "https://naturalearth.s3.amazonaws.com/%s/%s.zip"
ETOPO = "https://www.ngdc.noaa.gov/mgg/global/relief/ETOPO2022/data/%ds/%ds_surface_elev_gtif/ETOPO_2022_v1_%ds_%s_surface.tif"
MONDE = (-180.0, -62.0, 180.0, 83.0)      # couvre l'écran du menu sans bord vide
LARGE = 5120
rng = np.random.default_rng(1936)


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)


NEIGE, DEMI, OMBRE, FOND, PAPIER, ENCRE = map(rgb, ("fff8ea", "d3def3", "7f97d8", "46589f", "f4f1ea", "1c2547"))
PLAINE, PLAINE_OMBRE = rgb("e6e1d6"), rgb("bfc0cd")
MER, LARGE_MER, FLEUVE = rgb("b4c8ec"), rgb("8ca5dc"), rgb("3f86b8")


def merc(lat):
    return np.log(np.tan(np.pi / 4 + np.radians(lat) / 2))


def cherche(url, nom):
    f = CACHE / nom
    if not f.exists():
        print("  télécharge", nom, flush=True)
        CACHE.mkdir(parents=True, exist_ok=True)
        tmp = f.with_suffix(".part")
        urllib.request.urlretrieve(url, tmp)
        tmp.rename(f)
    return f


def couche(theme, nom):
    return shapefile.Reader(str(cherche(NE % (theme, nom), nom + ".zip")), encoding="utf-8")


def pas(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Vue:
    """Cadre en longitude et latitude, peint sur w pixels de large."""

    def __init__(self, b, w):
        self.b, self.w = b, w
        self.k = w / math.radians(b[2] - b[0])
        self.haut = merc(b[3])
        self.h = int(round((self.haut - merc(b[1])) * self.k))
        self.lon = b[0] + (np.arange(w) + 0.5) / w * (b[2] - b[0])
        y = self.haut - (np.arange(self.h) + 0.5) / self.k
        self.lat = np.degrees(2 * np.arctan(np.exp(y)) - np.pi / 2)
        self.metres = 6371000.0 / self.k * np.cos(np.radians(self.lat))      # par pixel, ligne par ligne

    def points(self, pts, gros=1):
        p = np.asarray(pts, float)[:, :2]
        return np.column_stack([np.radians(p[:, 0] - self.b[0]) * self.k,
                                (self.haut - merc(np.clip(p[:, 1], -85, 85))) * self.k]) * gros

    def voit(self, bb):
        return bb[0] < self.b[2] and bb[2] > self.b[0] and bb[1] < self.b[3] and bb[3] > self.b[1]

    def bouts(self, s, gros):
        q = self.points(s.points, gros)
        i = list(s.parts) + [len(q)]
        return [q[a:b] for a, b in zip(i[:-1], i[1:])]

    def reduit(self, m):
        return np.asarray(m.resize((self.w, self.h), Image.BOX), np.float32) / 255

    def masque(self, r, gros=3):
        m = Image.new("L", (self.w * gros, self.h * gros), 0)
        d = ImageDraw.Draw(m)
        for s in r.iterShapes():
            if not s.points or not self.voit(s.bbox):
                continue
            trous = []
            for e in self.bouts(s, gros):
                if len(e) < 3:
                    continue
                # Shapefile : anneau extérieur dans le sens des aiguilles d'une montre.
                x, y = e[:, 0], e[:, 1]
                if np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)) >= 0:
                    d.polygon(list(map(tuple, e)), fill=255)
                else:
                    trous.append(e)
            for e in trous:
                d.polygon(list(map(tuple, e)), fill=0)
        return self.reduit(m)

    def traits(self, r, epais, garde=None, gros=3):
        m = Image.new("L", (self.w * gros, self.h * gros), 0)
        d = ImageDraw.Draw(m)
        for sr in r.iterShapeRecords():
            s = sr.shape
            if s.points and self.voit(s.bbox) and (garde is None or garde(sr.record)):
                for e in self.bouts(s, gros):
                    d.line(list(map(tuple, e)), fill=255, width=max(1, round(epais * gros)), joint="curve")
        return self.reduit(m)


def relief(v, fin):
    """Altitudes en mètres, moyennées à la taille du pixel."""
    if not fin:
        with rasterio.open(cherche(ETOPO % (60, 60, 60, "N90W180"), "ETOPO_2022_v1_60s_N90W180_surface.tif")) as d:
            return lit(d.read(1).astype(np.float32), -180.0, 90.0, 60, v)
    x0, x1 = math.floor(v.b[0] / 15) * 15, math.ceil(v.b[2] / 15) * 15
    y0, y1 = math.floor(v.b[1] / 15) * 15, math.ceil(v.b[3] / 15) * 15
    z = np.zeros(((y1 - y0) * 240, (x1 - x0) * 240), np.float32)
    for x in range(x0, x1, 15):
        for y in range(y0 + 15, y1 + 1, 15):
            nom = "%s%02d%s%03d" % ("N" if y >= 0 else "S", abs(y), "E" if x >= 0 else "W", abs(x))
            with rasterio.open(cherche(ETOPO % (15, 15, 15, nom), "ETOPO_15s_%s.tif" % nom)) as d:
                i, j = (y1 - y) * 240, (x - x0) * 240
                z[i:i + 3600, j:j + 3600] = d.read(1)
    return lit(z, x0, y1, 240, v)


def lit(z, ouest, nord, par_degre, v):
    n = max(1, round(par_degre * (v.b[2] - v.b[0]) / v.w))
    if n > 1:
        z = uniform_filter(z, n)
    y, x = (nord - v.lat) * par_degre - 0.5, (v.lon - ouest) * par_degre - 0.5
    yy, xx = np.meshgrid(y, x, indexing="ij")
    return map_coordinates(z, [yy, xx], order=1, mode="nearest").astype(np.float32)


def bruit(v, large, haut):
    a = gaussian_filter(rng.standard_normal((v.h, v.w)).astype(np.float32), (haut, large))
    return a / a.std()


def peint(v, g, fin=False):
    z = relief(v, fin)
    terre = v.masque(couche("10m_physical", "ne_10m_land"))
    lacs = v.masque(couche("10m_physical", "ne_10m_lakes"))
    glace = v.masque(couche("10m_physical", "ne_10m_glaciated_areas"))
    px = v.metres[:, None]
    sol = np.maximum(z, 0)
    force = 0.15 * np.sqrt(np.median(v.metres))           # plus on voit large, plus on force le relief
    dy, dx = np.gradient(gaussian_filter(sol, 0.6))
    dx, dy = dx / px * force, dy / px * force
    # Lumière du nord-ouest, à 45° : la convention des cartes de relief.
    t = (1 + dx * 0.707 + dy * 0.707) / np.sqrt(1 + dx * dx + dy * dy) - 1
    poil = 0.6 * bruit(v, 5 * g, 1.2 * g) + 0.4 * bruit(v, 1.6 * g, 1.6 * g)
    nuage = bruit(v, 60 * g, 30 * g)
    t = t + poil * 0.018
    haut = pas(250, 1500, sol + poil * 60)[..., None]
    lum, omb, fond = (pas(a, b, s)[..., None] for a, b, s in ((0.03, 0.13, t), (0.05, 0.14, -t), (0.26, 0.42, -t)))
    clair = PLAINE + (DEMI * 0.35 + NEIGE * 0.65 - PLAINE) * haut
    c = clair + (NEIGE - clair) * lum
    c = c + (PLAINE_OMBRE + (OMBRE - PLAINE_OMBRE) * haut - c) * omb * 0.92
    c = c + (FOND - c) * fond * haut * 0.85
    gl = (glace * (0.65 + 0.1 * poil)).clip(0, 1)[..., None] * (1 - omb * 0.8)
    c = c + (rgb("e4ecfb") - c) * gl
    c *= 1 + (poil * 0.010 + nuage * 0.012)[..., None]
    # Mer : aplats du large à la côte, filets clairs le long du rivage.
    prof = pas(-150, -4200, z + poil * 260)[..., None]
    m = MER + (LARGE_MER - MER) * prof
    loin = distance_transform_edt(terre < 0.5)
    for k, a in ((2.6, 0.55), (6.0, 0.34), (10.5, 0.18)):
        m = m + (PAPIER - m) * (np.clip(1.1 * g - np.abs(loin - k * g), 0, 1) * a)[..., None]
    m *= 1 + (poil * 0.012 + nuage * 0.018)[..., None]
    c = m + (c - m) * terre[..., None]
    c = c + (MER * 0.94 - c) * (lacs * terre)[..., None]
    rang = 9 if fin else 3
    fl = v.traits(couche("10m_physical", "ne_10m_rivers_lake_centerlines"), 1.0 * g, lambda r: r["scalerank"] <= rang)
    c = c + (FLEUVE - c) * (fl * terre * (1 - lacs) * 0.6)[..., None]
    fr = v.traits(couche("10m_cultural", "ne_10m_admin_0_boundary_lines_land"), 1.3 * g)
    c = c + (ENCRE - c) * (fr * (1 - lacs) * 0.34)[..., None]
    bord = v.traits(couche("10m_physical", "ne_10m_land"), 1.0 * g) + 0.6 * v.traits(couche("10m_physical", "ne_10m_lakes"), 0.8 * g)
    c = c + (ENCRE - c) * (bord.clip(0, 1) * 0.72)[..., None]
    return c.clip(0, 255).astype(np.uint8)


def stations():
    pts = set()
    for f in sorted((ROOT / "stations").glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        if "bbox" in d:
            pts.add(((d["bbox"][1] + d["bbox"][3]) / 2, (d["bbox"][0] + d["bbox"][2]) / 2))
    return pts


def regions():
    """Un grand cadre par coin du monde : le fond quand on s'approche sans être encore sur un massif."""
    europe = [-14.0, 33.0, 50.0, 66.0]
    groupes = []
    for p in sorted(stations()):
        if europe[0] + 3 < p[0] < europe[2] - 3 and europe[1] + 2 < p[1] < europe[3] - 2:
            continue
        for g in groupes:
            if p[0] - min(q[0] for q in g) < 26 and max(abs(p[1] - q[1]) for q in g) < 14:
                g.append(p)
                break
        else:
            groupes.append([p])
    return [europe] + [cadre(g, 15.0, 10.0) for g in groupes]


def cadre(g, mx, my):
    mx /= math.cos(math.radians(sum(q[1] for q in g) / len(g)))
    return [max(-180.0, min(q[0] for q in g) - mx), max(MONDE[1], min(q[1] for q in g) - my),
            min(180.0, max(q[0] for q in g) + mx), min(MONDE[3], max(q[1] for q in g) + my)]


def massifs():
    """Un cadre par groupe de stations proches, avec de la marge autour."""
    pts = stations()
    # Les Alpes, les plus denses, ont un cadre fixe qui montre tout l'arc.
    alpes = [4.5, 43.4, 17.0, 48.6]
    cadres = [alpes]
    groupes = []
    for p in sorted(pts):
        if alpes[0] + 1 < p[0] < alpes[2] - 1 and alpes[1] + 0.7 < p[1] < alpes[3] - 0.4:
            continue
        for g in groupes:
            b = g + [p]
            if max(q[0] for q in b) - min(q[0] for q in b) < 7 and max(q[1] for q in b) - min(q[1] for q in b) < 5:
                g.append(p)
                break
        else:
            groupes.append([p])
    return cadres + [cadre(g, 3.1, 2.1) for g in groupes]


def noms():
    out = {"pays": [], "massifs": []}
    for r in couche("10m_cultural", "ne_10m_admin_0_countries").iterRecords():
        if r["LABEL_Y"] > MONDE[1]:
            out["pays"].append([r["NAME_FR"], round(r["LABEL_X"], 2), round(r["LABEL_Y"], 2), r["MIN_LABEL"]])
    for sr in couche("10m_physical", "ne_10m_geography_regions_polys").iterShapeRecords():
        r = {k.upper(): v for k, v in sr.record.as_dict().items()}
        if r["FEATURECLA"] == "Range/mtn" and r["SCALERANK"] <= 5 and r.get("NAME_FR"):
            p = np.array(sr.shape.points)
            c = (p.min(0) + p.max(0)) / 2
            out["massifs"].append([r["NAME_FR"], round(float(c[0]), 2), round(float(c[1]), 2), int(r["SCALERANK"])])
    return out


def range_image(c, nom, qualite, plume=0):
    im = Image.fromarray(c)
    if plume:                                   # bords fondus dans la carte du monde
        h, w = c.shape[:2]
        y, x = np.mgrid[0:h, 0:w]
        d = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y))
        im.putalpha(Image.fromarray((pas(0, plume, d) * 255).astype(np.uint8)))
    b = io.BytesIO()
    im.save(b, "WEBP", quality=qualite, method=6)
    (OUT / nom).write_bytes(b.getvalue())
    print("  %s %dx%d %.2f Mo" % (nom, c.shape[1], c.shape[0], len(b.getvalue()) / 1e6), flush=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for f in [*OUT.glob("monde.bin"), *OUT.glob("massif_*.bin"), *OUT.glob("region_*.bin")]:
        f.unlink()
    carte = {"monde": {"fichier": "monde.bin", "cadre": MONDE, "large": LARGE}, "regions": [], "massifs": []}
    range_image(peint(Vue(MONDE, LARGE), 1.0), "monde.bin", 78)
    # Pixels par degré : les régions suivent la finesse du relief à 60 secondes, les massifs celle à 15.
    for genre, cadres, finesse in (("region", regions(), 64), ("massif", massifs(), 200)):
        for i, b in enumerate(cadres):
            b = [round(q, 2) for q in b]
            nom = "%s_%02d.bin" % (genre, i)
            w = min(4096, round((b[2] - b[0]) * finesse))
            range_image(peint(Vue(b, w), 1.25, genre == "massif"), nom, 74, 120)
            carte[genre + "s"].append({"fichier": nom, "cadre": b, "large": w})
    carte["noms"] = noms()
    (OUT / "carte.json").write_text(json.dumps(carte, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print("total %.2f Mo" % (sum(f.stat().st_size for f in OUT.iterdir()) / 1e6))
