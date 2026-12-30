"""Skieur, skis, bâton et snowboard, taillés par script.

blender --background --factory-startup --python outils/blender/skieur.py

Repère du jeu : x à droite, y en haut, -z devant. Chaque vêtement est une pièce à part (veste,
pantalon, chaussures, gants, tête, casque, masque, tour de cou, sac), attachée à des os sans
parenté : le jeu place chaque os lui-même. Une pièce se cache ou se remplace sans toucher aux autres.
UV.x = numéro de teinte (voir SLOTS), couleur de sommet = ombre peinte, alpha = neige.
UV2 et UV3 : position au repos, où le jeu pose coupes, trames et marques sans qu'elles bougent avec le corps.

Méthode : un vêtement est une surface P(u, v) avec ses plis ; coutures, poches, fermetures et
sangles sont posées dessus par `panneau` et `ruban`, elles suivent donc le tissu et ses os.
Sortent `skieur.glb` (joueur) et `skieur_leger.glb` (même squelette, pour les personnages lointains).
"""
import json
import math
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

CATALOGUE = Path(__file__).resolve().parents[2] / "game" / "data" / "materiel.json"
OUT = Path(__file__).resolve().parents[2] / "game" / "assets" / "models" / "skieur"
SLOTS = ["veste", "empiecement", "pantalon", "genou", "casque", "monture", "ecran", "peau",
         "chaussure", "gant", "ski", "decor", "metal", "sac", "foulard", "encre",
         "levres", "cheveux", "mousse", "boucle", "semelle", "fixation", "collier"]   # même ordre dans skier_model.gd
S = {n: i for i, n in enumerate(SLOTS)}
V = np.array
TAU = math.tau
Q = 1.0            # finesse du maillage ; la version légère la réduit

# Articulations au repos : les noms sont lus par skier_model.gd.
JOINTS = {"bassin": (0, .92, 0), "taille": (0, 1.02, 0), "buste": (0, 1.20, 0), "cou": (0, 1.42, .008), "tete": (0, 1.50, .006)}
for s, k in (("g", -1), ("d", 1)):
    JOINTS |= {f"epaule_{s}": (k * .186, 1.338, .005), f"coude_{s}": (k * .386, 1.123, .02), f"main_{s}": (k * .564, .943, .0),
               f"hanche_{s}": (k * .098, .90, 0), f"genou_{s}": (k * .112, .515, -.02), f"pied_{s}": (k * .118, .16, .02)}

HA, KN, PI_ = (V(JOINTS[n]) for n in ("hanche_d", "genou_d", "pied_d"))


# ------------------------------------------------------------------ outils

