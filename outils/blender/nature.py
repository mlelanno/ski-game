"""Fabrique la végétation et les rochers du jeu.

blender --background --factory-startup --python outils/blender/nature.py -- [filtre] [--planche dossier [--pres]] [--sans-export]
Écrit game/assets/models/nature/<nom>.glb (niveaux L0, L1, L2) et volumes.json (volumes durs de chaque modèle).
`--planche` dessine chaque modèle sous six angles (face, côté, dos, autre côté, dessus, dessous), puis L1 et L2.
"""
from __future__ import annotations

import json
import math
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

import bpy  # noqa: E402

import arbres  # noqa: E402
import sousbois  # noqa: E402
from taille import NATURE, clear_scene, peintures, save_glb  # noqa: E402

LODS = (0, 1, 2)
PRES = "--pres" in sys.argv
PAR_PLANCHE = 2 if PRES else 4


def build(name: str, lod: int):
    return arbres.make_tree(name, lod) if name in arbres.TREES else sousbois.make(name, lod)


def rock_layer(name: str) -> str:
    return next((k for k in sousbois.ROCKS if k in name), "grauwacke")


def sheet(names: list[str], parts: dict, path: Path) -> None:
    """Une ligne par modèle : six angles du niveau 0, puis les niveaux 1 et 2."""
    clear_scene()
    scene = bpy.context.scene
    y0, wide = 0.0, (4 if PRES else 8) * 1.15
    for name in names:
        mats = peintures("lumiere", rock_layer(name))
        ob = [parts[name][k].export(f"{name}_{k}", mats) for k in LODS]
        size = max(max(ob[0].dimensions), 0.3)
        y0 -= 1.12
        mid = [(min(c[i] for c in ob[0].bound_box) + max(c[i] for c in ob[0].bound_box)) / 2 for i in range(3)]
        if PRES:   # deux vues du niveau 0, puis les niveaux 1 et 2, en grand
            views = [(ob[0], (0, 0, 20)), (ob[0], (0, 0, 200)), (ob[1], (0, 0, 20)), (ob[2], (0, 0, 20))]
        else:
            views = [(ob[0], (0, 0, a)) for a in (0, 90, 180, 270)] + [(ob[0], (90, 0, 0)), (ob[0], (-90, 0, 0)), (ob[1], (0, 0, 0)), (ob[2], (0, 0, 0))]
        for i, (source, turn) in enumerate(views):
            o = bpy.data.objects.new("vue", source.data)
            scene.collection.objects.link(o)
            o.rotation_euler = [math.radians(a) for a in turn]
            o.scale = (1 / size,) * 3
            bpy.context.view_layer.update()
            c = o.matrix_world.to_3x3() @ __import__("mathutils").Vector(mid)
            o.location = (0.58 + i * 1.15 - c.x, -c.y, y0 + 0.55 - c.z)
        for o in ob:
            bpy.data.objects.remove(o)
    sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    sun.data.energy, sun.data.color, sun.data.angle = 3.6, (1, 0.94, 0.84), 0.01
    sun.rotation_euler = (math.radians(52), 0, math.radians(-38))
    scene.collection.objects.link(sun)
    scene.world = scene.world or bpy.data.worlds.new("ciel")
    back = scene.world.node_tree.nodes["Background"]
    back.inputs[0].default_value, back.inputs[1].default_value = (0.42, 0.55, 0.80, 1), 0.75
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    w = 2000
    h = int(w * -y0 / wide)
    cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", max(wide, -y0), 60
    cam.location, cam.rotation_euler = (wide / 2, -20, y0 / 2), (math.pi / 2, 0, 0)
    r = scene.render
    r.engine, r.resolution_x, r.resolution_y, r.film_transparent = "CYCLES", w, h, False
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.device = 24, False, "CPU"
    scene.cycles.max_bounces, scene.cycles.transparent_max_bounces = 2, 24
    scene.view_settings.view_transform = "Standard"
    r.image_settings.file_format, r.filepath = "JPEG", str(path)
    bpy.ops.render.render(write_still=True)


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder, write = None, "--sans-export" not in args
    if "--planche" in args:
        i = args.index("--planche")
        folder = Path(args[i + 1])
        del args[i:i + 2]
    args = [a for a in args if not a.startswith("--")]
    names = [n for n in [*arbres.TREES, *sousbois.MODELS] if not args or any(a in n for a in args)]
    book_path = NATURE / "volumes.json"
    book = json.loads(book_path.read_text(encoding="utf-8")) if book_path.exists() else {}
    t0, parts = time.time(), {}
    for name in names:
        clear_scene()
        p = parts[name] = [build(name, k) for k in LODS]
        book[name] = p[0].solids
        if write:
            save_glb(NATURE / f"{name}.glb", {f"L{k}": p[k] for k in LODS})
        print(f"MODELE {name:22s} L0 {p[0].tris:5d}  L1 {p[1].tris:5d}  L2 {p[2].tris:4d}  volumes {len(p[0].solids)}", flush=True)
    if write:
        rows = (f'"{k}": {json.dumps([list(map(lambda v: v if isinstance(v, str) else float(v), s)) for s in book[k]])}' for k in sorted(book) if k in arbres.TREES or k in sousbois.MODELS)
        book_path.write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8", newline="\n")
    print(f"{len(names)} modèles en {time.time() - t0:.0f} s", flush=True)
    if folder:
        folder.mkdir(parents=True, exist_ok=True)
        for i in range(0, len(names), PAR_PLANCHE):
            group = names[i:i + PAR_PLANCHE]
            sheet(group, parts, folder / f"{i // PAR_PLANCHE:02d}_{group[0]}.jpg")


main()
