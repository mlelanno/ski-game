"""Fabrique la végétation et les rochers du jeu.

blender --background --factory-startup --python outils/blender/nature.py -- [filtre] [--planche dossier]
Écrit game/assets/models/nature/<nom>.glb ; `--planche` dessine en plus une planche de contrôle par famille.
"""
from __future__ import annotations

import math
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

import bpy  # noqa: E402

import arbres  # noqa: E402
import sousbois  # noqa: E402
from taille import clear_scene, save_glb  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "game/assets/models/nature"


def build(name: str, lod: int):
    return arbres.make_tree(name, lod) if name in arbres.TREES else sousbois.make(name, lod)


def material() -> bpy.types.Material:
    """Peinture de contrôle : couleur de sommet, dessous des palmes assombri."""
    m = bpy.data.materials.new("controle")
    n, l = m.node_tree.nodes, m.node_tree.links
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    col, geo, mix_ = n.new("ShaderNodeVertexColor"), n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeMixRGB")
    col.layer_name = "Couleur"
    mix_.blend_type = "MULTIPLY"
    mix_.inputs[2].default_value = (0.30, 0.38, 0.55, 1)
    l.new(geo.outputs["Backfacing"], mix_.inputs[0])
    l.new(col.outputs[0], mix_.inputs[1])
    l.new(mix_.outputs[0], bsdf.inputs["Base Color"])
    return m


def sheet(names: list[str], path: Path, lods=(0, 1)) -> None:
    clear_scene()
    scene = bpy.context.scene
    mat = material()
    x, tall = 0.0, 0.0
    for name in names:
        for lod in lods:
            t = build(name, lod)
            ob = t.export(f"{name}_{lod}")
            ob.data.materials.append(mat)
            wide = max(ob.dimensions.x, 0.6) * 1.1
            ob.location.x = x + wide / 2
            x += wide
            tall = max(tall, ob.dimensions.z)
    ground = bpy.data.meshes.new("sol")
    ground.from_pydata([(-99, -40, 0), (x + 99, -40, 0), (x + 99, 60, 0), (-99, 60, 0)], [], [(0, 1, 2, 3)])
    g = bpy.data.objects.new("sol", ground)
    scene.collection.objects.link(g)
    white = bpy.data.materials.new("neige")
    white.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.88, 0.95, 1)
    ground.materials.append(white)
    sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1, 0.92, 0.78), 0.02
    sun.rotation_euler = (math.radians(58), 0, math.radians(-42))
    scene.collection.objects.link(sun)
    world = scene.world or bpy.data.worlds.new("ciel")
    scene.world = world
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.50, 0.95, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    w, h = 1900, int(min(max(1900 * (tall * 1.15) / x, 420), 1100))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(x, tall * 1.15 * w / h)
    cam.location = (x / 2, -60 * math.cos(0.16), tall * 0.48 + 60 * math.sin(0.16))
    cam.rotation_euler = (math.pi / 2 - 0.16, 0, 0)
    cam.data.clip_end = 400
    r = scene.render
    r.engine, r.resolution_x, r.resolution_y, r.film_transparent = "CYCLES", w, h, False
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.device = 24, False, "CPU"
    scene.cycles.max_bounces = 2
    scene.view_settings.view_transform = "Standard"
    r.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = None
    if "--planche" in args:
        i = args.index("--planche")
        folder = Path(args[i + 1])
        del args[i:i + 2]
    names = [n for n in [*arbres.TREES, *sousbois.MODELS] if not args or any(a in n for a in args)]
    t0 = time.time()
    for name in names:
        parts = {f"L{k}": build(name, k) for k in (0, 1)}
        save_glb(OUT / f"{name}.glb", parts)
        print(f"MODELE {name:22s} L0 {parts['L0'].tris:5d}  L1 {parts['L1'].tris:4d}")
    print(f"{len(names)} modèles en {time.time() - t0:.0f} s")
    if folder:
        folder.mkdir(parents=True, exist_ok=True)
        families: dict[str, list[str]] = {}
        for n in names:
            families.setdefault(n.split("_")[0], []).append(n)
        for fam, items in families.items():
            sheet(items, folder / f"{fam}.png", (0, 1) if len(items) < 5 else (0,))


main()
