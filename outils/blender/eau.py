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


def hull(points):
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    res = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in set(res["geom_interior"]) | set(res["geom_unused"]) if isinstance(v, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.16, verts=bm.verts, edges=bm.edges)
    return bm


def chamfer(bm, width):
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=width, segments=1, profile=0.5, affect="EDGES")
    bmesh.ops.triangulate(bm, faces=bm.faces)


def split(bm, amount, seed, longest=0.38):
    """Casse les grandes faces en éclats : la pierre n'est jamais lisse."""
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > longest], cuts=1, use_grid_fill=False)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for v in bm.verts:
        v.co += noise.noise_vector(v.co * 2.6 + Vector((seed, 0, 0))) * amount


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
    r = random.Random(seed)
    pts = []
    for _ in range(17):
        d = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
        d *= r.uniform(0.82, 1.08)
        pts.append(Vector((d.x * sx, d.y * sy, max(d.z, -0.35) * sz)))
    p = Piece()
    bm = hull(pts)
    chamfer(bm, 0.045)
    split(bm, 0.050, seed)
    split(bm, 0.030, seed + 40, 0.24)
    dark, light = mix(PAL["STONE"], PAL["INK"], 0.52), mix(PAL["STONE"], PAL["WOOD_NEW"], 0.16)

    def stone(co, n):
        h = min(max((co.z / sz + 0.35) / 1.2, 0), 1)
        t = 0.25 + 0.55 * h + 0.35 * noise.noise(co * 1.7 + Vector((seed, 3, 0)))
        c = mix(dark, light, min(max(t, 0), 1))
        wet = 0.62 if co.z < sz * 0.12 else 1.0     # ligne d'eau : pierre mouillée
        return (*[x * wet for x in c], 0.0 if co.z < sz * 0.15 else 1.0)
    p.add(bm, stone)
    # Paquet de neige taillé, posé sur le dessus et débordant d'un côté.
    lean = Vector((r.uniform(-0.12, 0.12) * sx, r.uniform(-0.12, 0.12) * sy, 0))
    top = [q for q in pts if q.z > 0.30 * sz]
    if len(top) > 3:
        cap = [Vector((q.x * 0.93, q.y * 0.93, q.z + 0.02)) + lean * 0.6 for q in top]
        cap += [Vector((q.x * 0.72, q.y * 0.72, q.z + 0.13 + r.uniform(0, 0.12))) + lean for q in top]
        cm = hull(cap)
        bmesh.ops.triangulate(cm, faces=cm.faces)
        for _ in range(3):
            split(cm, 0.012, seed, 0.16)
            bmesh.ops.smooth_vert(cm, verts=cm.verts, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        lit, half = PAL["SNOW_LIT"], PAL["SNOW_HALF"]
        p.add(cm, lambda co, n: (*mix(half, lit, min(max(0.35 + n.z * 0.7, 0), 1)), 1.0), True)
    p.save(name)


def ice(name, seed, sx, sy, sz, count=13):
    r = random.Random(seed)
    pts = [Vector((r.uniform(-1, 1) * sx, r.uniform(-1, 1) * sy, s * sz * r.uniform(0.75, 1))) for s in (-1, 1) for _ in range(count)]
    bm = hull(pts)
    chamfer(bm, min(sx, sz) * 0.09)
    deep, lit = (0.10, 0.47, 0.62), (0.70, 0.93, 0.95)
    p = Piece()
    p.add(bm, lambda co, n: (*mix(deep, lit, min(max(0.45 + 0.4 * n.z + 0.35 * noise.noise(co * 3 + Vector((seed, 0, 0))), 0), 1)), 1.0 if n.z > 0.6 else 0.0))
    p.save(name)


def floe(name, seed, sx, sy, thick):
    """Dalle de glace cassée : contour irrégulier, chant biseauté, dessus à peine bosselé."""
    r = random.Random(seed)
    n = r.randint(8, 11)
    ring = []
    for i in range(n):
        a = math.tau * (i + r.uniform(-0.28, 0.28)) / n
        k = r.uniform(0.78, 1.06)
        ring.append((math.cos(a) * sx * k, math.sin(a) * sy * k))
    bm = bmesh.new()
    rows = [[bm.verts.new((x * k, y * k, z + r.uniform(-0.006, 0.006))) for x, y in ring]
            for k, z in ((0.90, -thick), (0.99, -thick * 0.35), (1.0, thick * 0.35), (0.95, thick * 0.62), (0.55, thick * 0.66))]
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    mid = bm.verts.new((0, 0, thick * 0.66))
    for i in range(n):
        bm.faces.new((rows[-1][i], rows[-1][(i + 1) % n], mid))
    bm.faces.new(list(reversed(rows[0])))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    p = Piece()
    p.add(bm, lambda co, n: (*mix((0.16, 0.55, 0.68), (0.66, 0.90, 0.93), min(max(0.35 + 0.35 * n.z + 0.4 * co.z / thick, 0), 1)), 1.0 if n.z > 0.6 else 0.0))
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
        lean, sides, rows = r.uniform(-0.05, 0.05), 6, []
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
        p.add(bm, lambda co, n, l=l: (*mix((0.80, 0.95, 0.97), (0.22, 0.62, 0.74), min(max(-co.z / l, 0), 1)), 0.0))
    p.save(name)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
OUT.mkdir(parents=True, exist_ok=True)
rock("rocher_1", 4, 0.62, 0.50, 0.62)
rock("rocher_2", 9, 0.85, 0.55, 0.44)
rock("rocher_3", 15, 0.46, 0.44, 0.80)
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