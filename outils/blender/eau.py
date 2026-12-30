"""Modèles de l'eau : rochers de torrent, blocs et plaques de glace, stalactites.

Usage : blender --background --factory-startup --python outils/blender/eau.py
Couleurs de sommets : rgb = pigment (avec ombre de contact peinte), a = aptitude à porter la neige.
"""
import math
import random
import re
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector, noise

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "assets" / "models" / "eau"
_txt = (ROOT / "game" / "core" / "palette.gd").read_text(encoding="utf-8")
PAL = {n: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) for n, h in re.findall(r'const (\w+) := Color\("([0-9a-f]{6})"\)', _txt)}


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def lump(seed, sx, sy, sz, cuts, rough, level=4):
    """Bloc roulé : boule irrégulière, quelques cassures adoucies, puis grain à trois échelles."""
    r = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=level, radius=1.0)
    planes = []
    for _ in range(cuts):
        d = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 0.8))).normalized()
        planes.append((d, r.uniform(0.62, 0.88)))
    at = Vector((seed * 7.3, 0, 0))
    for v in bm.verts:
        p = v.co.normalized()
        p = p * (1.0 + 0.20 * noise.noise(p * 1.1 + at))
        for d, far in planes:
            over = p.dot(d) - far
            if over > -0.06:                        # raccord arrondi, jamais une arête vive
                p = p - d * (over if over > 0.06 else (over + 0.06) ** 2 / 0.24)
        p = p * (1.0 + rough * (noise.noise(p * 3.1 + at) + 0.45 * noise.noise(p * 7.0 + at) + 0.2 * noise.noise(p * 15.0 + at)))
        v.co = (p.x * sx, p.y * sy, p.z * sz)
    bm.normal_update()
    return bm


class Piece:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def add(self, bm, paint, soft=False):
        bm.normal_update()
        if soft:                                    # sommets partagés : normales lissées
            k = len(self.v)
            bm.verts.index_update()
            self.v += [v.co.copy() for v in bm.verts]
            self.c += [paint(v.co, v.normal) for v in bm.verts]
            self.f += [tuple(k + v.index for v in f.verts) for f in bm.faces]
            bm.free()
            return
        for f in bm.faces:
            k = len(self.v)
            self.v += [v.co.copy() for v in f.verts]
            self.f.append(tuple(range(k, k + len(f.verts))))
            self.c += [paint(v.co, f.normal) for v in f.verts]
        bm.free()

    def save(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.c):
            # Le jeu lit la valeur telle quelle : on écrit les pigments sans conversion.
            col.data[i].color = c
        me.color_attributes.active_color = col
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), use_selection=True, export_yup=True, export_materials="NONE",
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=True)
        print("MODELE", name, len(self.f))
        bpy.data.objects.remove(ob)


def rock(name, seed, sx, sy, sz):
    p = Piece()
    bm = lump(seed, sx, sy, sz, 5, 0.055)
    dark, light = (0.20, 0.20, 0.21), (0.40, 0.385, 0.37)

    def stone(co, n):
        t = 0.5 + 0.55 * noise.noise(co * 2.3 + Vector((seed, 3, 0))) + 0.25 * noise.noise(co * 9.0 + Vector((seed, 9, 0)))
        c = mix(dark, light, min(max(t, 0), 1))
        wet = 0.60 + 0.40 * min(max((co.z / sz - 0.05) / 0.18, 0), 1)     # ligne d'eau : pierre mouillée
        return (*[x * wet for x in c], 0.0 if co.z < sz * 0.15 else 1.0)
    # Coussin de neige : la peau du rocher, gonflée là où elle est assez plate, et rentrée dessous ailleurs.
    snow = bm.copy()
    snow.normal_update()
    lift = {}
    for v in snow.verts:
        k = min(max((v.normal.z - 0.42 + 0.15 * noise.noise(v.co * 2.0 + Vector((0, seed, 0)))) / 0.45, 0), 1) * min(max((v.co.z / sz - 0.22) / 0.25, 0), 1)
        lift[v] = k * k * (3 - 2 * k)
    bare = [v for v in snow.verts if all(lift[o] <= 0 for e in v.link_edges for o in e.verts)]
    for v, k in lift.items():
        v.co += Vector((0, 0, 0.13 * k)) - v.normal * 0.03 * (1 - k)
    bmesh.ops.delete(snow, geom=bare, context="VERTS")
    p.add(bm, stone, True)
    lit, half = PAL["SNOW_LIT"], PAL["SNOW_HALF"]
    if snow.faces:
        p.add(snow, lambda co, n: (*mix(half, lit, min(max(0.35 + n.z * 0.7, 0), 1)), 1.0), True)
    else:
        snow.free()
    p.save(name)


def ice(name, seed, sx, sy, sz):
    deep, lit = (0.10, 0.47, 0.62), (0.70, 0.93, 0.95)
    p = Piece()
    p.add(lump(seed, sx, sy, sz, 9, 0.025), lambda co, n: (*mix(deep, lit, min(max(0.45 + 0.4 * n.z + 0.35 * noise.noise(co * 3 + Vector((seed, 0, 0))), 0), 1)), min(max(n.z * 4 - 2, 0), 1)), True)
    p.save(name)