def lisse(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def cloche(x, c, l):
    return math.exp(-((x - c) / l) ** 2)


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def courbe(table):
    """Courbe douce par les points (x, a, b, ...)."""
    t = V(table, float)
    x, y = t[:, 0], t[:, 1:]
    m = np.gradient(y, x, axis=0)

    def f(q):
        q = min(max(q, x[0]), x[-1])
        i = min(max(int(np.searchsorted(x, q)) - 1, 0), len(x) - 2)
        h = x[i + 1] - x[i]
        s = (q - x[i]) / h
        return (2 * s ** 3 - 3 * s * s + 1) * y[i] + (s ** 3 - 2 * s * s + s) * h * m[i] + (3 * s * s - 2 * s ** 3) * y[i + 1] + (s ** 3 - s * s) * h * m[i + 1]
    return f


def tour(u, a, b, p=2.3):
    """Point d'une ellipse carrée : u = 0 devant (-z), 0,25 vers +x, 0,5 derrière."""
    s, c = math.sin(TAU * u), -math.cos(TAU * u)
    k = (abs(s) ** p + abs(c) ** p) ** (-1 / p)
    return a * k * s, b * k * c


def repere(direction, front=(0, 0, -1)):
    """Base dont y suit `direction` et -z regarde vers `front`."""
    y = unit(V(direction, float))
    z = -V(front, float)
    z = unit(z - y * z.dot(y))
    return np.stack([np.cross(y, z), y, z], 1)


def melange(*paires):
    w = {}
    for os, k in paires:
        if k > .01:
            w[os] = w.get(os, 0) + k
    t = sum(w.values())
    return {o: k / t for o, k in w.items()}


def entre(a, b, t):
    return melange((a, 1 - t), (b, t))


def pas(a, b, n):
    return list(np.linspace(a, b, max(int(round(n * Q)), 2) + 1))


class Surf:
    """Surface P(u, v) avec ses os ; `centre(v)` dit de quel côté est le dehors."""

    def __init__(self, p, w, centre):
        self.p, self.w, self.c = p, w, centre

    def n(self, u, v):
        e = 2e-3
        n = np.cross(self.p(u + e, v) - self.p(u - e, v), self.p(u, v + e) - self.p(u, v - e))
        return unit(n) * (1 if n.dot(self.p(u, v) - self.c(v)) > 0 else -1)

    def at(self, u, v, h=0.0):
        return self.p(u, v) + (self.n(u, v) * h if h else 0)


class Piece:
    """Sommets (point, os, ombre) et faces (indices, teinte, neige)."""

    def __init__(self):
        self.v, self.w, self.o, self.f = [], [], [], []

    def add(self, p, w, ombre=1.0):
        self.v.append(V(p, float))
        self.w.append(w)
        self.o.append(ombre)
        return len(self.v) - 1

    def _pose(self, faces, dehors=None):
        """Range les faces dans le bon sens : volume positif, ou normale vers `dehors`."""
        som = 0.0
        for idx, *_ in faces:
            a, b, c = (self.v[i] for i in idx[:3])
            n = np.cross(b - a, c - a)
            som += n.dot(a - faces_centre(self, faces)) if dehors is None else n.dot(dehors)
        for idx, slot, neige in faces:
            self.f.append((idx if som > 0 else idx[::-1], S[slot], neige))

    def nappe(self, surf, us, vs, slot, h=0.0, ombre=None, neige=.6, boucle=True, fonds=(None, None), relief=None):
        """Maille la surface. `fonds` : (profondeur, teinte) pour rentrer le bord vers l'intérieur."""
        ids = []
        for v in vs:
            ids.append([self.add(surf.at(u, v, h + (relief(u, v) if relief else 0)), surf.w(u, v), ombre(u, v) if ombre else 1.0) for u in us])
        n = len(us)
        faces = []
        for i in range(len(vs) - 1):
            for j in range(n if boucle else n - 1):
                k = (j + 1) % n
                s = slot((us[j] + (us[k] if k else us[j])) / 2, (vs[i] + vs[i + 1]) / 2) if callable(slot) else slot
                faces.append(([ids[i][j], ids[i][k], ids[i + 1][k], ids[i + 1][j]], s, neige))
        # le sens se lit sur une face du milieu
        i, j = (len(vs) - 1) // 2, n // 3
        a, b, c = (self.v[q] for q in faces[i * (n if boucle else n - 1) + j][0][:3])
        bon = np.cross(b - a, c - a).dot(surf.n(us[j], vs[i])) > 0
        for bout, fond in ((0, fonds[0]), (-1, fonds[1])):
            if not fond:
                continue
            prof, teinte = fond
            row, v = ids[bout], vs[bout]
            c = surf.c(v)
            dans = [self.add(self.v[q] + (c - self.v[q]) * prof, self.w[q], .45) for q in row]
            coeur = self.add(np.mean([self.v[q] for q in dans], 0) + (V(surf.c(vs[1 if bout == 0 else -2])) - c) * .8, surf.w(us[0], v), .35)
            for j in range(n):
                k = (j + 1) % n
                q = [row[k], row[j], dans[j], dans[k]] if bout == 0 else [row[j], row[k], dans[k], dans[j]]
                t = [dans[k], dans[j], coeur] if bout == 0 else [dans[j], dans[k], coeur]
                faces += [(q, teinte, 0), (t, teinte, 0)]
        for idx, s, ne in faces:
            self.f.append((idx if bon else idx[::-1], S[s], ne))
        return ids

    def panneau(self, surf, u0, u1, v0, v1, h, slot, nu=6, nv=6, rond=.35, biseau=.004, ombre=1.0, neige=.6, bord=None, penche=0.0):
        """Pièce cousue sur le tissu : coins arrondis, tranche biseautée. `penche` décale u avec v."""
        nu, nv = max(int(nu * Q), 1), max(int(nv * Q), 1)
        cu, cv, du, dv = (u0 + u1) / 2, (v0 + v1) / 2, (u1 - u0) / 2, (v1 - v0) / 2

        def uv(s, t, e=1.0):
            a, b = s * math.sqrt(1 - rond * t * t / 2), t * math.sqrt(1 - rond * s * s / 2)
            return cu + a * du * e + penche * b, cv + b * dv * e
        g = [[self.add(surf.at(*uv(-1 + 2 * i / nu, -1 + 2 * j / nv), h), surf.w(*uv(-1 + 2 * i / nu, -1 + 2 * j / nv)), ombre) for i in range(nu + 1)] for j in range(nv + 1)]
        faces = [([g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]], slot, neige) for j in range(nv) for i in range(nu)]
        tour_ = [(i, 0) for i in range(nu)] + [(nu, j) for j in range(nv)] + [(i, nv) for i in range(nu, 0, -1)] + [(0, j) for j in range(nv, 0, -1)]
        c = surf.at(cu, cv)
        bas = []
        for i, j in tour_:
            q = uv(-1 + 2 * i / nu, -1 + 2 * j / nv)
            p = surf.at(*q, -.0025)
            bas.append(self.add(p + unit(p - c) * biseau, surf.w(*q), ombre * .72))
        for a in range(len(tour_)):
            b = (a + 1) % len(tour_)
            (i, j), (i2, j2) = tour_[a], tour_[b]
            faces.append(([bas[a], bas[b], g[j2][i2], g[j][i]], bord or slot, neige * .5))
        a, b, c3 = (self.v[q] for q in faces[len(faces) // 4 if nu * nv > 1 else 0][0][:3])
        bon = np.cross(b - a, c3 - a).dot(surf.n(cu, cv)) > 0
        for idx, s, ne in faces:
            self.f.append((idx if bon else idx[::-1], S[s], ne))

    def ruban(self, surf, chemin, largeur, h, slot, ombre=1.0, neige=.4, pas_=.03, ferme=False, h0=-.002):
        """Bande qui suit la surface par les points (u, v) : couture, passepoil, fermeture, sangle."""
        if Q < .6 and largeur < .03:      # trop fin pour la version légère
            return
        pts = []
        c = [V(q, float) for q in chemin]
        for a, b in zip(c, c[1:]):
            n = max(int(np.linalg.norm(surf.p(*b) - surf.p(*a)) / pas_ * Q), 1)
            pts += [a + (b - a) * i / n for i in range(n)]
        if not ferme:
            pts.append(c[-1])
        P = [surf.p(*q) for q in pts]
        rangs = []
        for i, q in enumerate(pts):
            av, ap = (P[i - 1] if i or ferme else P[i]), (P[(i + 1) % len(P)] if i + 1 < len(P) or ferme else P[i])
            n = surf.n(*q)
            cote = unit(np.cross(n, ap - av)) * largeur / 2
            w = surf.w(*q)
            rangs.append([self.add(P[i] + cote * x + n * y, w, ombre * o) for x, y, o in ((-1, h0, .7), (-.72, h, 1), (.72, h, 1), (1, h0, .7))])
        faces = []
        for i in range(len(rangs) if ferme else len(rangs) - 1):
            r, t = rangs[i], rangs[(i + 1) % len(rangs)]
            for j in range(3):
                faces.append(([r[j], t[j], t[j + 1], r[j + 1]], slot, neige))
        a, b, c3 = (self.v[q] for q in faces[1][0][:3])
        bon = np.cross(b - a, c3 - a).dot(surf.n(*pts[0])) > 0
        for idx, s, ne in faces:
            self.f.append((idx if bon else idx[::-1], S[s], ne))

    def rangs(self, anneaux, w, slot, neige=.5, ombre=None, bouts=(True, True)):
        """Relie des anneaux de points en un volume fermé."""
        ids = [[self.add(p, w(i) if callable(w) else w, ombre(i) if ombre else 1.0) for p in r] for i, r in enumerate(anneaux)]
        n = len(ids[0])
        faces = []
        for i in range(len(ids) - 1):
            for j in range(n):
                k = (j + 1) % n
                faces.append(([ids[i][j], ids[i][k], ids[i + 1][k], ids[i + 1][j]], slot(i, j) if callable(slot) else slot, neige))
        for bout, row in ((0, ids[0]), (1, ids[-1])):
            if bouts[bout]:
                c = self.add(np.mean([self.v[q] for q in row], 0), self.w[row[0]], self.o[row[0]])
                s = slot(0 if bout == 0 else len(ids) - 2, 0) if callable(slot) else slot
                for j in range(n):
                    k = (j + 1) % n
                    faces.append(([row[k], row[j], c] if bout == 0 else [row[j], row[k], c], s, neige))
        self._pose(faces)

    def tube(self, pts, r, slot, w, n=6, neige=.3, ombre=None, plat=1.0, front=(0, .3, -1)):
        """Tuyau le long d'une ligne ; `r` et `w` peuvent varier par point, `plat` écrase la section."""
        if Q < .6 and np.max(r) < .0060:
            return
        pts = [V(p, float) for p in pts]
        an = []
        for i, p in enumerate(pts):
            b = repere(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)], front)
            ri = r if np.isscalar(r) else r[i]
            m = max(int(n * max(Q, .6)), 4)
            an.append([p + b @ V([math.cos(TAU * j / m) * ri, 0, math.sin(TAU * j / m) * ri * plat]) for j in range(m)])
        self.rangs(an, w, slot, neige, ombre)

    def bloc(self, centre, taille, slot, w, base=None, ch=.003, haut=(1, 1), neige=.4, ombre=1.0):
        """Pavé aux arêtes abattues ; `haut` resserre le dessus."""
        if Q < .6 and max(taille) < .056:
            return
        b = np.eye(3) if base is None else base
        h = V(taille, float) / 2
        ch = min(ch, h.min() * .8)

        def anneau(y, r, t):
            x, z = h[0] * t[0] - r, h[2] * t[1] - r
            return [V(centre, float) + b @ V([px, y, pz]) for px, pz in ((-x + ch, -z), (x - ch, -z), (x, -z + ch), (x, z - ch), (x - ch, z), (-x + ch, z), (-x, z - ch), (-x, -z + ch))]
        if Q < .6:
            self.rangs([[V(centre, float) + b @ V([sx * h[0] * t[0], y, sz * h[2] * t[1]]) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for y, t in ((-h[1], (1, 1)), (h[1], haut))], w, slot, neige)
            return
        self.rangs([anneau(-h[1], ch, (1, 1)), anneau(-h[1] + ch, 0, (1, 1)), anneau(h[1] - ch, 0, haut), anneau(h[1], ch, haut)], w, slot, neige, lambda i: ombre * (.8, .92, 1.0, 1.06)[i])

    def double(self):
        """Ajoute l'autre côté du corps, en miroir."""
        n = len(self.v)
        autre = lambda o: o[:-1] + ("g" if o[-1] == "d" else "d") if o[-2:] in ("_g", "_d") else o
        self.v += [V([-q[0], q[1], q[2]]) for q in self.v]
        self.w += [{autre(o): k for o, k in w.items()} for w in self.w]
        self.o += list(self.o)
        self.f += [([i + n for i in idx[::-1]], s, ne) for idx, s, ne in self.f]
        return self


def faces_centre(p, faces):
    return p.v[faces[0][0][0]]


# ------------------------------------------------------------------ veste

TORSE = courbe([  # y, demi-largeur, demi-épaisseur, recul
    (.770, .204, .160, .010), (.800, .206, .161, .009), (.860, .200, .156, .006), (.930, .184, .143, .002), (1.000, .165, .127, -.002), (1.060, .166, .127, -.005),
    (1.140, .184, .138, -.008), (1.230, .203, .146, -.007), (1.300, .203, .140, -.002), (1.350, .188, .126, .004), (1.385, .162, .112, .009), (1.415, .126, .101, .011), (1.450, .096, .096, .010)])


AMPLE = {"bas": 0, "bras": 1, "jambe": 1, "mollet": 1}      # coupe de la pièce en cours


def torse_p(u, y):
    a, b, z = TORSE(y)
    px, pz = tour(u, a, b, 2.45)
    x = px / a
    d = .0085 * cloche(y, 1.015, .065) * (abs(math.sin(y * 46 + 1.3 * math.sin(TAU * u * 2 + .6) + .9 * math.sin(TAU * u * 3 + 2))) - .6)      # taille serrée
    d += .0070 * lisse(.98, .80, y) * (abs(math.sin(math.pi * u * 9 + y * 9)) - .6)                                                          # tombé du bas
    d += .0050 * cloche(y, 1.23, .09) * (abs(math.sin(math.pi * u * 7 + y * 26 * (1 if u < .5 else -1))) - .6) * abs(x)                        # traction sous les bras
    d += AMPLE["bas"] * lisse(1.02, .82, y)
    k = 1 + d / math.hypot(px, pz)
    return V([px * k, y, z + pz * k])


def torse_w(u, y):
    if y < 1.02:
        w = {"bassin": 1 - lisse(.88, 1.02, y), "taille": lisse(.88, 1.02, y)}
        k = lisse(-.09, .07, HA[1] - y)           # mêmes os que le pantalon dessous (voir jambe_w) : la cuisse ne perce pas
        d = lisse(-.5, .5, math.sin(TAU * u))
        return melange(("bassin", w["bassin"] * (1 - k)), ("taille", w["taille"] * (1 - k)), ("hanche_d", k * d), ("hanche_g", k * (1 - d)))
    if y < 1.22:
        return entre("taille", "buste", lisse(1.02, 1.20, y))
    return entre("buste", "cou", .7 * lisse(1.39, 1.45, y))


TORSO = Surf(torse_p, torse_w, lambda y: V([0, y, TORSE(y)[2]]))


def veste(genre=""):
    """`` coque longue ; `Sobre` poches obliques ; `Course` matelassée et courte ; `Ample` longue à grandes poches ; `Rando` courte, poche ventrale."""
    p = Piece()
    bas = {"Course": .800, "Rando": .800, "Ample": .752}.get(genre, .785)
    AMPLE["bas"], AMPLE["bras"] = {"Ample": (.016, 1.07), "Rando": (0, .965), "Course": (0, .985)}.get(genre, (0, 1))
    def ombre(u, y):
        return .93 + .10 * lisse(.8, 1.35, y)
    vs = pas(bas, .97, 7) + pas(.97, 1.06, 9)[1:] + pas(1.06, 1.36, 15)[1:] + pas(1.36, 1.45, 6)[1:]
    us = [(i + .5) / max(int(44 * Q), 12) for i in range(max(int(44 * Q), 12))]
    p.nappe(TORSO, us, vs, "veste", ombre=ombre, neige=.8, fonds=((.12, "encre"), None))
    # Ourlet, coutures, passepoil de l'empiècement
    p.ruban(TORSO, [(i / 12, bas + .007) for i in range(12)] + [(1, bas + .007)], .020, .0035, "veste", ferme=True, pas_=.025)
    if Q > .6:
        for x in (.25, .75):
            p.ruban(TORSO, [(x, .81), (x, 1.25)], .005, .0022, "veste", .72)
        for x in (.39, .61):
            p.ruban(TORSO, [(x, .81), (x + (.5 - x) * .2, 1.0), (x, 1.25)], .005, .0022, "veste", .72)
    if genre == "Course":                                          # boudins de ouate, dessinés par leurs piqûres
        for y in (.90, .985, 1.07, 1.155) if Q > .6 else ():
            for a, b in ((.03, .49), (.51, .97)):
                p.ruban(TORSO, [(a, y), ((a + b) / 2, y - .006), (b, y)], .006, .0020, "veste", .66, pas_=.03)
    # Rabat de fermeture, zip, tirette
    p.ruban(TORSO, [(.010, .80), (.010, 1.40)], .042, .0060, "veste", 1.03, pas_=.035)
    p.ruban(TORSO, [(-.012, .80), (-.012, 1.41)], .012, .0055, "encre", neige=0)
    p.ruban(TORSO, [(-.012, .81), (-.012, 1.41)], .0045, .0075, "metal", neige=0)
    p.bloc(TORSO.at(-.012, 1.365, .010), (.008, .030, .005), "decor", torse_w(0, 1.365), ch=.002, neige=0)
    for k in (-1, 1):
        zip_ = lambda a, b, l=.016: [p.ruban(TORSO, [a, b], l, .0042, "veste", neige=.2), p.ruban(TORSO, [a, b], .0060, .0056, "encre", neige=0),
                                     p.bloc(TORSO.at(*b, .008), (.006, .026, .004), "decor", torse_w(*b), ch=.0015, neige=0)]
        if genre in ("", "Ample"):                                 # poches basses à rabat
            g = .012 if genre else 0
            p.panneau(TORSO, k * .165 - .062 - g, k * .165 + .062 + g, .835 - g, .955, .0055 + g * .3, "veste", 7, 5, .25, .004, .97)
            p.panneau(TORSO, k * .165 - .066 - g, k * .165 + .066 + g, .925 - g, .965, .0080 + g * .3, "veste", 7, 2, .2, .003)
            p.bloc(TORSO.at(k * .165, .936, .012), (.012, .012, .005), "metal", torse_w(k * .165, .936), repere((0, 1, 0), TORSO.n(k * .165, .936)), .002)
        if genre == "":
            zip_((k * .082, 1.265), (k * .088, 1.085))
        elif genre == "Ample":                                     # poches de poitrine à rabat
            p.panneau(TORSO, k * .115 - .050, k * .115 + .050, 1.125, 1.225, .0050, "veste", 6, 4, .2, .004, .97)
            p.panneau(TORSO, k * .115 - .054, k * .115 + .054, 1.200, 1.235, .0070, "veste", 6, 2, .2, .003)
        elif genre == "Sobre":                                     # poches obliques, une seule fente de poitrine
            zip_((k * .120, .990), (k * .205, .850))
            if k > 0:
                zip_((.070, 1.270), (.078, 1.130), .012)
        elif genre == "Course":
            zip_((k * .165, .985), (k * .185, .850))
            p.panneau(TORSO, k * .25 - .055, k * .25 + .055, .84, 1.20, .0035, "empiecement", 5, 9, .2, .004, .97)     # flancs
            if k > 0:
                zip_((.085, 1.245), (.150, 1.235), .012)
        else:                                                      # longues aérations, poche ventrale
            zip_((k * .150, 1.270), (k * .195, .960), .012)
            p.panneau(TORSO, k * .062 - .044, k * .062 + .044, 1.030, 1.195, .0042, "veste", 5, 6, .15, .003, .97)
            p.ruban(TORSO, [(k * .104, 1.185), (k * .104, 1.045)], .006, .0060, "encre", neige=0)
    # Col montant, ouvert devant
    COL = courbe([(0, .106, .102, 1.400), (.5, .103, .103, 1.455), (1, .110, .111, 1.498)])

    def col_p(u, v):
        a, b, y = COL(v)
        x, z = tour(u, a, b, 2.1)
        f = cloche(((u + .5) % 1) - .5, 0, .10)
        return V([x, y - .032 * f * v + .012 * v * (1 - math.cos(TAU * u)) / 2, z + .008 - .012 * f * v])
    col = Surf(col_p, lambda u, v: melange(("buste", .55 * (1 - v)), ("cou", .45 + .4 * v), ("tete", .15 * v)), lambda v: V([0, 1.40 + .1 * v, .008]))
    us = [i / max(int(30 * Q), 8) for i in range(max(int(30 * Q), 8))]
    p.nappe(col, us, pas(0, 1, 5), "veste", ombre=lambda u, v: .86 + .16 * v, neige=.4)
    dedans = Surf(col_p, col.w, lambda v: col.c(v) * 2 - V([0, 0, .008]) + V([0, 0, 100]) * 0)
    ids = [[p.add(col_p(u, v) + (col.c(v) - col_p(u, v)) * e, col.w(u, v), o) for u in us] for v, e, o in ((1, 0, 1.05), (1.0, .10, .95), (.45, .12, .5))]
    for a, b in zip(ids, ids[1:]):
        for j in range(len(us)):
            k = (j + 1) % len(us)
            p.f.append(([a[j], a[k], b[k], b[j]][::-1], S["mousse"], 0))
    capuche(p, {"Course": .82, "Rando": .80, "Ample": 1.12}.get(genre, 1))
    manches = Piece()
    manche(manches, genre)
    manches.double()
    n = len(p.v)
    p.v += manches.v
    p.w += manches.w
    p.o += manches.o
    p.f += [([i + n for i in idx], s, ne) for idx, s, ne in manches.f]
    AMPLE["bas"], AMPLE["bras"] = 0, 1
    return p


def capuche(p, taille=1):
    """Capuche rabattue : un bourrelet de tissu qui fait le tour de la nuque, creux au milieu."""
    def f(u, v):          # v : d'une épaule à l'autre ; u : autour du bourrelet
        a = math.pi * (-.04 + 1.08 * v)
        g = max(math.sin(math.pi * v), 0) ** .7
        c = V([math.cos(a) * .138, 1.384 + .026 * g, .012 + math.sin(a) * .122])
        dehors = V([math.cos(a), 0, math.sin(a) * 1.0])
        r = (.016 + .034 * g) * taille
        ca, sa = math.cos(TAU * u), math.sin(TAU * u)
        pli = 1 + .10 * (abs(math.sin(v * 17 + u * 6)) - .6)
        # section en goutte : tombe dans le dos, s'enroule vers le cou
        return c + dehors * ca * r * pli + V([0, 1, 0]) * (sa * r * .95 - .016 * g * (ca + 1) / 2) * pli
    s = Surf(f, lambda u, v: {"buste": .75, "cou": .25}, lambda v: V([math.cos(math.pi * (-.04 + 1.08 * v)) * .138, 1.384 + .026 * math.sin(math.pi * min(max(v, 0), 1)) ** .7, .012 + math.sin(math.pi * (-.04 + 1.08 * v)) * .122]))
    us = [i / max(int(14 * Q), 6) for i in range(max(int(14 * Q), 6))]
    p.nappe(s, us, pas(.0, 1, 22), "veste", neige=1, ombre=lambda u, v: .82 + .22 * max(math.sin(TAU * u), 0))
    p.ruban(s, [(.13, v) for v in np.linspace(.12, .88, 9)], .008, .003, "veste", neige=.5)


# Manche droite : d est la distance depuis l'épaule ; u = 0 devant, 0,25 vers le corps, 0,75 dehors.
A, B, C = (V(JOINTS[n]) for n in ("epaule_d", "coude_d", "main_d"))
LA, LB = np.linalg.norm(B - A), np.linalg.norm(C - B)
MANCHE = courbe([(-.075, .036, .046), (-.02, .061, .071), (.03, .0705, .0795), (.10, .069, .077), (.18, .064, .070), (LA - .02, .059, .065), (LA + .06, .0605, .064), (LA + .14, .057, .059), (LA + LB - .06, .050, .051), (LA + LB - .02, .053, .054)])
N1, N2 = repere(B - A), repere(C - B)


def axe(a, b, c, la, n1, n2, d, large=.06):
    o = a + (b - a) / la * d if d < la else b + unit(c - b) * (d - la)
    t = lisse(la - large, la + large, d)
    m = n1 * (1 - t) + n2 * t
    # le coin est arrondi : le tissu ne fait pas d'angle vif
    o = o - (unit(b - a) - unit(c - b)) * .25 * large * max(0, 1 - ((d - la) / large) ** 2) * .5
    return o, m


def manche_p(u, d):
    o, m = axe(A, B, C, LA, N1, N2, d)
    rx, rz = V(MANCHE(d)) * (1 + (AMPLE["bras"] - 1) * lisse(.0, .12, d))
    x, z = tour(u, rx, rz, 2.15)
    devant = .5 + .5 * math.cos(TAU * u)
    pli = .0100 * cloche(d, LA, .055) * (.25 + .75 * devant) * (abs(math.sin(d * 62 + .9 * math.cos(TAU * u))) - .55)
    pli += .0065 * cloche(d, LA + LB - .075, .05) * (abs(math.sin(d * 78 + 1.4 * math.sin(TAU * u))) - .55)
    pli += .0055 * cloche(d, .13, .08) * (abs(math.sin(math.pi * u * 5 + d * 30)) - .55)
    k = 1 + pli / math.hypot(x, z)
    return o + m @ V([x * k, 0, z * k])


def manche_w(u, d):
    if d < .06:
        return entre("buste", "epaule_d", .30 + .70 * lisse(-.055, .05, d))
    return entre("epaule_d", "coude_d", lisse(LA - .05, LA + .05, d))


BRAS = Surf(manche_p, manche_w, lambda d: axe(A, B, C, LA, N1, N2, d)[0])


def manche(p, genre=""):
    fin = LA + LB - .018
    vs = pas(-.072, .04, 6) + pas(.04, LA - .07, 8)[1:] + pas(LA - .07, LA + .07, 12)[1:] + pas(LA + .07, fin, 10)[1:]
    us = [(i + .5) / max(int(22 * Q), 7) for i in range(max(int(22 * Q), 7))]
    lim = lambda u: .062 + .030 * math.cos(TAU * (u - .75))
    p.nappe(BRAS, us, vs, "veste", neige=.8, fonds=((.2, "veste"), (.30, "encre")), ombre=lambda u, d: 1.0)
    p.ruban(BRAS, [(i / 16, lim(i / 16)) for i in range(17)], .006, .0030, "veste", .75, ferme=True, pas_=.02)
    p.ruban(BRAS, [(i / 10, fin - .012) for i in range(11)], .026, .0045, "empiecement", ferme=True, pas_=.016)
    p.panneau(BRAS, .60, .86, fin - .026, fin + .002, .0085, "encre", 4, 1, .2, .002, neige=.2)
    if Q > .6:
        p.ruban(BRAS, [(.5, .06), (.5, fin - .03)], .005, .0022, "veste", .72)
        p.ruban(BRAS, [(.88, .10), (.84, .19)], .012, .0040, "empiecement", neige=0)
        p.ruban(BRAS, [(.88, .10), (.84, .19)], .0045, .0055, "encre", neige=0)
    p.panneau(BRAS, .37, .63, LA - .055, LA + .065, .0040, "empiecement" if genre in ("", "Rando") else "veste", 5, 5, .45, .003, .95)        # renfort de coude
    p.panneau(BRAS, .70, .80, .165, .205, .0040, "decor", 2, 2, .5, .002, neige=0)                       # écusson


# ------------------------------------------------------------------ gants

PRISE = V([.016, .086, 0])       # axe de la poignée dans le repère de la main ; repris par skier_model.gd


def gants(genre=""):
    """`` cuir à manchette ; `Heli` manchette évasée et sangle ; `Course` coques sur les jointures ; `Fin` gant léger ; `Moufle`."""
    p = Piece()
    fin_ = .86 if genre == "Fin" else 1
    b = repere(C - B)
    at = lambda x, y, z: C + b @ V([x, y, z], float)
    w = {"main_d": 1}
    PAUME = courbe([(-.050, .035, .038, 0), (-.015, .031, .035, 0), (.010, .029, .040, -.003), (.040, .027, .047, -.008), (.070, .023, .048, -.017), (.095, .017, .044, -.022), (.106, .008, .036, -.022)])

    def f(u, y):
        a, c, x = PAUME(y)
        q = V(tour(u, a, c, 2.5)) * (fin_ if y > -.02 else 1)
        return at(x + q[0], y, q[1])
    s = Surf(f, lambda u, y: entre("coude_d", "main_d", lisse(-.06, -.005, y)), lambda y: at(PAUME(y)[2], y, 0))
    us = [i / max(int(18 * Q), 7) for i in range(max(int(18 * Q), 7))]
    p.nappe(s, us, pas(-.048, .106, 12), "gant", neige=.4, fonds=((.3, "encre"), (.9, "gant")), ombre=lambda u, y: .85 + .2 * lisse(-.02, .03, y))
    p.ruban(s, [(i / 8, -.004) for i in range(9)], .018, .004, "encre", ferme=True, neige=.1)
    p.panneau(s, .66, .84, -.012, .006, .0075, "decor", 3, 1, .3, .002, neige=.1)
    if genre in ("", "Heli", "Moufle"):                             # manchette par-dessus la manche
        e = {"": 0, "Heli": .006, "Moufle": .003}[genre]
        M = courbe([(-.125, .0700 + e, .0700 + e), (-.075, .0680 + e / 2, .0690 + e / 2), (-.035, .0610, .0630), (-.012, .0440, .0480), (.004, .0335, .0400)])
        plis = lambda u, y: 1 + .02 * math.sin(y * 170 + 2 * math.sin(TAU * u))
        g = Surf(lambda u, y: at(tour(u, *M(y), 2.2)[0] * plis(u, y), y, tour(u, *M(y), 2.2)[1] * plis(u, y)), lambda u, y: entre("coude_d", "main_d", lisse(-.05, -.005, y)), lambda y: at(0, y, 0))
        p.nappe(g, us, pas(-.125, .004, 8), "encre" if genre == "" else "gant", neige=.5, fonds=((.12, "encre"), None))
        p.ruban(g, [(i / 10, -.119) for i in range(11)], .010, .0030, "encre", ferme=True, neige=.2)
        p.ruban(g, [(i / 10, -.026) for i in range(11)], .018, .0040, "encre", ferme=True, neige=.1)       # sangle du poignet
        p.panneau(g, .68, .82, -.095, -.055, .0035, "decor", 3, 3, .5, .002, neige=.1)
    if genre == "Course":                                          # plaque du dos et quatre coques
        p.panneau(s, .62, .88, .020, .066, .0110, "decor", 5, 4, .6, .004, neige=.4)
        for i in range(4) if Q > .6 else ():
            p.panneau(s, .575 + .092 * i, .575 + .092 * i + .080, .074, .100, .0120, "decor", 2, 2, .5, .003, neige=.3)
    elif genre in ("", "Heli"):
        p.panneau(s, .61, .89, .026, .078, .0060, "gant" if genre == "" else "decor", 4, 4, .5, .004, neige=.4)  # protège-dos
        p.panneau(s, .56, .94, .084, .100, .0055, "encre" if genre == "" else "decor", 5, 1, .4, .003, neige=.3)   # jointures
    if genre == "Moufle":
        arc = [PRISE + V([math.cos(a) * .0290, math.sin(a) * .0290, .0005]) for a in np.radians((176, 138, 100, 62, 24, -14, -48))]
        p.tube([at(*q) for q in arc], [.0145 * k for k in (.95, 1.08, 1.1, 1.1, 1.02, .98, .80)], "gant", w, 12, .3, lambda j: (.9, .95, 1.05, 1.0, 1.0, .95, .85)[j], plat=3.4, front=b @ V([0, 0, -1.0]))
    for i in () if genre == "Moufle" else range(4) if Q > .6 else (0, 2):          # au loin, deux doigts épais suffisent
        z = -.0365 + .0245 * i + (.012 if Q < .6 else 0)
        r = (.0130, .0135, .0130, .0115)[i] * (1.5 if Q < .6 else 1) * (fin_ + 1) / 2
        arc = [PRISE + V([math.cos(t) * .0290, math.sin(t) * .0290, z]) for t in np.radians((176, 138, 100, 62, 24, -14, -48))]
        p.tube([at(*q) for q in arc], [r * k for k in (.92, 1.02, 1.0, 1.03, .98, .96, .72)], "gant", w, 8, .3, lambda j: (.8, .95, 1.05, .9, 1.03, .95, .85)[j], front=b @ V([0, 0, -1.0]))
    pouce = [(-.004, .020, -.030), (.018, .040, -.046), (.036, .060, -.046), (.047, .082, -.034), (.042, .098, -.018)]
    p.tube([at(*q) for q in pouce], [.018, .0165, .0150, .0145, .010], "gant", w, 8, .3, lambda j: (.8, .95, 1.05, 1.0, .9)[j])
    return p.double()


# ------------------------------------------------------------------ pantalon

L1, L2 = np.linalg.norm(KN - HA), np.linalg.norm(PI_ - KN)
JAMBE = courbe([  # d, demi-largeur, demi-épaisseur, décalage avant-arrière
    (-.075, .064, .086, .010), (-.03, .083, .105, .008), (.03, .087, .108, .006), (.10, .086, .105, .002), (.20, .081, .097, -.004), (.30, .074, .087, -.010), (L1, .070, .082, -.012),
    (L1 + .06, .070, .083, -.004), (L1 + .14, .076, .092, .006), (L1 + .20, .080, .098, .004), (L1 + .245, .083, .102, -.002)])
M1, M2 = repere(KN - HA), repere(PI_ - KN)


def jambe_p(u, d):
    o, m = axe(HA, KN, PI_, L1, M1, M2, d, .07)
    rx, rz, av = JAMBE(d)
    k = 1 + (AMPLE["jambe"] - 1) * lisse(.05, .16, d) + (AMPLE["mollet"] - AMPLE["jambe"]) * lisse(L1 - .05, L1 + .10, d)
    rx, rz = rx * k, rz * k
    x, z = tour(u, rx, rz, 2.2)
    arriere = .5 - .5 * math.cos(TAU * u)
    pli = .0105 * cloche(d, L1 + .005, .065) * (.15 + .85 * arriere) * (abs(math.sin(d * 58 + 1.0 * math.cos(TAU * u))) - .55)
    pli += .0095 * lisse(L1 + .09, L1 + .20, d) * (abs(math.sin(d * 52 + 1.6 * math.sin(TAU * u) + .8 * math.sin(TAU * u * 2))) - .55)
    pli += .0065 * cloche(d, .10, .09) * (abs(math.sin(math.pi * u * 5 - d * 24)) - .55)
    k = 1 + pli / math.hypot(x, z)
    return o + V([0, 0, av]) + m @ V([x * k, 0, z * k])


def jambe_w(u, d):
    if d < .06:
        return entre("bassin", "hanche_d", lisse(-.09, .07, d))
    return entre("hanche_d", "genou_d", lisse(L1 - .06, L1 + .06, d))


CUISSE = Surf(jambe_p, jambe_w, lambda d: axe(HA, KN, PI_, L1, M1, M2, d, .07)[0] + V([0, 0, JAMBE(d)[2]]))


def pantalon(genre=""):
    """`` poche cargo ; `Sobre` lisse, zip oblique ; `Course` zip intégral et bandes ; `Ample` large ; `Rando` ajusté, longue aération."""
    p = Piece()
    AMPLE["jambe"], AMPLE["mollet"] = {"Ample": (1.05, 1.10), "Rando": (.96, .985), "Course": (1, 1.02), "Sobre": (.985, .99)}.get(genre, (1, 1))
    fin = L1 + .245
    vs = pas(-.07, .05, 5) + pas(.05, L1 - .08, 9)[1:] + pas(L1 - .08, L1 + .08, 13)[1:] + pas(L1 + .08, fin, 13)[1:]
    us = [(i + .5) / max(int(24 * Q), 7) for i in range(max(int(24 * Q), 7))]
    p.nappe(CUISSE, us, vs, "pantalon", neige=.8, fonds=((.2, "pantalon"), (.22, "encre")), ombre=lambda u, d: .92 + .1 * lisse(0, .2, d))
    if genre in ("", "Rando", "Ample"):                            # genouillère
        p.panneau(CUISSE, -.17, .17, L1 - .085, L1 + .115, .0060 if genre != "Ample" else .0040, "genou" if genre != "Ample" else "pantalon", 8, 9, .5, .005, 1.0)
        for d in (-.028, .010, .048) if Q > .6 and genre == "" else ():
            p.ruban(CUISSE, [(-.13, L1 + d), (0, L1 + d + .010), (.13, L1 + d)], .006, .0070, "genou", .70, h0=.004)
    elif Q > .6:                                                   # pinces du genou préformé
        for d in (-.055, .070):
            p.ruban(CUISSE, [(-.20, L1 + d), (0, L1 + d * .8), (.20, L1 + d)], .005, .0022, "pantalon", .70)
    p.ruban(CUISSE, [(i / 10, fin - .012) for i in range(11)], .024, .0045, "genou", ferme=True, pas_=.02)
    p.panneau(CUISSE, .13, .37, fin - .105, fin - .004, .0060, "encre", 5, 5, .3, .003, 1.1)            # renfort contre les carres
    bouton = lambda u, d, h: p.bloc(CUISSE.at(u, d, h), (.012, .012, .005), "metal", {"hanche_d": 1}, repere((0, 1, 0), CUISSE.n(u, d)), .002)
    if genre in ("", "Ample"):
        p.ruban(CUISSE, [(.75, .02), (.75, .13)], .010, .0040, "encre", neige=0)                        # aération zippée
        u, l, d = (.75, .095, .150) if genre == "" else (.80, .125, .165)
        p.panneau(CUISSE, u - l, u + l, d, d + .125 + l * .2, .0090 if genre == "" else .0130, "pantalon", 5, 5, .22, .005, 1.03)     # poche cargo
        p.panneau(CUISSE, u - l - .01, u + l + .01, d - .005, d + .035, .0140 if genre == "" else .0180, "genou" if genre == "" else "pantalon", 5, 2, .2, .003)
        bouton(u, d + .024, .016 if genre == "" else .020)
    elif genre == "Course":                                        # zip sur toute la jambe, bandes au mollet
        p.ruban(CUISSE, [(.75, .02), (.75, fin - .03)], .020, .0036, "pantalon", .9)
        p.ruban(CUISSE, [(.75, .02), (.75, fin - .03)], .006, .0050, "encre", neige=0)
        for d in (L1 + .02, L1 + .065):
            p.ruban(CUISSE, [(.42, d + .012), (.56, d), (.70, d + .012)], .026, .0040, "genou", neige=.2)
    else:
        long = .27 if genre == "Rando" else .20
        p.ruban(CUISSE, [(.78, .02), (.75, long)], .012, .0036, "pantalon", .9)
        p.ruban(CUISSE, [(.78, .02), (.75, long)], .005, .0050, "encre", neige=0)
        p.ruban(CUISSE, [(.93, .10), (.86, .25)], .012, .0036, "pantalon", .9)                          # poche de cuisse oblique
        p.ruban(CUISSE, [(.93, .10), (.86, .25)], .005, .0050, "encre", neige=0)
    if Q > .6:
        p.ruban(CUISSE, [(.75, .29), (.75, fin - .02)], .006, .0025, "pantalon", .7)
        p.ruban(CUISSE, [(.25, .03), (.25, fin - .11)], .005, .0022, "pantalon", .74)
        p.ruban(CUISSE, [(.50, .10), (.50, L1 - .09)], .005, .0022, "pantalon", .74)
    p.double()
    prof = courbe([(.770, .045, .060), (.80, .120, .112), (.86, .168, .138), (.93, .168, .134), (1.0, .150, .118)])
    s = Surf(lambda u, y: V([tour(u, *prof(y))[0], y, tour(u, *prof(y))[1] + .004]), torse_w, lambda y: V([0, y, .004]))
    us = [i / max(int(20 * Q), 6) for i in range(max(int(20 * Q), 6))]
    p.nappe(s, us, pas(.775, 1.0, 6), "pantalon", ombre=lambda u, y: .85, fonds=((.9, "pantalon"), None))
    AMPLE["jambe"] = AMPLE["mollet"] = 1
    return p


# ------------------------------------------------------------------ chaussures

def chaussures(genre):
    """`Shadow` : quatre crochets, bielle de cheville ; `Cabrio` : trois pièces, languette nervurée ; `Piste` : molette et câble ; `Freeride` : quatre crochets ; `Rando` : trois crochets, semelle crantée."""
    p = Piece()
    x0 = .118
    pied, tibia = {"pied_d": 1}, {"genou_d": .8, "pied_d": .2}
    # Coque basse : anneaux du bout de pied au talon
    BAS = courbe([(-.186, .026, .018, .058), (-.176, .038, .027, .062), (-.150, .047, .036, .068), (-.110, .051, .041, .073), (-.060, .051, .050, .082), (-.010, .050, .062, .094), (.040, .050, .070, .102), (.085, .047, .066, .098), (.108, .038, .054, .088), (.116, .028, .044, .080)])

    def bas_p(u, z):
        a, b, y = BAS(z)
        sx, sy = tour(u, a, b, 2.9)           # u = 0 dessous, 0,5 dessus
        return V([x0 + sx * (1 + .06 * lisse(-.02, -.14, z)), y + sy, z])
    coque = Surf(bas_p, lambda u, z: pied, lambda z: V([x0, BAS(z)[2], z]))
    us = [i / max(int(20 * Q), 6) for i in range(max(int(20 * Q), 6))]
    p.nappe(coque, us, pas(-.186, .116, 16), "chaussure", neige=.9, fonds=((.9, "chaussure"), (.9, "chaussure")))
    # Semelle : débords plats devant et derrière, où mord la fixation ; crampons
    contour = [(-.200, .024), (-.192, .032), (-.165, .035), (-.12, .046), (-.05, .044), (.02, .037), (.085, .036), (.118, .034), (.128, .026)]
    for (y0, y1, e, t) in ((.021, .031, -.002, "encre"), (.031, .041, 0, "semelle")):
        an = [[V([x0 + k * (l + e), y, z]) for k, y in ((-1, y0), (1, y0), (1, y1), (-1, y1))] for z, l in contour]
        p.rangs(an, pied, t, .3)
    # Collier : deux coques qui se croisent devant, inclinées vers l'avant
    COL = courbe([(.085, .043, .062, .030), (.12, .049, .068, .026), (.17, .0530, .070, .014), (.23, .0545, .070, .004), (.29, .0555, .070, -.004), (.335, .056, .070, -.010)])

    def col_p(u, y):
        a, b, z = COL(y)
        sx, sz = tour(u, a, b, 2.5)
        return V([x0 + sx, y, z + sz])
    col = Surf(col_p, lambda u, y: entre("pied_d", "genou_d", .25 + .65 * lisse(.10, .20, y)), lambda y: V([x0, y, COL(y)[2]]))
    bord = lambda u: 0
    vs = pas(.090, .335, 10)
    p.nappe(col, us, vs, "collier", ombre=lambda u, y: 1.0, neige=.5, fonds=(None, (.25, "mousse")))
    p.panneau(col, .22, .78, .115, .30, .0055, "collier", 8, 6, .35, .004)                            # spoiler
    p.panneau(col, -.13, .15, .125, .32, .0050, "collier", 6, 7, .2, .004, 1.10)                    # recouvrement
    p.ruban(col, [(.13, .118), (.16, .18), (.15, .32)], .006, .0085, "decor", neige=0)
    p.ruban(col, [(i / 12, .118 - .016 * math.cos(TAU * i / 12)) for i in range(13)], .010, .0050, "encre", ferme=True, neige=.2)
    p.ruban(col, [(i / 12, .308) for i in range(13)], .036, .0085, "encre", ferme=True, neige=.2)      # sangle du haut
    p.bloc(col.at(.5, .165, .012), (.022, .060, .010), "boucle", tibia, ch=.003, neige=.2)               # levier marche et ski
    for k in (-1, 1):
        p.bloc(col.at(k * .25, .118, .004), (.010, .022, .022), "metal", pied, ch=.004)                 # rivets de cheville
    crochets = [(coque, [(.62, -.108), (.50, -.104), (.33, -.100)], pied), (coque, [(.62, -.052), (.50, -.048), (.33, -.044)], pied),
                (col, [(-.13, .172), (0, .176), (.16, .172)], tibia), (col, [(-.13, .235), (0, .238), (.16, .235)], tibia)]
    if genre == "Shadow":                                          # bielle à deux axes de chaque côté, boucles basses
        for k in (-1, 1):
            p.panneau(col, k * .25 - .055, k * .25 + .055, .105, .215, .0075, "decor", 4, 5, .8, .003, 1)
            p.bloc(col.at(k * .25, .195, .010), (.012, .018, .018), "metal", tibia, ch=.004)
    if genre == "Cabrio":
        crochets = [crochets[1], ((col), [(-.16, .150), (0, .156), (.18, .150)], tibia), crochets[3]]
        p.panneau(col, -.105, .105, .100, .345, .0125, "encre", 5, 12, .35, .005)                       # languette
        for y in np.linspace(.115, .165, 4) if Q > .6 else ():
            p.ruban(col, [(-.085, y), (0, y + .006), (.085, y)], .006, .0165, "encre", 1.25, h0=.010)
    if genre == "Rando":
        crochets = [crochets[0], crochets[2], crochets[3]]
        for z in np.linspace(-.185, .115, 9 if Q > .6 else 0):                                         # crampons
            p.bloc((x0, .024, z), (.074 if z < 0 else .060, .008, .016), "semelle", pied, ch=.002, neige=0)
    if Q < .6:
        crochets = []
    elif genre == "Piste":
        crochets = crochets[2:]
        m = coque.at(.40, -.045, .006)                                                                   # molette et câble en zigzag
        for e, ep, t in ((.046, .010, "encre"), (.036, .022, "boucle"), (.022, .026, "decor")):
            b = repere(coque.n(.40, -.045))
            k = 14 if Q > .6 else 6
            p.rangs([[m + b @ V([math.cos(TAU * a / k) * e / 2, y, math.sin(TAU * a / k) * e / 2]) for a in range(k)] for y in (0, ep * .9, ep)], pied, t, .2)
        zig = [(.44, -.055), (.60, -.075), (.42, -.095), (.60, -.115), (.44, -.130)]
        p.ruban(coque, zig, .005, .0085, "encre", neige=.1, h0=.002, pas_=.012)
        for q in zig[1:]:
            p.bloc(coque.at(*q, .006), (.016, .016, .010), "encre", pied, repere((0, 0, 1), coque.n(*q)), .003, neige=.1)
    for surf, pts, w in crochets:
        p.ruban(surf, pts, .013, .0100, "metal", neige=.1, pas_=.012)
        a, m = pts[-1], ((pts[-1][0] + pts[1][0]) / 2, (pts[-1][1] + pts[1][1]) / 2)
        n, d = surf.n(*m), unit(surf.p(*pts[1]) - surf.p(*a))
        p.bloc(surf.at(*m, .0165), (.017, .052, .006), "boucle", w, repere(d, n), .002, (.8, 1), .2)
        p.bloc(surf.at(*a, .010), (.020, .014, .012), "metal", w, repere(d, surf.n(*a)), .003, neige=.1)
        if Q > .6:
            for t in (.55, .68, .81):
                q = tuple(V(pts[0]) + (V(pts[1]) - V(pts[0])) * t)
                p.bloc(surf.at(*q, .0115), (.012, .0035, .004), "encre", w, repere(d, surf.n(*q)), .001, neige=0)
    return p.double()


# ------------------------------------------------------------------ tête, casque, masque, tour de cou

TETE = {"tete": 1}


def tete():
    p = Piece()
    F = courbe([(1.505, .046, .058, -.016), (1.516, .055, .076, -.018), (1.532, .064, .088, -.018), (1.556, .0715, .0935, -.014), (1.585, .077, .0955, -.012), (1.62, .081, .097, -.010), (1.67, .083, .099, -.006), (1.71, .078, .096, 0)])

    def f(u, y):
        a, b, z = F(y)
        x, zz = tour(u, a, b, 2.15)
        q = ((u + .5) % 1) - .5
        lx = math.sin(TAU * q) * a
        d = 0.0
        if abs(q) < .22:
            d += .0275 * math.exp(-(lx / .0115) ** 2) * (cloche(y, 1.606, .014) if y < 1.606 else math.exp(-((y - 1.606) / .042) ** 2))      # nez
            d += .0070 * (math.exp(-((lx - .013) / .007) ** 2) + math.exp(-((lx + .013) / .007) ** 2)) * cloche(y, 1.601, .009)               # ailes
            d += .0062 * math.exp(-(lx / .021) ** 4) * (cloche(y, 1.5715, .0048) + 1.1 * cloche(y, 1.5605, .0055))                           # lèvres
            d -= .0040 * math.exp(-(lx / .024) ** 4) * cloche(y, 1.5660, .0024)
            d -= .0035 * math.exp(-(lx / .018) ** 2) * cloche(y, 1.5480, .006)
            d += .0070 * math.exp(-(lx / .020) ** 2) * cloche(y, 1.5310, .010)                                                              # menton
            d += .0050 * (math.exp(-((lx - .043) / .018) ** 2) + math.exp(-((lx + .043) / .018) ** 2)) * cloche(y, 1.598, .018)               # pommettes
            d -= .0035 * (math.exp(-((lx - .031) / .008) ** 2) + math.exp(-((lx + .031) / .008) ** 2)) * cloche(y, 1.575, .016)
        r = math.hypot(x, zz)
        k = 1 + d / r
        return V([x * k, y, z + zz * k])
    s = Surf(f, lambda u, y: entre("cou", "tete", lisse(1.495, 1.52, y)), lambda y: V([0, y, F(y)[2]]))
    avant = [i / 128 for i in range(-14, 15)] if Q > .6 else [i / 40 for i in range(-4, 5)]
    us = avant + [avant[-1] + (1 - 2 * avant[-1]) * i / (14 if Q > .6 else 5) for i in range(1, 14 if Q > .6 else 5)]
    vs = (list(np.linspace(1.505, 1.545, 7)) + list(np.linspace(1.5495, 1.578, 13)) + list(np.linspace(1.583, 1.625, 11)) + [1.64, 1.67, 1.71]) if Q > .6 else [1.505, 1.53, 1.556, 1.566, 1.575, 1.60, 1.625, 1.71]

    def ombre(u, y):
        q = ((u + .5) % 1) - .5
        x = math.sin(TAU * q) * .078
        o = 1 - .22 * math.exp(-(x / .021) ** 4) * cloche(y, 1.566, .0022) - .14 * cloche(y, 1.590, .005) * math.exp(-(x / .016) ** 2)
        return o * (.86 + .14 * lisse(1.51, 1.56, y))
    p.nappe(s, us, vs, "peau", ombre=ombre, neige=.05)
    # Cou, cheveux courts sous le casque
    p.tube([(0, 1.39, .012), (0, 1.45, .010), (0, 1.53, .008)], .058, "peau", lambda i: ({"cou": 1}, {"cou": .7, "tete": .3}, {"tete": 1})[i], 14, 0)
    H = courbe([(1.520, .067, .080, .026), (1.55, .078, .092, .020), (1.60, .088, .102, .014), (1.66, .090, .106, .012)])
    nuque = Surf(lambda u, y: V([tour(u, *H(y)[:2])[0], y, tour(u, *H(y)[:2])[1] + H(y)[2]]) * V([1, 1, 1]) + V([0, .006 * math.sin(u * 60), 0]), lambda u, y: TETE, lambda y: V([0, y, H(y)[2]]))
    p.nappe(nuque, pas(.285, .715, 22), pas(1.522, 1.66, 5), "cheveux", boucle=False, neige=.2, ombre=lambda u, y: .85 + .22 * abs(math.sin(u * 95)), relief=lambda u, y: .003 * abs(math.sin(u * 95)))
    return p


CC = V([0, 1.652, .012])
CR = V([.122, .124, .150])


def calotte(b, a, h=0.0):
    """Point du casque : `a` suit le milieu, de l'avant (0) à l'arrière (pi) ; `b` part de côté."""
    d = V([math.sin(b), math.cos(b) * math.sin(a), -math.cos(b) * math.cos(a)])
    k = (abs(d[0]) ** 2.2 + abs(d[1]) ** 2.2 + abs(d[2]) ** 2.2) ** (-1 / 2.2)
    return CC + d * k * (CR + h)


BORD = courbe([(0, 1.714), (.10, 1.713), (.17, 1.686), (.23, 1.616), (.30, 1.578), (.40, 1.576), (.50, 1.580)])      # bas de la coque, de l'avant à la nuque


def casque(genre):
    """`Vantage` : coque du dessus et deux rangs d'ouïes ; `Lisse` : coque unie à longues fentes ;
    `Redster` : course, oreilles dures ; `Obex` : ronde, fentes en couronne ; `Grid` : deux coques décalées."""
    p = Piece()
    dur = genre == "Redster"                                       # coque de course : elle descend sur les oreilles

    def f(u, v):
        q = abs(((u + .5) % 1) - .5)
        y0 = BORD(q)[0] - (.036 * cloche(q, .275, .085) if dur else 0)
        lo = math.asin(max(min((y0 - CC[1]) / CR[1], .99), -.99))
        phi = lo + (math.pi / 2 - .02 - lo) * v
        c = max(math.cos(phi), 0) if phi > 0 else 1 - .10 * (phi / .8) ** 2
        c, s = c ** .92, math.sin(phi)
        x, z = tour(u, CR[0] * c, CR[2] * c, 2.15)
        return V([x, CC[1] + CR[1] * s, CC[2] + z])
    s = Surf(f, lambda u, v: TETE, lambda v: CC + V([0, .06 * v, 0]))
    n = max(int(36 * Q), 11)
    us = [i / n for i in range(n)]
    ids = p.nappe(s, us, pas(0, 1, 13), "casque", neige=1, ombre=lambda u, v: .95 + .08 * v)
    c = p.add(f(0, 1) * V([0, 1, 0]) + V([0, .0005, CC[2]]), TETE)
    for j in range(n):
        q = [ids[-1][j], ids[-1][(j + 1) % n], c]
        a, b_, c_ = (p.v[i] for i in q)
        p.f.append((q if np.cross(b_ - a, c_ - a)[1] > 0 else q[::-1], S["casque"], 1))
    # Tranche de la coque, puis doublure en mousse
    rent = []
    for e, o, dy in ((.0, 1, 0), (.045, .9, -.006), (.12, .6, 0)):
        rent.append([p.add(f(u, 0) + (CC - f(u, 0)) * V([1, 0, 1]) * e + V([0, dy, 0]), TETE, o) for u in us])
    for r, (a, b_) in enumerate(zip(rent, rent[1:])):
        for j in range(n):
            k = (j + 1) % n
            q = [a[j], a[k], b_[k], b_[j]]
            A_, B_, C_ = (p.v[i] for i in q[:3])
            bas = np.cross(B_ - A_, C_ - A_)[1] < 0
            p.f.append((q if bas else q[::-1], S["encre" if r == 0 else "mousse"], 0))
    p.ruban(s, [(i / 36, .025) for i in range(37)], .008, .0030, "encre", ferme=True, neige=.3, pas_=.02)
    # Coque du dessus, relevée, et ouïes d'aération de chaque côté
    dessus = Surf(lambda b, a: calotte(b, a), lambda b, a: TETE, lambda a: CC)
    if genre == "Vantage":
        p.panneau(dessus, -.34, .34, .50, 2.62, .0060, "decor", 6, 16, .30, .006, 1.0, 1)
    if not dur:
        p.ruban(s, [(q, .035) for q in np.linspace(-.13, .13, 9)], .016, .0070, "casque", neige=.6, h0=0, pas_=.02)     # petite visière
    for k in (-1, 1):
        if genre == "Vantage":
            for b, d, l in ((.17, .0072, .036), (.52, .0010, .046)):
                for a0 in (.66, 1.04, 1.42, 1.80, 2.18):
                    if b > .4 and a0 > 2:
                        continue
                    p.panneau(dessus, k * b - l, k * b + l, a0, a0 + .24, d, "encre", 2, 3, .5, .0012, .9, 0, "encre", k * .035)
            p.ruban(dessus, [(k * .72, .62), (k * .76, 1.3), (k * .70, 2.2)], .007, .0035, "decor", neige=.5)
        elif dur:                                                  # petits trous à la nuque, plaque d'oreille ajourée
            for i in range(7) if Q > .6 else ():
                p.bloc(calotte(k * (.05 + .10 * i), 2.62, .0005), (.005, .005, .003), "encre", TETE, repere((0, 1, 0), calotte(k * (.05 + .10 * i), 2.62) - CC), .001, neige=0)
            s_ = .265 if k > 0 else .735
            p.panneau(s, s_ - .040, s_ + .040, .03, .25, .0030, "decor", 5, 5, .5, .002, .95)
            p.bloc(s.at(s_, .13, .004), (.012, .012, .004), "encre", TETE, repere((0, 1, 0), s.n(s_, .13)), .002, neige=0)
        elif genre == "Obex":
            for b0, a0, b1, a1 in ((.10, .62, .42, .66), (.62, .80, .78, 1.15), (.80, 1.45, .78, 1.80), (.62, 2.10, .42, 2.32)):
                p.ruban(dessus, [(k * b0, a0), (k * (b0 + b1) / 2, (a0 + a1) / 2 - .02), (k * b1, a1)], .013, .0012, "encre", neige=0, h0=0)
        elif genre == "Grid":                                      # bandeau bas en retrait, ailettes empilées
            p.ruban(dessus, [(k * .92, .75), (k * .86, 1.2), (k * .80, 1.7), (k * .62, 2.3), (0, 2.62)], .012, .0050, "decor", neige=.5)
            for i in range(3):
                b, a0 = .30 + .19 * i, .74 + .10 * i
                p.ruban(dessus, [(k * b, a0), (k * (b + .02), a0 + .30)], .012, .0012, "encre", neige=0, h0=0)
                p.ruban(dessus, [(k * b, 1.75 + .08 * i), (k * (b - .04), 2.08)], .012, .0012, "encre", neige=0, h0=0)
        else:
            p.ruban(dessus, [(k * .50, 1.95), (k * .42, 2.25), (k * .30, 2.50)], .009, .0012, "encre", neige=0, h0=0)
            p.ruban(dessus, [(k * .66, 1.70), (k * .62, 2.05), (k * .50, 2.45)], .009, .0012, "encre", neige=0, h0=0)
            p.ruban(dessus, [(k * .12, .56), (k * .50, .64)], .010, .0012, "encre", neige=0, h0=0)
        # Oreillette matelassée
        O = courbe([(-1, .012, .020, .004), (-.6, .022, .038, .004), (0, .025, .046, .006), (.6, .023, .046, .006), (1, .018, .040, .006)])

        def orei(u, t, k=k):
            a, b, z = O(t)
            x, zz = tour(u, a * (.45 if dur else 1), b * (.9 if dur else 1), 2.4)
            return V([k * (.094 + .006 * t) + x, 1.582 + .050 * t, .014 + z + zz])
        o = Surf(orei, lambda u, t: TETE, lambda t, k=k: V([k * (.094 + .006 * t), 1.582 + .05 * t, .02]))
        m = max(int(16 * Q), 5)
        p.nappe(o, [i / m for i in range(m)], pas(-1, 1, 7), "mousse", neige=.2, fonds=((.9, "mousse"), None), ombre=lambda u, t: .85 + .12 * t)
        cu = .25 * k
        if not dur:
            p.panneau(o, cu - .10, cu + .10, -.45, .35, .0045, "encre", 3, 3, .8, .003, neige=.1)
        # Jugulaire
        p.tube([(k * .090, 1.545, .010), (k * .078, 1.522, -.030), (k * .046, 1.507, -.074), (0, 1.502, -.094)], .0075, "encre", TETE, 5, 0, plat=.35)
    p.bloc((.034, 1.506, -.088), (.030, .014, .012), "boucle", TETE, repere((0, 1, 0), (.45, 0, -1)), .003, neige=0)
    p.bloc((0, 1.604, .163), (.050, .032, .010), "encre", TETE, ch=.004)                                # molette de réglage
    p.bloc((0, 1.604, .169), (.020, .020, .008), "boucle", TETE, ch=.004)
    return p


# largeur, hauteur, arrondi des coins, bombé vertical, épaisseur de la monture, avancée de l'écran
MASQUES = {"": (1.04, 1.0, .62, .055, 1.0, .010), "Mag": (.95, .97, .74, .075, 1.55, .009), "Torique": (1.02, 1.0, .58, .095, .70, .011),
           "Sphere": (.98, 1.0, .86, .125, .55, .013), "Large": (1.07, 1.0, .68, .040, .60, .012)}


def masque(genre=""):
    p = Piece()
    larg, haut, rond, bombe, cadre, avance = MASQUES[genre]

    def f(s, t):
        a = s * larg
        bas = .5 - .5 * t
        y = 1.6525 + t * .0450 * haut * (1 - .22 * s ** 4) + .0175 * math.exp(-(s / .17) ** 2) * bas ** 1.5
        r = 1 + bombe * (1 - t * t)
        return V([math.sin(a) * .1135 * r, y, -.004 - math.cos(a) * .1165 * r + .006 * t])
    s = Surf(f, lambda s, t: TETE, lambda t: V([0, 1.65, 0]))
    uv = lambda a, b: (a * math.sqrt(1 - rond * b * b / 2), b * math.sqrt(1 - rond * a * a / 2))
    nx, ny = (24, 8) if Q > .6 else (8, 2)
    g = [[p.add(s.at(*uv(-1 + 2 * i / nx, -1 + 2 * j / ny), avance), TETE, .92 + .16 * j / ny) for i in range(nx + 1)] for j in range(ny + 1)]
    for j in range(ny):
        for i in range(nx):
            q = [g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]]
            p.f.append((q, S["ecran"], .1))
    bord = [(i, 0) for i in range(nx)] + [(nx, j) for j in range(ny)] + [(i, ny) for i in range(nx, 0, -1)] + [(0, j) for j in range(ny, 0, -1)]
    # Monture : cadre bombé autour de l'écran, puis mousse contre le visage
    coupe = [(0, avance, "monture"), (.0015 * cadre, .0100 + .0045 * cadre, "monture"), (.0065 * cadre, .0090 + .0045 * cadre, "monture"), (.0065 * cadre + .002, .004, "monture"), (.0065, -.006, "monture"), (.002, -.022, "mousse")]
    rangs = []
    for ecart, h, _ in coupe:
        r = []
        for i, j in bord:
            q = uv(-1 + 2 * i / nx, -1 + 2 * j / ny)
            c = s.at(q[0] * .8, q[1] * .55)
            b = s.at(*q)
            n = s.n(*q)
            d = b - c
            d = unit(d - n * d.dot(n))
            r.append(p.add(b + d * ecart + n * h, TETE, (1, 1.1, 1.0, .9, .75, .5)[len(rangs)]))
        rangs.append(r)
    for k, (a, b) in enumerate(zip(rangs, rangs[1:])):
        for j in range(len(bord)):
            i = (j + 1) % len(bord)
            p.f.append(([b[j], b[i], a[i], a[j]], S[coupe[k + 1][2]], .1))
    # Le sens commun se lit au milieu de l'écran
    a, b, c = (p.v[i] for i in p.f[(ny // 2) * nx + nx // 2][0][:3])
    if np.cross(b - a, c - a)[2] > 0:
        p.f = [(q[::-1], t, ne) for q, t, ne in p.f]
    if genre in ("Sphere", "Large", "Mag") and Q > .6:              # crans, curseur ou verrous sur les tempes
        for k in (-1, 1):
            b, n = s.at(k * .93, .05, avance + .003), s.n(k * .93, .05)
            p.bloc(b, (.012, {"Sphere": .040, "Large": .022, "Mag": .014}[genre], .007), "monture" if genre != "Mag" else "boucle", TETE, repere((0, 1, 0), n), .002, neige=.1)
    # Sangle par-dessus le casque, avec passants et réglage
    def st(u, v):
        x, z = tour(u, .1295, .1575, 2.15)
        return V([x, 1.652 + v * .0195 - .010 * (1 - math.cos(TAU * u)) / 2, .012 + z])
    sg = Surf(st, lambda u, v: TETE, lambda v: V([0, 1.65, .012]))
    us = pas(.178, .822, 34)
    p.nappe(sg, us, [-1, -.45, .45, 1], lambda u, v: "encre" if abs(v) > .45 else "decor", boucle=False, neige=.2)
    p.nappe(sg, us, [-1, 1], "encre", h=-.004, boucle=False, neige=0)
    for sens in (1, -1):
        for i in range(len(us) - 1):
            e = [p.add(sg.at(us[i + d], sens, h), TETE, .8) for d, h in ((0, 0), (1, 0), (1, -.006), (0, -.006))]
            A_, B_, C_ = (p.v[q] for q in e[:3])
            p.f.append((e if np.cross(B_ - A_, C_ - A_)[1] * sens > 0 else e[::-1], S["encre"], .3))
    for u in (.185, .815):
        p.bloc(sg.at(u, 0, .002), (.012, .046, .034), "monture", TETE, repere((0, 1, 0), sg.n(u, 0) @ np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0]])), .004)
    p.bloc(sg.at(.56, 0, .003), (.026, .044, .008), "boucle", TETE, repere((0, 1, 0), sg.n(.56, 0)), .002, neige=.1)
    return p


