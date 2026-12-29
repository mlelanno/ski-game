"""Imposteurs : chaque arbre vu sous quatre angles, dans un seul atlas.

blender --background --factory-startup --python outils/blender/atlas.py
Écrit game/assets/models/nature/{atlas_teinte,atlas_relief}.png et catalogue.json (gabarits des arbres).
Teinte : couleur et découpe. Relief : normale vue de face (R droite, V haut), B neige posée.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import arbres  # noqa: E402
from taille import clear_scene  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "game/assets/models/nature"
TILE_W, TILE_H, COLS, VIEWS, PAD = 96, 192, 40, 4, 3
SINK = 0.4     # part enterrée du gabarit, en mètres
PITCH = 0.17   # vue légèrement plongeante, comme en jeu


def to_linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def place(t, half: float, tall: float, view: int, tile: int, rows: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Sommets posés dans leur case, couleur, puis relief encodé."""
    a = view * math.pi / 2
    turn = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
    c, s = math.cos(PITCH), math.sin(PITCH)
    tilt = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    p, n = np.array(t.pos) @ turn.T, np.array(t.nor) @ turn.T
    q, m = p @ tilt.T, n @ tilt.T
    keep = np.repeat((p[:, 1].reshape(-1, 3).max(1) > 0.02), 3)  # rien sous la neige
    col, row = tile % COLS, tile // COLS
    x = (col + 0.5) * TILE_W + q[:, 0] / half * (TILE_W / 2 - PAD)
    y = (rows - 1 - row) * TILE_H + PAD + (q[:, 1] + SINK) / (tall + SINK) * (TILE_H - 2 * PAD)
    depth = -q[:, 2]
    pads = (np.array(t.uv)[:, 0] > 0.02).astype(float)
    relief = np.stack([m[:, 0] * 0.5 + 0.5, m[:, 1] * 0.5 + 0.5, pads], 1)
    return np.stack([x, depth, y], 1)[keep], to_linear(np.array(t.col)[:, :3])[keep], relief[keep]


def scene_mesh(pos: np.ndarray, cols: dict[str, np.ndarray]) -> bpy.types.Object:
    mesh = bpy.data.meshes.new("atlas")
    mesh.vertices.add(len(pos))
    mesh.vertices.foreach_set("co", pos.astype(np.float32).ravel())
    mesh.loops.add(len(pos))
    mesh.loops.foreach_set("vertex_index", np.arange(len(pos), dtype=np.int32))
    mesh.polygons.add(len(pos) // 3)
    mesh.polygons.foreach_set("loop_start", np.arange(0, len(pos), 3, dtype=np.int32))
    mesh.update(calc_edges=True)
    for name, c in cols.items():
        rgba = np.concatenate([c, np.ones((len(c), 1))], 1).astype(np.float32)
        mesh.color_attributes.new(name, "FLOAT_COLOR", "POINT").data.foreach_set("color", rgba.ravel())
    ob = bpy.data.objects.new("atlas", mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def material(layer: str, shade: bool) -> bpy.types.Material:
    m = bpy.data.materials.new(layer)
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    out, emit, col = n.new("ShaderNodeOutputMaterial"), n.new("ShaderNodeEmission"), n.new("ShaderNodeVertexColor")
    col.layer_name = layer
    source = col.outputs[0]
    if shade:  # dessous des palmes, même assombrissement que tree.gdshader
        geo, dark = n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeMixRGB")
        dark.blend_type = "MULTIPLY"
        dark.inputs[2].default_value = (0.42, 0.50, 0.66, 1)
        l.new(geo.outputs["Backfacing"], dark.inputs[0])
        l.new(source, dark.inputs[1])
        source = dark.outputs[0]
    l.new(source, emit.inputs[0])
    l.new(emit.outputs[0], out.inputs[0])
    return m


def bleed(path: Path) -> None:
    """Étale la couleur sous la transparence : pas de liseré noir quand l'image est réduite."""
    im = bpy.data.images.load(str(path))
    im.colorspace_settings.name = "Non-Color"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    rgb, known = a[..., :3].copy(), a[..., 3] > 0.35
    rgb[~known] = 0
    for _ in range(24):
        total, weight = np.zeros_like(rgb), np.zeros((h, w), np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1))
            total += np.roll(rgb, (dy, dx), (0, 1)) * k[..., None]
            weight += k
        fresh = ~known & (weight > 0)
        rgb[fresh] = total[fresh] / weight[fresh][:, None]
        known |= fresh
    a[..., :3] = rgb
    im.pixels.foreach_set(a.ravel())
    im.filepath_raw, im.file_format = str(path), "PNG"
    im.save()


def main() -> None:
    clear_scene()
    names = list(arbres.TREES)
    rows = math.ceil(len(names) * VIEWS / COLS)
    parts, book = [], {}
    for i, name in enumerate(names):
        t = arbres.make_tree(name, 0)
        p = np.array(t.pos)
        crown = p[p[:, 1] > 0.6]
        half = float(np.hypot(crown[:, 0], crown[:, 2]).max())
        tall = float(p[:, 1].max()) + half * math.sin(PITCH)
        trunk = arbres.TREES[name][1].get("trunk", 0.3)
        book[name] = {"tile": i * VIEWS, "half": round(half, 3), "tall": round(tall, 3), "trunk": trunk}
        parts += [place(t, half, tall, v, i * VIEWS + v, rows) for v in range(VIEWS)]
    pos, tint, relief = (np.concatenate(c) for c in zip(*parts))
    ob = scene_mesh(pos, {"teinte": tint, "relief": relief})
    scene = bpy.context.scene
    w, h = COLS * TILE_W, rows * TILE_H
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", max(w, h), 500
    cam.location, cam.rotation_euler = (w / 2, -200, h / 2), (math.pi / 2, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    r = scene.render
    r.engine, r.resolution_x, r.resolution_y, r.film_transparent = "CYCLES", w, h, True
    r.image_settings.color_mode, r.dither_intensity = "RGBA", 0
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.device, scene.cycles.max_bounces = 32, False, "CPU", 0
    for layer, view, shade in (("teinte", "Standard", True), ("relief", "Raw", False)):
        ob.data.materials.clear()
        ob.data.materials.append(material(layer, shade))
        scene.view_settings.view_transform = view
        r.filepath = str(OUT / f"atlas_{layer}.png")
        bpy.ops.render.render(write_still=True)
        bleed(OUT / f"atlas_{layer}.png")
    (OUT / "catalogue.json").write_text(json.dumps(book, indent=1), encoding="utf-8", newline="\n")
    print(f"ATLAS {w} x {h}, {len(names)} arbres")


main()