def floe(name, seed, sx, sy, thick):
    """Dalle de glace cassée : contour irrégulier, chant biseauté, dessus à peine bosselé."""
    r = random.Random(seed)
    n = r.randint(6, 8)
    corner = []
    for i in range(n):
        a = math.tau * (i + r.uniform(-0.28, 0.28)) / n
        k = r.uniform(0.78, 1.06)
        corner.append(Vector((math.cos(a) * sx * k, math.sin(a) * sy * k, 0)))
    ring = []                                           # côtés cassés net, coins émoussés, bord grignoté
    for i in range(n):
        a, b, c = corner[i - 1], corner[i], corner[(i + 1) % n]
        for t in (-0.42, -0.26, -0.10, 0.10, 0.26, 0.42):
            q = b.lerp(a if t < 0 else c, abs(t)) + (a + c - 2 * b) * (0.055 if abs(t) < 0.2 else 0)
            q *= 1.0 + 0.05 * noise.noise(q * 3.0 + Vector((seed, 0, 0)))
            ring.append((q.x, q.y))
    n = len(ring)
    bm = bmesh.new()
    rows = [[bm.verts.new((x * k, y * k, z + 0.10 * thick * noise.noise(Vector((x * k * 2.5, y * k * 2.5, seed))))) for x, y in ring]
            for k, z in ((0.90, -thick), (0.985, -thick * 0.55), (1.0, thick * 0.1), (0.985, thick * 0.50), (0.955, thick * 0.64), (0.90, thick * 0.66), (0.5, thick * 0.66))]
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    mid = bm.verts.new((0, 0, thick * 0.66))
    for i in range(n):
        bm.faces.new((rows[-1][i], rows[-1][(i + 1) % n], mid))
    bm.faces.new(list(reversed(rows[0])))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    p = Piece()
    p.add(bm, lambda co, n: (*mix((0.16, 0.55, 0.68), (0.66, 0.90, 0.93), min(max(0.35 + 0.35 * n.z + 0.4 * co.z / thick, 0), 1)), 1.0 if n.z > 0.6 else 0.0), True)
    p.save(name)


def icicles(name, seed, count, span, length):
    r = random.Random(seed)
    p = Piece()
    for i in range(count):
        x = (i + r.uniform(0.2, 0.8)) / count * span - span / 2
        l = length * r.uniform(0.25, 1.0) * (0.55 + 0.45 * math.cos(x / span * 2.6))
        w = 0.030 + l * 0.055
        bm = bmesh.new()
        rings = [(0.06, 1.25), (-l * 0.18, 1.0), (-l * 0.45, 0.68), (-l * 0.55, 0.74), (-l * 0.8, 0.34)]
        lean, sides, rows = r.uniform(-0.05, 0.05), 9, []
        for z, k in rings:
            a0 = r.uniform(0, 0.5)
            rows.append([bm.verts.new((x + lean * -z + math.cos(a0 + math.tau * j / sides) * w * k * r.uniform(0.85, 1.1),
                                       math.sin(a0 + math.tau * j / sides) * w * k, z)) for j in range(sides)])
        tip = bm.verts.new((x + lean * l, 0, -l))
        for a, b in zip(rows, rows[1:]):
            for j in range(sides):
                bm.faces.new((a[j], b[j], b[(j + 1) % sides], a[(j + 1) % sides]))
        for j in range(sides):
            bm.faces.new((rows[-1][j], tip, rows[-1][(j + 1) % sides]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bm.faces[0].normal.dot(bm.faces[0].calc_center_median() - Vector((x, 0, bm.faces[0].calc_center_median().z))) < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        p.add(bm, lambda co, n, l=l: (*mix((0.80, 0.95, 0.97), (0.22, 0.62, 0.74), min(max(-co.z / l, 0), 1)), 0.0), True)
    p.save(name)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
OUT.mkdir(parents=True, exist_ok=True)
rock("rocher_1", 4, 0.62, 0.50, 0.62)
rock("rocher_2", 9, 0.85, 0.55, 0.44)
rock("rocher_3", 15, 0.70, 0.52, 0.48)
rock("rocher_4", 23, 1.05, 0.72, 0.55)
rock("rocher_5", 31, 0.58, 0.74, 0.40)
ice("bloc_1", 2, 0.42, 0.34, 0.26)
ice("bloc_2", 7, 0.30, 0.42, 0.34)
floe("plaque_1", 11, 1.00, 0.80, 0.13)
floe("plaque_2", 17, 0.70, 0.90, 0.11)
floe("plaque_3", 21, 1.20, 0.85, 0.14)
icicles("stalactites_1", 3, 7, 1.3, 0.75)
icicles("stalactites_2", 8, 9, 1.6, 0.50)
icicles("stalactites_3", 13, 11, 2.6, 2.4)