def tour_de_cou():
    p = Piece()
    T = courbe([(0, .074, .076, .010), (.25, .079, .081, .007), (.50, .079, .084, .001), (.72, .079, .091, -.005), (1, .0735, .0945, -.010)])

    def f(u, v):
        a, b, z = T(v)
        x, zz = tour(u, a, b, 2.1)
        y = 1.415 + .112 * v + .020 * v * (1 - math.cos(TAU * u)) / 2 - .004 * v * math.cos(TAU * u * 2)
        d = .0065 * (abs(math.sin(v * 7.2 + 1.1 * math.sin(TAU * u) + .7 * math.sin(TAU * u * 2 + 1))) - .55)
        k = 1 + d / math.hypot(x, zz)
        return V([x * k, y, z + zz * k])
    s = Surf(f, lambda u, v: melange(("buste", .35 * (1 - v) ** 2), ("cou", 1 - lisse(.35, 1, v)), ("tete", lisse(.35, 1, v))), lambda v: V([0, 1.415 + .115 * v, T(v)[2]]))
    n = max(int(30 * Q), 8)
    p.nappe(s, [i / n for i in range(n)], pas(0, 1, 14), "foulard", neige=.4, ombre=lambda u, v: .9 + .15 * v, fonds=(None, (.14, "foulard")))
    if Q > .6:
        p.ruban(s, [(i / 24, .965) for i in range(25)], .006, .0025, "decor", ferme=True, neige=.1)
    return p


