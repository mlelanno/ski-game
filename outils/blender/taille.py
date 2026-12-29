"""Petit atelier de taille : construit des maillages à facettes, puis les exporte en .glb par Blender.

Repère de travail : celui du jeu (1 unité = 1 m, y en haut, origine au sol).
Chaque sommet porte :
  couleur rgb = pigment, a = aptitude à porter la neige ;
  uv.x = épaisseur de neige retirable en mètres (0 hors coussins de neige) ;
  uv.y = souplesse au vent de 0 à 1, ou 2 pour de la roche teintée par la station.
"""
from __future__ import annotations

import math
from pathlib import Path

import bpy
import numpy as np

UP = np.array([0.0, 1.0, 0.0])


def v3(x: float, y: float, z: float) -> np.ndarray:
    return np.array([x, y, z], float)


def unit(a: np.ndarray) -> np.ndarray:
    n = math.sqrt(float(a @ a))
    return a / n if n > 1e-9 else UP.copy()


def hexa(code: str) -> np.ndarray:
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def mix(a, b, t: float):
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def around(azimuth: float) -> np.ndarray:
    return v3(math.cos(azimuth), 0, math.sin(azimuth))


class Taille:
    def __init__(self) -> None:
        self.pos: list[np.ndarray] = []
        self.nor: list[np.ndarray] = []
        self.col: list[tuple] = []
        self.uv: list[tuple] = []

    @property
    def tris(self) -> int:
        return len(self.pos) // 3

    def tri(self, a, b, c, col, catch=0.0, normal=None, snow=(0, 0, 0), flex=(0, 0, 0), facing=None) -> None:
        """Triangle ; `facing` oriente la face, `normal` (une ou trois) remplace la normale de facette."""
        n = np.cross(b - a, c - a)
        size = math.sqrt(float(n @ n))
        if size < 1e-9:
            return
        n /= size
        if facing is not None and n @ facing < 0:
            b, c, n = c, b, -n
            snow, flex = (snow[0], snow[2], snow[1]), (flex[0], flex[2], flex[1])
            if isinstance(col, list):
                col = [col[0], col[2], col[1]]
            if isinstance(normal, list):
                normal = [normal[0], normal[2], normal[1]]
        cols = col if isinstance(col, list) else [col] * 3
        nors = normal if isinstance(normal, list) else [n if normal is None else normal] * 3
        for p, k, s, f, m in zip((a, b, c), cols, snow, flex, nors):
            self.pos.append(p)
            self.nor.append(m)
            self.col.append((*np.clip(k, 0, 1), catch))
            self.uv.append((s, f))

    def quad(self, a, b, c, d, col, **kw) -> None:
        self.tri(a, b, c, col, **kw)
        self.tri(a, c, d, col, **kw)

    def tube(self, path: list[np.ndarray], radii: list[float], sides: int, col, rng, catch=0.35, rough=0.12,
             flex=(0.0, 0.0), paint=None, cap=False) -> list[list[np.ndarray]]:
        """Tronc ou branche : anneaux irréguliers, facettes teintées une à une. Rend les anneaux."""
        rings, ref = [], None
        for i, p in enumerate(path):
            d = unit(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)])
            if ref is None:
                ref = unit(np.cross(d, v3(0.31, 0.2, 0.93)))
            ref = unit(ref - d * (ref @ d))
            side = np.cross(d, ref)
            r = radii[i]
            rings.append([p + (ref * math.cos(k) + side * math.sin(k)) * r * (1 + rng.uniform(-rough, rough))
                          for k in (math.tau * (j + 0.35 * i) / sides for j in range(sides))])
        n = len(path) - 1
        for i in range(n):
            f0, f1 = (flex[0] + (flex[1] - flex[0]) * k / n for k in (i, i + 1))
            for j in range(sides):
                a, b = rings[i][j], rings[i][(j + 1) % sides]
                c, d = rings[i + 1][(j + 1) % sides], rings[i + 1][j]
                out = (a + b + c + d) / 4 - (path[i] + path[i + 1]) / 2
                k = paint(i, j, rng) if paint else col * rng.uniform(0.82, 1.14)
                self.tri(a, b, c, k, catch, facing=out, flex=(f0, f0, f1))
                self.tri(a, c, d, k * rng.uniform(0.94, 1.06), catch, facing=out, flex=(f0, f1, f1))
        if cap:
            for j in range(sides):
                self.tri(path[-1], rings[-1][j], rings[-1][(j + 1) % sides], hexa("c99a63") * rng.uniform(0.85, 1.08), 1.0, facing=UP)
        return rings

    def spike(self, a, b, r, col, flex=(0.4, 1.0), catch=0.3, blade=None) -> None:
        """Rameau fin : deux lames croisées, ou une seule (0 à plat, 1 debout)."""
        d = unit(b - a)
        s = unit(np.cross(d, UP if abs(d[1]) < 0.9 else v3(1, 0, 0))) * r
        for w in (s, np.cross(d, s)) if blade is None else ((s, np.cross(d, s))[blade],):
            face = unit(np.cross(w, d))
            face = face if face[1] + 0.3 * face[0] >= 0 else -face
            self.tri(a - w, a + w, b, col, catch, normal=unit(face + UP * 0.35), flex=(flex[0], flex[0], flex[1]), facing=face)

    def export(self, name: str) -> bpy.types.Object:
        n = len(self.pos)
        p, m = np.array(self.pos), np.array(self.nor)
        to_blender = lambda a: np.stack([a[:, 0], -a[:, 2], a[:, 1]], 1)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(to_blender(p).tolist(), [], np.arange(n).reshape(-1, 3).tolist())
        c = np.array(self.col)
        c[:, :3] = np.where(c[:, :3] <= 0.04045, c[:, :3] / 12.92, ((c[:, :3] + 0.055) / 1.055) ** 2.4)
        mesh.color_attributes.new("Couleur", "FLOAT_COLOR", "CORNER").data.foreach_set("color", c.astype(np.float32).ravel())
        uv = np.array(self.uv)
        uv[:, 1] = 1 - uv[:, 1]
        mesh.uv_layers.new(name="Neige").data.foreach_set("uv", uv.astype(np.float32).ravel())
        mesh.normals_split_custom_set(to_blender(m).tolist())
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def clear_scene() -> None:
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def save_glb(path: Path, parts: dict[str, Taille]) -> None:
    """Un .glb par modèle ; un objet par niveau de détail (L0 de près, L1 à distance moyenne)."""
    clear_scene()
    for name, t in parts.items():
        t.export(name)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_texcoords=True, export_normals=True,
                              export_animations=False, export_skins=False, export_morph=False, export_extras=False)
