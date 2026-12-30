"""Imposteurs : chaque arbre vu sous huit angles, dans un seul atlas.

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
from taille import NATURE as OUT, clear_scene, peintures, to_linear  # noqa: E402

TILE_W, TILE_H, COLS, VIEWS, PAD = 128, 256, 32, 8, 4
SINK = 0.4     # part enterrée du gabarit, en mètres
PITCH = 0.17   # vue légèrement plongeante, comme en jeu


def place(t, half: float, tall: float, view: int, tile: int, rows: int) -> tuple:
    """Sommets posés dans leur case, couleur, relief encodé, matière et place dans les textures."""
    a = view * math.tau / VIEWS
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
    return np.stack([x, depth, y], 1)[keep], to_linear(np.array(t.col)[:, :3])[keep], relief[keep], np.array(t.uv)[keep, 0], np.array(t.uv2)[keep]


def scene_mesh(pos: np.ndarray, kind: np.ndarray, uv: np.ndarray, cols: dict[str, np.ndarray]) -> bpy.types.Object:
    mesh = bpy.data.meshes.new("atlas")
    mesh.vertices.add(len(pos))
    mesh.vertices.foreach_set("co", pos.astype(np.float32).ravel())
    mesh.loops.add(len(pos))
    mesh.loops.foreach_set("vertex_index", np.arange(len(pos), dtype=np.int32))
    mesh.polygons.add(len(pos) // 3)
    mesh.polygons.foreach_set("loop_start", np.arange(0, len(pos), 3, dtype=np.int32))
    mesh.uv_layers.new(name="Carte").data.foreach_set("uv", uv.astype(np.float32).ravel())
    mesh.update(calc_edges=True)
    for name, c in cols.items():
        rgba = np.concatenate([c, np.ones((len(c), 1))], 1).astype(np.float32)
        mesh.color_attributes.new(name, "FLOAT_COLOR", "POINT").data.foreach_set("color", rgba.ravel())
    for m in peintures("teinte"):
        mesh.materials.append(m)
    mesh.polygons.foreach_set("material_index", np.where(kind[::3] < -0.5, -kind[::3], 0).round().astype(np.int32))
    ob = bpy.data.objects.new("atlas", mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def bleed(path: Path) -> None:
    """Garde aux ramilles fines leur densité une fois découpées, puis étale la couleur sous la transparence."""
    im = bpy.data.images.load(str(path))
    im.colorspace_settings.name = "Non-Color"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    for y in range(0, h, TILE_H):   # part de points gardés = opacité moyenne de la case
        for x in range(0, w, TILE_W):
            cover = a[y:y + TILE_H, x:x + TILE_W, 3]
            want = 1 - cover.mean()
            if want < 1:
                cover *= np.clip(0.5 / max(float(np.quantile(cover, want)), 1e-3), 1, 5)
            for side in (np.s_[:3], np.s_[-3:], np.s_[:, :3], np.s_[:, -3:]):   # marge vide autour de la case
                cover[side] = 0
    a[..., 3] = np.clip(a[..., 3], 0, 1)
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
        trunk = arbres.TREES[name][1].get("trunk", 0.3) + {"bouleau_tors": 0.14, "bouleau_cepee": 0.12}.get(name, 0.0)   # fût courbe ou en gerbe
        book[name] = {"tile": i * VIEWS, "half": round(half, 3), "tall": round(tall, 3), "trunk": round(trunk, 3)}
        parts += [place(t, half, tall, v, i * VIEWS + v, rows) for v in range(VIEWS)]
    pos, tint, relief, kind, uv = (np.concatenate(c) for c in zip(*parts))
    ob = scene_mesh(pos, kind, uv, {"Couleur": tint, "Relief": relief})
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
    scene.cycles.transparent_max_bounces = 64
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.device, scene.cycles.max_bounces = 32, False, "CPU", 0
    for layer, view, mode in (("teinte", "Standard", "teinte"), ("relief", "Raw", "Relief")):
        for i, m in enumerate(peintures(mode)):
            ob.data.materials[i] = m
        scene.view_settings.view_transform = view
        r.filepath = str(OUT / f"atlas_{layer}.png")
        bpy.ops.render.render(write_still=True)
        bleed(OUT / f"atlas_{layer}.png")
    (OUT / "catalogue.json").write_text(json.dumps(book, indent=1), encoding="utf-8", newline="\n")
    print(f"ATLAS {w} x {h}, {len(names)} arbres, {rows} rangées")


main()