# ------------------------------------------------------------------ sac à dos

# y, demi-largeur, demi-épaisseur, recul
SACS = {"": [(.955, .085, .030, .196), (.965, .112, .048, .198), (1.00, .128, .062, .203), (1.10, .134, .068, .206), (1.22, .131, .066, .203), (1.31, .120, .056, .192), (1.36, .105, .042, .180), (1.382, .085, .026, .172)],
        "Coque": [(.955, .095, .036, .200), (.965, .118, .052, .202), (1.00, .130, .066, .207), (1.10, .134, .076, .214), (1.24, .134, .076, .213), (1.33, .128, .066, .202), (1.375, .110, .046, .184), (1.392, .080, .026, .174)],
        "Court": [(.990, .085, .026, .190), (1.00, .110, .042, .193), (1.03, .124, .054, .197), (1.10, .128, .060, .200), (1.22, .128, .058, .197), (1.30, .122, .050, .188), (1.345, .106, .036, .177), (1.362, .080, .022, .170)],
        "Etroit": [(.950, .065, .028, .192), (.962, .090, .044, .194), (1.00, .104, .056, .198), (1.10, .114, .062, .201), (1.24, .124, .064, .200), (1.34, .124, .058, .193), (1.40, .108, .044, .182), (1.424, .080, .026, .174)],
        "Gonflable": [(.950, .100, .042, .204), (.960, .122, .060, .207), (1.00, .134, .074, .214), (1.10, .137, .082, .220), (1.26, .137, .080, .218), (1.35, .132, .068, .204), (1.392, .116, .050, .188), (1.408, .090, .030, .176)]}


def sac(genre=""):
    """`` à rabat et pelle ; `Coque` arrondi à dossier zippé ; `Court` de jour ; `Etroit` de randonnée ; `Gonflable` à ligne d'ouverture."""
    p = Piece()
    w0 = lambda y: melange(("buste", .55 + .45 * lisse(1.0, 1.25, y)), ("taille", .45 * (1 - lisse(1.0, 1.25, y))))
    table = SACS[genre]
    F = courbe(table)
    y0, y1 = table[0][0], table[-1][0]

    def f(u, y):
        a, b, z = F(y)
        x, zz = tour(u, a, b, 2.6 if genre == "Coque" else 3.0)
        d = .0035 * (abs(math.sin(y * 34 + 1.2 * math.sin(TAU * u * 2))) - .5) * cloche(y, 1.13, .12)
        k = 1 + d / math.hypot(x, zz)
        return V([x * k, y, z + zz * k])
    s = Surf(f, lambda u, y: w0(y), lambda y: V([0, y, F(y)[2]]))
    n = max(int(28 * Q), 8)
    p.nappe(s, [(i + .5) / n for i in range(n)], pas(y0 + .002, y1, 16), "sac", neige=1, fonds=((.9, "encre"), (.9, "sac")), ombre=lambda u, y: .9 + .12 * lisse(.96, 1.3, y))

    def fermeture(pts, h=.0045, tirette=True):
        p.ruban(s, pts, .016, h, "sac", .92, neige=.3)
        p.ruban(s, pts, .006, h + .0015, "encre", neige=0)
        if tirette:
            p.bloc(s.at(*pts[-1], h + .004), (.007, .030, .005), "decor", w0(pts[-1][1]), ch=.0015, neige=0)
    pelle = False
    if genre == "":
        pelle = True
        p.panneau(s, .30, .70, 1.275, 1.372, .0100, "decor", 9, 4, .18, .005, neige=1)
        p.panneau(s, .345, .655, .985, 1.175, .0200, "sac", 7, 6, .22, .010, 1.05)
        p.ruban(s, [(.352, 1.125), (.42, 1.165), (.58, 1.165), (.648, 1.125)], .007, .0245, "encre", neige=0, h0=.018, pas_=.02)
        p.bloc(s.at(.63, 1.128, .024), (.007, .030, .005), "decor", w0(1.13), ch=.0015, neige=0)
        for u in (.40, .60):                                                                         # sangles du rabat
            p.ruban(s, [(u, 1.36), (u, 1.285), (u, 1.215)], .020, .0135, "encre", neige=.4, h0=.0, pas_=.025)
            p.bloc(s.at(u, 1.232, .017), (.030, .026, .009), "boucle", w0(1.23), ch=.003, neige=.2)
    elif genre == "Coque":                                         # grand arc zippé, poche haute, piolet
        fermeture([(.300, 1.02), (.300, 1.20), (.335, 1.325), (.50, 1.355), (.665, 1.325), (.700, 1.20), (.700, 1.02)])
        fermeture([(.385, 1.285), (.50, 1.292), (.615, 1.285)])
        p.panneau(s, .40, .60, .985, 1.045, .0080, "decor", 5, 3, .4, .004)
        p.ruban(s, [(.40, 1.06), (.40, 1.02)], .014, .0110, "encre", neige=.2)
    elif genre == "Court":                                         # poche avant à soufflet
        p.panneau(s, .335, .665, 1.025, 1.225, .0160, "decor", 8, 7, .16, .008, 1.03)
        p.ruban(s, [(.345, 1.06), (.345, 1.17), (.40, 1.213), (.60, 1.213), (.655, 1.17), (.655, 1.06)], .007, .0200, "encre", neige=0, h0=.013, pas_=.02)
        fermeture([(.30, 1.27), (.40, 1.325), (.60, 1.325), (.70, 1.27)])
    elif genre == "Etroit":                                        # bandes diagonales, compression en zigzag
        p.panneau(s, .31, .69, 1.315, 1.410, .0070, "decor", 9, 4, .20, .005, neige=1)
        fermeture([(.655, 1.29), (.625, 1.16), (.610, 1.00)])
        if Q > .6:
            p.ruban(s, [(.36, 1.27), (.58, 1.21), (.36, 1.15), (.56, 1.09), (.36, 1.03)], .006, .0065, "boucle", neige=.2, pas_=.03)
        p.tube([s.at(.30, .985, .004), s.at(.30, .955, .020) + V([0, -.012, .010]), s.at(.34, .965, .004)], .0045, "decor", w0(1), 6, .3)
    else:                                                          # airbag : couture rouge qui s'ouvre, poche de sécurité
        p.ruban(s, [(.335, 1.03), (.335, 1.22), (.36, 1.345), (.50, 1.385), (.64, 1.345)], .013, .0060, "decor", neige=.2)
        p.panneau(s, .385, .665, .990, 1.215, .0170, "sac", 7, 7, .16, .009, 1.05)
        p.ruban(s, [(.392, 1.04), (.392, 1.17), (.44, 1.205), (.62, 1.205), (.658, 1.17)], .007, .0215, "encre", neige=0, h0=.015, pas_=.02)
        fermeture([(.42, 1.285), (.60, 1.285)])
    for y in (1.05, 1.20) if genre != "Coque" else (1.09,):          # compression sur les côtés
        for a, b in ((.14, .335), (.86, .665)):
            p.ruban(s, [(a, y), (b, y - .012)], .014, .0055, "encre", neige=.2, pas_=.025)
    if pelle and Q > .6:                                           # pelle dans son passant
        man = [s.at(.305, 1.02, .013), s.at(.305, 1.20, .013), s.at(.305, 1.35, .017) + V([0, .02, 0])]
        p.tube(man, .0115, "boucle", w0(1.2), 8, .2)
        h = man[-1]
        p.tube([h + V([-.036, .012, 0]), h + V([0, .016, 0]), h + V([.036, .012, 0])], .0105, "encre", w0(1.3), 7, .4)
        p.ruban(s, [(.255, 1.13), (.305, 1.13), (.345, 1.13)], .016, .026, "encre", neige=.1, h0=.0, pas_=.012)
    hy = y1 - 1.382
    p.tube([(-.030, 1.378 + hy, .150), (-.026, 1.412 + hy, .152), (.026, 1.412 + hy, .152), (.030, 1.378 + hy, .150)], .0060, "encre", w0(1.4), 6, .5)
    # Bretelles et ceinture : posées sur la veste
    lb = {"Gonflable": .052, "Etroit": .038, "Court": .040}.get(genre, .044)
    for k in (-1, 1):
        q = lambda u: u if k > 0 else 1 - u
        ch = [(.415, 1.315), (.385, 1.36), (.33, 1.392), (.25, 1.405), (.165, 1.388), (.125, 1.34), (.105, 1.27), (.105, 1.19), (.125, 1.10), (.17, 1.04)]
        p.ruban(TORSO, [(q(u), y) for u, y in ch], lb, .0135, "sac", .95, .8, .028)
        p.ruban(TORSO, [(q(u), y) for u, y in ch[4:]], .016, .0165, "encre", neige=.3, h0=.010)
        p.ruban(TORSO, [(q(.17), 1.045), (q(.235), 1.02), (q(.33), 1.015)], .016, .0080, "encre", neige=.2)
        p.bloc(TORSO.at(q(.122), 1.115, .017), (.026, .024, .008), "boucle", torse_w(q(.12), 1.115), repere((0, 1, 0), TORSO.n(q(.122), 1.115)), .002, neige=.1)
        if genre != "Court":                                       # ailes de la ceinture
            p.ruban(TORSO, [(q(.36), .995), (q(.25), .985), (q(.17), .985)], .052, .0140, "sac", .92, .5)
        p.ruban(TORSO, [(q(.36 if genre == "Court" else .17), .985), (q(.09), .985), (q(.0), .985)], .020, .0110, "encre", neige=.2)
        p.ruban(TORSO, [(q(.108), 1.235), (q(.05), 1.238), (q(.0), 1.238)], .013, .0145, "encre", neige=.1, h0=.004)
        if genre == "Gonflable" and k > 0:                         # poignée de déclenchement
            p.bloc(TORSO.at(q(.106), 1.225, .022), (.020, .075, .014), "decor", torse_w(q(.106), 1.225), repere((0, 1, 0), TORSO.n(q(.106), 1.225)), .004, neige=.1)
    p.bloc(TORSO.at(0, .985, .016), (.046, .030, .011), "boucle", torse_w(0, .985), ch=.004, neige=.1)
    p.bloc(TORSO.at(0, 1.238, .019), (.030, .019, .008), "boucle", torse_w(0, 1.238), ch=.003, neige=.1)
    return p


    F = courbe([(.955, .085, .030, .196), (.965, .112, .048, .198), (1.00, .128, .062, .203), (1.10, .134, .068, .206), (1.22, .131, .066, .203), (1.31, .120, .056, .192), (1.36, .105, .042, .180), (1.382, .085, .026, .172)])

    def f(u, y):
        a, b, z = F(y)
        x, zz = tour(u, a, b, 3.0)
        d = .0035 * (abs(math.sin(y * 34 + 1.2 * math.sin(TAU * u * 2))) - .5) * cloche(y, 1.13, .12)
        k = 1 + d / math.hypot(x, zz)
        return V([x * k, y, z + zz * k])
    s = Surf(f, lambda u, y: w0(y), lambda y: V([0, y, F(y)[2]]))
    n = max(int(28 * Q), 8)
    p.nappe(s, [(i + .5) / n for i in range(n)], pas(.957, 1.382, 16), "sac", neige=1, fonds=((.9, "encre"), (.9, "sac")), ombre=lambda u, y: .9 + .12 * lisse(.96, 1.3, y))
    # Rabat du haut, poche, fermetures
    p.panneau(s, .30, .70, 1.275, 1.372, .0100, "decor", 9, 4, .18, .005, neige=1)
    p.panneau(s, .345, .655, .985, 1.175, .0200, "sac", 7, 6, .22, .010, 1.05)
    p.ruban(s, [(.352, 1.125), (.42, 1.165), (.58, 1.165), (.648, 1.125)], .007, .0245, "encre", neige=0, h0=.018, pas_=.02)
    p.bloc(s.at(.63, 1.128, .024), (.007, .030, .005), "decor", w0(1.13), ch=.0015, neige=0)
    for u in (.40, .60):                                                                             # sangles du rabat
        p.ruban(s, [(u, 1.36), (u, 1.285), (u, 1.215)], .020, .0135, "encre", neige=.4, h0=.0, pas_=.025)
        p.bloc(s.at(u, 1.232, .017), (.030, .026, .009), "boucle", w0(1.23), ch=.003, neige=.2)
    for y in (1.05, 1.20):                                                                           # compression sur les côtés
        for a, b in ((.14, .335), (.86, .665)):
            p.ruban(s, [(a, y), (b, y - .012)], .014, .0045, "encre", neige=.2, pas_=.025)
    # Pelle rangée dans son passant : manche et poignée
    if Q > .6:
        man = [s.at(.305, 1.02, .013), s.at(.305, 1.20, .013), s.at(.305, 1.35, .017) + V([0, .02, 0])]
        p.tube(man, .0115, "boucle", w0(1.2), 8, .2)
        h = man[-1]
        p.tube([h + V([-.036, .012, 0]), h + V([0, .016, 0]), h + V([.036, .012, 0])], .0105, "encre", w0(1.3), 7, .4)
        p.ruban(s, [(.255, 1.13), (.305, 1.13), (.345, 1.13)], .016, .026, "encre", neige=.1, h0=.0, pas_=.012)
    p.tube([(-.030, 1.378, .150), (-.026, 1.412, .152), (.026, 1.412, .152), (.030, 1.378, .150)], .0060, "encre", w0(1.4), 6, .5)
    p.panneau(s, .47, .53, 1.045, 1.075, .0245, "decor", 2, 2, .8, .002, neige=0)
    # Bretelles et ceinture : posées sur la veste
    for k in (-1, 1):
        q = lambda u: u if k > 0 else 1 - u
        ch = [(.415, 1.315), (.385, 1.36), (.33, 1.392), (.25, 1.405), (.165, 1.388), (.125, 1.34), (.105, 1.27), (.105, 1.19), (.125, 1.10), (.17, 1.04)]
        p.ruban(TORSO, [(q(u), y) for u, y in ch], .044, .0135, "sac", .95, .8, .028)
        p.ruban(TORSO, [(q(u), y) for u, y in ch[4:]], .016, .0165, "encre", neige=.3, h0=.010)
        p.ruban(TORSO, [(q(.17), 1.045), (q(.235), 1.02), (q(.33), 1.015)], .016, .0080, "encre", neige=.2)
        p.bloc(TORSO.at(q(.122), 1.115, .017), (.026, .024, .008), "boucle", torse_w(q(.12), 1.115), repere((0, 1, 0), TORSO.n(q(.122), 1.115)), .002, neige=.1)
        p.ruban(TORSO, [(q(.36), .995), (q(.25), .985), (q(.17), .985)], .052, .0140, "sac", .92, .5)
        p.ruban(TORSO, [(q(.17), .985), (q(.09), .985), (q(.0), .985)], .020, .0110, "encre", neige=.2)
        p.ruban(TORSO, [(q(.108), 1.235), (q(.05), 1.238), (q(.0), 1.238)], .013, .0145, "encre", neige=.1, h0=.004)
    p.bloc(TORSO.at(0, .985, .016), (.046, .030, .011), "boucle", torse_w(0, .985), ch=.004, neige=.1)
    p.bloc(TORSO.at(0, 1.238, .019), (.030, .019, .008), "boucle", torse_w(0, 1.238), ch=.003, neige=.1)
    return p


# ------------------------------------------------------------------ matériel

RIEN = {}


def planche(p, d, nez, releve, ep, cambre, recul=0.0, rang=44, bout=2.6):
    """Ski ou snowboard aux cotes du catalogue : spatule arrondie et relevée, carres d'acier, chants, dessus bombé."""
    demi, patin, spatule, talon = d["longueur"] / 200, d["patin"] / 1000, d["spatule"] / 1000, d["talon"] / 1000
    n = max(int(rang * Q), 9)
    t = np.linspace(-1, 1, n + 1)
    zs = demi * np.sign(t) * (1 - (1 - np.abs(t)) ** 1.45)            # plus de rangs aux deux bouts
    an = []
    for z in zs:
        c = int(z > 0)
        q, lg = abs(z) / demi, nez[c]
        large = (patin + ((talon if c else spatule) - patin) * min(q / (1 - lg / demi * .8), 1) ** 2) / 2
        fin = max(0, (abs(z) - (demi - lg)) / lg)
        large *= math.sqrt(max(1 - fin ** bout, .0012))
        y = lg * releve[c] * fin ** 1.7 + cambre * (1 - (z / demi) ** 2)
        e = ep * (1 - .50 * q ** 1.5)
        b = min(.008, large * .3)
        an.append([V(k, float) for k in ((-large, y + .0028, z + recul), (-large + .0025, y, z + recul), (large - .0025, y, z + recul), (large, y + .0028, z + recul), (large - .001, y + e * .62, z + recul),
                                         (large - b, y + e, z + recul), (0, y + e * 1.05, z + recul), (-large + b, y + e, z + recul), (-large + .001, y + e * .62, z + recul))])
    teintes = ["metal", "semelle", "metal", "encre", "encre", "ski", "ski", "encre", "encre"]
    p.rangs(an, RIEN, lambda i, j: teintes[j], .5)


# Par usage : longueurs de spatule et de talon, relevés, épaisseur, cambre, recul du montage
FORMES = {"piste": ((.17, .06), (.30, .10), .021, .005, -.045), "freeride": ((.27, .15), (.27, .16), .020, .003, -.050),
          "freestyle": ((.24, .22), (.28, .26), .020, .003, 0), "randonnee": ((.23, .10), (.28, .10), .018, .004, -.050)}


def ski(a):
    p = Piece()
    nez, releve, ep, cambre, recul = FORMES[a["usage"]]
    planche(p, a["dimensions"], nez, releve, ep, cambre, recul)
    if a["usage"] == "piste":                                      # plaque et protège-spatule des skis de course
        p.bloc((0, .0275, -.02), (.062, .009, .52), "encre", RIEN, ch=.003, neige=.2)
    return p


def stop_skis(p):
    for k in (-1, 1):
        p.tube([(k * .038, .034, .100), (k * .054, .040, .135), (k * .058, .030, .190), (k * .058, .012, .232)], .0036, "metal", RIEN, 6, 0)
        p.bloc((k * .058, .010, .240), (.010, .012, .034), "encre", RIEN, ch=.003, neige=.1)


def fix_piste():
    """Butée à mors et talonnière à levier, sur plaques."""
    p = Piece()
    p.bloc((0, .0265, -.165), (.066, .012, .120), "encre", RIEN, ch=.003, neige=.2)
    p.bloc((0, .0265, .150), (.066, .012, .150), "encre", RIEN, ch=.003, neige=.2)
    p.bloc((0, .032, -.155), (.056, .004, .050), "metal", RIEN, ch=.001, neige=0)
    butee(p, "fixation")
    stop_skis(p)
    p.bloc((0, .052, .168), (.054, .042, .066), "fixation", RIEN, ch=.007, haut=(.8, .7), neige=.4)
    p.bloc((0, .044, .134), (.048, .014, .020), "metal", RIEN, ch=.003, neige=.1)
    p.bloc((0, .086, .196), (.034, .012, .076), "decor", RIEN, repere((0, 1, .42)), .004, (.85, .9), .3)
    return p


def butee(p, teinte):
    p.bloc((0, .048, -.236), (.056, .036, .058), teinte, RIEN, ch=.007, haut=(.74, .62), neige=.4)
    p.bloc((0, .070, -.232), (.030, .010, .030), "decor", RIEN, ch=.003, neige=.3)
    p.tube([(0, .052, -.262), (0, .052, -.276)], .013, "metal", RIEN, 10, .1)                    # molette de réglage
    for k in (-1, 1):
        p.bloc((k * .031, .050, -.198), (.014, .024, .036), "encre", RIEN, repere((0, 1, 0), (k * .45, 0, -1)), .004, neige=.2)


def fix_pivot():
    """Talonnière tournante : socle rond sous le talon, bras d'acier, corps dressé au-dessus."""
    p = Piece()
    p.bloc((0, .0265, -.175), (.070, .012, .130), "encre", RIEN, ch=.003, neige=.2)
    p.bloc((0, .032, -.155), (.056, .004, .050), "metal", RIEN, ch=.001, neige=0)
    butee(p, "fixation")
    k = 18 if Q > .6 else 8
    for r, y0, y1, t in ((.044, .021, .030, "encre"), (.036, .028, .0335, "metal")):
        p.rangs([[V([math.cos(TAU * a / k) * r, y, .085 + math.sin(TAU * a / k) * r]) for a in range(k)] for y in (y0, y1)], RIEN, t, .1)
    for s_ in (-1, 1):
        p.tube([(s_ * .040, .030, .085), (s_ * .047, .036, .120), (s_ * .040, .062, .150), (s_ * .020, .080, .158)], .0050, "metal", RIEN, 7, .1)
    p.bloc((0, .086, .166), (.040, .092, .034), "fixation", RIEN, repere((0, 1, .12)), .008, (.86, .8), .4)
    p.bloc((0, .092, .184), (.020, .070, .010), "encre", RIEN, repere((0, 1, .12)), .003, neige=.2)
    p.bloc((0, .046, .146), (.044, .016, .022), "encre", RIEN, ch=.004, neige=.1)
    stop_skis(p)
    return p


def fix_griffon():
    """Marker : butée triangulaire large, talonnière haute à fenêtre et long levier."""
    p = Piece()
    p.bloc((0, .0265, -.195), (.082, .012, .150), "encre", RIEN, ch=.004, haut=(.9, .9), neige=.2)
    p.bloc((0, .033, -.150), (.060, .004, .046), "metal", RIEN, ch=.001, neige=0)
    p.bloc((0, .050, -.232), (.078, .036, .066), "fixation", RIEN, ch=.009, haut=(.62, .55), neige=.4)
    p.bloc((0, .071, -.232), (.036, .008, .034), "decor", RIEN, ch=.003, neige=.2)
    for k in (-1, 1):
        p.bloc((k * .034, .050, -.190), (.016, .024, .040), "encre", RIEN, repere((0, 1, 0), (k * .45, 0, -1)), .004, neige=.2)
        p.bloc((k * .022, .066, .168), (.010, .076, .050), "fixation", RIEN, repere((0, 1, .20)), .003, (.7, .45), .3)
    p.bloc((0, .0265, .150), (.074, .012, .170), "encre", RIEN, ch=.004, haut=(.9, .96), neige=.2)
    p.bloc((0, .046, .140), (.046, .018, .026), "encre", RIEN, ch=.004, neige=.1)
    p.bloc((0, .096, .176), (.036, .112, .024), "fixation", RIEN, repere((0, 1, .24)), .005, (.72, .8), .3)
    p.bloc((0, .100, .163), (.020, .070, .012), "decor", RIEN, repere((0, 1, .24)), .003, (.8, 1), .1)
    stop_skis(p)
    return p


def fix_shift():
    """Salomon Shift : longue butée à ailes et leviers qui cache deux pointes, talonnière alpine."""
    p = Piece()
    p.bloc((0, .0265, -.200), (.076, .012, .175), "encre", RIEN, ch=.004, haut=(.92, .92), neige=.2)
    p.bloc((0, .034, -.142), (.062, .006, .040), "boucle", RIEN, ch=.002, neige=0)
    p.bloc((0, .044, -.225), (.050, .026, .080), "fixation", RIEN, ch=.006, haut=(.8, .8), neige=.4)
    p.bloc((0, .063, -.214), (.036, .016, .046), "decor", RIEN, repere((0, 1, .10)), .005, (.85, .8), .3)
    p.bloc((0, .046, -.285), (.034, .008, .060), "boucle", RIEN, repere((0, 1, .35)), .003, (.7, 1), .3)
    for k in (-1, 1):
        p.bloc((k * .037, .048, -.188), (.016, .030, .060), "fixation", RIEN, repere((0, 1, 0), (k * .35, 0, -1)), .005, (.7, .8), .3)
        p.tube([(k * .040, .052, -.176), (k * .026, .052, -.176)], .0036, "metal", RIEN, 6, 0)
    p.bloc((0, .0265, .150), (.070, .012, .160), "encre", RIEN, ch=.003, neige=.2)
    p.bloc((0, .058, .172), (.052, .052, .062), "fixation", RIEN, ch=.009, haut=(.72, .6), neige=.4)
    p.bloc((0, .044, .136), (.046, .014, .020), "metal", RIEN, ch=.003, neige=.1)
    p.bloc((0, .096, .196), (.030, .010, .084), "decor", RIEN, repere((0, 1, .55)), .004, (.8, .9), .3)
    stop_skis(p)
    return p


def fix_rando():
    """À inserts : deux mâchoires à pointes devant, une petite tour à deux broches derrière."""
    p = Piece()
    p.bloc((0, .0255, -.180), (.056, .008, .100), "fixation", RIEN, ch=.003, haut=(.8, .9), neige=.2)
    for k in (-1, 1):
        p.bloc((k * .036, .044, -.172), (.014, .042, .026), "fixation", RIEN, repere((-k * .10, 1, 0)), .004, (.7, .8), .3)
        p.tube([(k * .034, .054, -.172), (k * .022, .054, -.172)], .0040, "metal", RIEN, 6, 0)
        p.tube([(k * .012, .056, .136), (k * .012, .056, .162)], .0030, "metal", RIEN, 6, 0)
        p.bloc((k * .024, .034, -.200), (.018, .010, .036), "decor", RIEN, ch=.002, neige=.2)
    p.bloc((0, .036, -.246), (.026, .008, .070), "fixation", RIEN, repere((0, 1, .28)), .003, (.7, .9), .3)      # levier de blocage
    p.bloc((0, .0255, .176), (.050, .008, .110), "fixation", RIEN, ch=.003, neige=.2)
    p.bloc((0, .050, .176), (.042, .046, .044), "fixation", RIEN, ch=.007, haut=(.8, .75), neige=.4)
    p.bloc((0, .077, .170), (.032, .008, .040), "decor", RIEN, repere((0, 1, -.15)), .003, neige=.3)             # cale de montée
    stop_skis(p)
    return p


def baton(rondelle, mousse, tete=1.0):
    """`tete` : ampleur du pommeau ; `mousse` : longue poignée de randonnée et serrage de réglage."""
    p = Piece()
    m = max(int(12 * Q), 4)
    rond = lambda y, r, z=0.0, e=1.0: [V([math.cos(TAU * j / m) * r, y, z + math.sin(TAU * j / m) * r * e]) for j in range(m)]
    p.rangs([rond(.074 + .010 * (tete - 1), .008), rond(.072 + .008 * (tete - 1), .0175 * tete, -.002, 1.15), rond(.064, .0205 * tete, -.003, 1.2), rond(.054, .0175, -.001, 1.1), rond(.034, .0145), rond(.022, .0160), rond(.010, .0140), rond(-.004, .0160), rond(-.018, .0140), rond(-.032, .0160),
             rond(-.046, .0150), rond(-.052, .0195), rond(-.060, .0195), rond(-.066, .0110)], RIEN, "encre", .3)
    p.bloc((0, .0745, 0), (.014, .005, .018), "decor", RIEN, ch=.002, neige=0)
    # Tube conique, bagues de couleur
    fut = [(-.062, .0092), (-.12, .0091), (-.125, .0092), (-.30, .0089), (-.305, .0088), (-.66, .0080), (-.665, .0081), (-.73, .0080), (-.735, .0079), (-1.00, .0062)]
    p.rangs([rond(y, r) for y, r in fut], RIEN, lambda i, j: ("ski", "decor", "decor", "ski", "ski", "decor", "decor", "ski", "ski")[i], 0)
    if mousse:
        boudins = [rond(-.072 - .0215 * i - d, r) for i in range(6) for d, r in ((0, .0125), (.006, .0155), (.015, .0155))] if tete > 1 else [rond(-.072, .0150), rond(-.20, .0145)]
        p.rangs([rond(-.066, .012)] + boudins + [rond(-.206, .0100)], RIEN, "mousse", .3)
        p.rangs([rond(-.455, .0090), rond(-.460, .0125), rond(-.495, .0125), rond(-.50, .0085)], RIEN, "encre", .2)
        p.bloc((.014, -.478, 0), (.008, .036, .016), "encre", RIEN, ch=.002, neige=.1)
    # Rondelle : moyeu, couronne ajourée, bras
    p.rangs([rond(-.945, .008), rond(-.950, .013), rond(-.972, .013), rond(-.978, .008)], RIEN, "decor", .3)
    k = 20 if Q > .6 else 8
    c = [V([math.cos(a) * rondelle, -.962 + .004 * math.cos(4 * a), math.sin(a) * rondelle]) for a in np.linspace(0, TAU, k + 1)]
    p.tube(c, .0036, "decor", RIEN, 5, 1, front=(0, 1, 0))
    for a in range((5 if rondelle > .03 else 4) if Q > .6 else 2):
        x = a * TAU / (5 if rondelle > .03 else 4)
        d = V([math.cos(x), 0, math.sin(x)])
        p.tube([d * .010 + V([0, -.960, 0]), d * (rondelle - .001) + V([0, -.960, 0])], .0050, "decor", RIEN, 5, 1, plat=.6, front=(0, 1, 0))
    p.rangs([rond(-1.000, .0068), rond(-1.024, .0050), rond(-1.042, .0016)], RIEN, "metal", 0)
    # Dragonne : passe autour du poignet, côté paume
    if Q < .6:
        return p
    boucle = [V([.018 * math.sin(a), .058 - .064 * (1 - math.cos(a)) / 2, .014 + .070 * (1 - math.cos(a)) / 2]) for a in np.linspace(.15, TAU - .15, 13)]
    p.tube(boucle, .0085, "encre", RIEN, 5, 0, plat=.28, front=(1, .2, 0))
    return p


def snowboard(a):
    p = Piece()
    # spatules : longueurs, relevés, cambre, carré du bout
    nez, releve, cambre, bout = {"libtech_skate_banana": ((.20, .20), (.23, .23), -.004, 3.0), "capita_doa": ((.20, .20), (.28, .28), .004, 2.5),
                                 "nitro_team": ((.22, .19), (.26, .22), .004, 2.1)}.get(a["id"], ((.21, .20), (.26, .24), .003, 2.3))
    planche(p, a["dimensions"], nez, releve, .016, cambre, bout=bout)
    return p


def fix_snowboard():
    p = Piece()
    for z, a in ((-.28, .26), (.28, -.10)):
        c, s = math.cos(a), math.sin(a)
        b = V([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        at = lambda x, y, zz: V([0, 0, z]) + b @ V([x, y, zz])
        p.bloc(at(0, .025, 0), (.250, .014, .105), "encre", RIEN, b, .005)
        p.bloc(at(-.128, .150, 0), (.016, .200, .092), "encre", RIEN, b @ repere((.20, 1, 0)), .006, (1, .72))
        for k in (-1, 1):
            p.bloc(at(-.045, .055, k * .057), (.150, .055, .008), "encre", RIEN, b, .003, (.7, 1))
        for x, y in ((.085, .092), (-.020, .160)):
            arc = [at(x - .012 * (1 - abs(t)), y * (1 - .62 * abs(t) ** 2.5), t * .060) for t in np.linspace(-1, 1, 9)]
            p.tube(arc, .017, "encre", RIEN, 6, .4, plat=.28, front=b @ V([.6, 1, 0]))
            p.bloc(at(x, y * .72, -.058), (.036, .022, .012), "boucle", RIEN, b, .003)
    return p


# ------------------------------------------------------------------ export

vers_b = lambda q: (q[0], -q[2], q[1])


def rayons(n):
    d = []
    for i in range(n):
        y = 1 - 2 * (i + .5) / n
        a = i * 2.399963
        r = math.sqrt(1 - y * y)
        d.append(V([r * math.cos(a), y, r * math.sin(a)]))
    return d


RAYONS = rayons(48)


def ombres(pieces, portee=.22):
    """Ombre de contact par sommet : part du ciel bouchée par le corps lui-même."""
    pts, faces = [], []
    for p in pieces:
        n = len(pts)
        pts += [tuple(q) for q in p.v]
        faces += [tuple(i + n for i in f[0]) for f in p.f]
    arbre = BVHTree.FromPolygons(pts, faces)
    for p in pieces:
        nor = [np.zeros(3) for _ in p.v]
        for idx, *_ in p.f:
            a, b, c = (p.v[i] for i in idx[:3])
            n = np.cross(b - a, c - a)
            for i in idx:
                nor[i] += n
        ao = []
        for q, n in zip(p.v, nor):
            n = unit(n)
            o = Vector(q + n * .004)
            libre = tot = 0.0
            for d in RAYONS:
                c = d.dot(n)
                if c < .1:
                    continue
                k = c * (1.25 if d[1] > 0 else .75)
                tot += k
                h = arbre.ray_cast(o, Vector(d), portee)
                libre += k * (1 if h[0] is None else (h[3] / portee) ** .7)
            ao.append(libre / max(tot, 1e-6))
        p.ao = ao


def construire(nom, p, arm=None, facette=.05):
    me = bpy.data.meshes.new(nom)
    me.from_pydata([vers_b(q) for q in p.v], [], [f[0] for f in p.f])
    me.update()
    uv = me.uv_layers.new(name="Teinte").data
    r1, r2 = (me.uv_layers.new(name=n).data for n in ("Repos1", "Repos2"))
    uv = me.uv_layers["Teinte"].data
    col = me.color_attributes.new("Ombre", "FLOAT_COLOR", "CORNER").data
    for poly, (_, slot, neige) in zip(me.polygons, p.f):
        for li in poly.loop_indices:
            i = me.loops[li].vertex_index
            v = min(p.o[i] * (.50 + .55 * p.ao[i]), 1.4) / 1.5
            uv[li].uv = ((slot + .5) / 32, 1 - p.ao[i])          # l'export retourne v
            r1[li].uv, r2[li].uv = (p.v[i][0], 1 - p.v[i][1]), (p.v[i][2], 0)
            lin = v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
            col[li].color = (lin, lin, lin, neige)
    # Lissé, avec des arêtes franches au-delà de 48°.
    for poly in me.polygons:
        poly.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(48))
    coin = np.array([tuple(n.vector) for n in me.corner_normals])
    out = np.zeros_like(coin)
    for poly in me.polygons:
        fn = np.array(poly.normal)
        for li in poly.loop_indices:
            out[li] = unit(coin[li] * (1 - facette) + fn * facette)
    me.normals_split_custom_set(out.tolist())
    ob = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(ob)
    if arm:
        for os in JOINTS:
            ob.vertex_groups.new(name=os)
        for i, w in enumerate(p.w):
            for os, k in w.items():
                ob.vertex_groups[os].add([i], k, "REPLACE")
        ob.parent = arm
        ob.modifiers.new("Os", "ARMATURE").object = arm
    n = sum(len(f[0]) - 2 for f in p.f)
    print(f"  {nom:12s} {n:6d} triangles")
    return n


def armature():
    data = bpy.data.armatures.new("Os")
    ob = bpy.data.objects.new("Os", data)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    for nom, q in JOINTS.items():
        b = data.edit_bones.new(nom)
        b.head = vers_b(q)
        b.tail = vers_b(V(q) + V([0, .05, 0]))
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def exporter(fichier, finesse):
    global Q
    Q = finesse
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = armature()
    corps = {"Veste" + g: veste(g) for g in ("", "Sobre", "Course", "Ample", "Rando")}
    corps.update({"Pantalon" + g: pantalon(g) for g in ("", "Sobre", "Course", "Ample", "Rando")})
    corps.update({"Chaussures" + g: chaussures(g) for g in ("Piste", "Freeride", "Rando", "Shadow", "Cabrio")})
    corps.update({"Gants" + g: gants(g) for g in ("", "Heli", "Course", "Fin", "Moufle")})
    corps.update({"Casque" + g: casque(g) for g in ("Vantage", "Lisse", "Redster", "Obex", "Grid")})
    corps.update({"Masque" + g: masque(g) for g in MASQUES})
    corps.update({"Sac" + g: sac(g) for g in SACS})
    corps.update({"Tete": tete(), "TourDeCou": tour_de_cou()})
    base = ("Veste", "Pantalon", "ChaussuresFreeride", "Gants", "CasqueVantage", "Masque", "Sac", "Tete", "TourDeCou")
    communs = [corps[n] for n in base]
    # L'ombre d'une variante se calcule avec les voisines de la tenue de base ; celle-ci en dernier, pour finir juste
    for n, p in corps.items():
        if n not in base:
            famille = next(b for b in ("Veste", "Pantalon", "Chaussures", "Gants", "Casque", "Masque", "Sac") if n.startswith(b))
            voisines = {"Veste": ("Pantalon", "TourDeCou"), "Pantalon": ("Veste", "ChaussuresFreeride"), "Chaussures": ("Pantalon",), "Gants": ("Veste",),
                        "Casque": ("Masque", "Tete", "TourDeCou"), "Masque": ("CasqueVantage", "Tete"), "Sac": ("Veste",)}[famille]
            ombres([p] + [corps[v] for v in voisines])
    ombres(communs)
    total = 0
    for n, p in corps.items():
        total += construire(n, p, arm) * (n in base)
    familles = {f["id"]: f["articles"] for f in json.loads(CATALOGUE.read_text(encoding="utf-8"))["familles"]}
    pieces = [(a["id"], ski(a), 0) for a in familles["ski"]] + [(a["id"], snowboard(a), 0) for a in familles["snowboard"]]
    pieces += [("FixPiste", fix_piste(), 0), ("FixPivot", fix_pivot(), 2), ("FixRando", fix_rando(), 0), ("FixGriffon", fix_griffon(), 0), ("FixShift", fix_shift(), 0), ("FixPlanche", fix_snowboard(), 0), ("BatonPiste", baton(.027, False), 0), ("BatonLarge", baton(.0375, False), 2), ("BatonRando", baton(.0375, True), 0), ("BatonCourse", baton(.030, False, 1.18), 0), ("BatonBoudins", baton(.0375, True, 1.12), 0)]
    pieces[0] = pieces[0][:2] + (2,)
    for nom, p, fois in pieces:
        ombres([p], .10)
        total += construire(nom, p, None) * fois
    print(f"{fichier} : {total} triangles pour un skieur équipé")
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / fichier), export_format="GLB", export_yup=True, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_texcoords=True, export_normals=True,
                              export_animations=False, export_skins=True, export_def_bones=False, export_morph=False)


if __name__ == "__main__":
    exporter("skieur.glb", 1.0)
    exporter("skieur_leger.glb", .10)
