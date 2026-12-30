"""Petit atelier de taille : construit des maillages lissés ou à cartes, puis les exporte en .glb par Blender.

Repère de travail : celui du jeu (1 unité = 1 m, y en haut, origine au sol).
Chaque sommet porte :
  couleur rgb = pigment, a = aptitude à porter la neige ;
  uv.x = épaisseur de neige retirable en mètres (0 = matière unie), ou la matière : -1 carte de rameau, -(2 + couche) écorce ;
  uv.y = souplesse au vent de 0 à 1, ou 2 pour de la roche teintée par la station ;
  uv2 = place dans la planche des rameaux, ou répétitions de l'écorce.
Une matière à texture multiplie la couleur du sommet : 0,5 la laisse telle quelle.
"""
from __future__ import annotations

import math
from pathlib import Path

import bpy
import numpy as np

from rameaux import COUCHES, OUT as NATURE, RECTS

UP = np.array([0.0, 1.0, 0.0])
SNOW, SNOW_LOW = np.array([0.93, 0.94, 0.955]), np.array([0.84, 0.875, 0.93])
CARTE = -1.0


def v3(x: float, y: float, z: float) -> np.ndarray:
    return np.array([x, y, z], float)


def unit(a: np.ndarray) -> np.ndarray:
    n = math.sqrt(float(a @ a))
    return a / n if n > 1e-9 else UP.copy()


def hexa(code: str) -> np.ndarray:
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def to_linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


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
        self.uv2: list[tuple] = []
        self.solids: list[tuple] = []   # volumes durs : ("rond", x, z, rayon, bas, haut) ou ("boite", x, z, long, large, angle, bas, haut)

    @property
    def tris(self) -> int:
        return len(self.pos) // 3

    def tri(self, a, b, c, col, catch=0.0, normal=None, snow=(0, 0, 0), flex=(0, 0, 0), facing=None) -> None:
        """Triangle uni ; `facing` oriente la face, `normal` (une ou trois) remplace la normale de facette."""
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
            self.uv2.append((0.0, 0.0))

    def sheet(self, pts, col, kind=0.0, uv2=None, snow=None, flex=0.0, catch=0.0, nor=None, out=None, ring=False) -> None:
        """Nappe de points (n, m, 3) à normales lissées. `out` : direction ou nappe de directions vers le dehors.
        `ring` : la dernière colonne répète la première."""
        P = np.asarray(pts, float)
        n, m = P.shape[:2]
        if nor is None:
            du = np.gradient(P, axis=0)
            if ring:
                w = np.concatenate([P[:, -2:-1], P, P[:, 1:2]], 1)
                dv = (w[:, 2:] - w[:, :-2]) / 2
            else:
                dv = np.gradient(P, axis=1)
            nor = np.cross(du, dv)
        N = np.broadcast_to(np.asarray(nor, float), P.shape).copy()
        if out is not None:
            N *= np.where((N * out).sum(-1, keepdims=True) < 0, -1.0, 1.0)
        N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
        C = np.empty((n, m, 4))
        C[..., :3], C[..., 3] = np.clip(np.broadcast_to(np.asarray(col, float), P.shape), 0, 1), catch
        U = np.empty((n, m, 2))
        U[..., 0], U[..., 1] = kind if snow is None else snow, flex
        V = np.zeros((n, m, 2)) if uv2 is None else np.asarray(uv2, float)
        i, j = (k.ravel() for k in np.meshgrid(np.arange(n - 1), np.arange(m - 1), indexing="ij"))
        idx = np.stack([i * m + j, i * m + j + 1, (i + 1) * m + j + 1, i * m + j, (i + 1) * m + j + 1, (i + 1) * m + j], 1).reshape(-1, 3)
        F = P.reshape(-1, 3)
        face = np.cross(F[idx[:, 1]] - F[idx[:, 0]], F[idx[:, 2]] - F[idx[:, 0]])
        keep = (face ** 2).sum(1) > 1e-14
        idx, face = idx[keep], face[keep]
        back = (face * N.reshape(-1, 3)[idx].sum(1)).sum(1) < 0
        idx[back] = idx[back][:, ::-1]
        idx = idx.ravel()
        for store, data in ((self.pos, F), (self.nor, N.reshape(-1, 3)), (self.col, C.reshape(-1, 4)), (self.uv, U.reshape(-1, 2)), (self.uv2, V.reshape(-1, 2))):
            store.extend(data[idx])

    def card(self, spine, side, width, tile: str, col, nor, flex=(0.3, 1.0), fold=0.0, catch=0.8, half=0, flip=False) -> None:
        """Carte de rameau le long de `spine`. `side` : travers ; `fold` : pente du toit ; `half` : une seule moitié.
        Palmes : la racine est à gauche de la case. Touffes : en bas."""
        u0, v0, u1, v1 = RECTS[tile]
        P = np.asarray(spine, float)
        n = len(P)
        s = np.linspace(0, 1, n)
        across = (0.0, 1.0) if half else (-1.0, 0.0, 1.0) if fold else (-1.0, 1.0)
        pts = np.stack([P + side * (k * width / 2) - UP * (abs(k) * fold * width / 2) for k in across], 1)
        w = np.array(across) * (-1 if flip else 1) * 0.5 + 0.5
        S, W = np.meshgrid(s, w, indexing="ij")
        tufted = u1 - u0 <= 0.26
        uv2 = np.stack([u0 + (u1 - u0) * W, v0 + (v1 - v0) * S] if tufted else [u0 + (u1 - u0) * S, v0 + (v1 - v0) * W], -1)
        N = np.stack([np.broadcast_to(nor + side * k * 0.35, P.shape) for k in across], 1)
        C = np.asarray(col, float)
        if C.ndim == 2:
            C = C[0] * (1 - S[..., None]) + C[1] * S[..., None]
        self.sheet(pts, C, CARTE, uv2, None, flex[0] + (flex[1] - flex[0]) * S, catch, N)

    def tube(self, path, radii, sides: int, col, rng, catch=0.35, rough=0.08, flex=(0.0, 0.0), layer="ecorce", cap=False, scale=0.8) -> list:
        """Tronc ou branche lissée, écorce répétée tous les `scale` mètres. Rend les anneaux."""
        P, R = np.asarray(path, float), np.asarray(radii, float)
        n = len(P)
        rings, ref = np.empty((n, sides + 1, 3)), None
        k = math.tau * np.arange(sides + 1) / sides
        wave = np.array([1 + rough * sum(rng.uniform(-1, 1) * math.sin(q * a + b) for q, b in ((2, i * 0.7), (3, i * 0.4 + 2))) for i in range(n) for a in k]).reshape(n, sides + 1) if sides > 4 else np.ones((n, sides + 1))
        wave[:, -1] = wave[:, 0]
        for i in range(n):
            d = unit(P[min(i + 1, n - 1)] - P[max(i - 1, 0)])
            ref = unit(np.cross(d, v3(0.31, 0.2, 0.93))) if ref is None else ref
            ref = unit(ref - d * (ref @ d))
            side = np.cross(d, ref)
            rings[i] = P[i] + (np.cos(k)[:, None] * ref + np.sin(k)[:, None] * side) * (R[i] * wave[i])[:, None]
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]) / scale
        turns = max(round(math.tau * float(R.max()) / scale), 1)
        uv2 = np.stack([np.broadcast_to(np.arange(sides + 1) / sides * turns, (n, sides + 1)), np.broadcast_to(along[:, None], (n, sides + 1))], -1)
        f = np.linspace(flex[0], flex[1], n)[:, None] * np.ones(sides + 1)
        self.sheet(rings, col, -2.0 - COUCHES[layer], uv2, None, f, catch, None, rings - P[:, None], True)
        out = [list(r[:-1]) for r in rings]
        if cap:
            for j in range(sides):
                self.tri(P[-1], out[-1][j], out[-1][(j + 1) % sides], hexa("a88460") * rng.uniform(0.9, 1.05), 1.0, facing=UP)
        return out

    def dome(self, c, r: float, h: float, g, lod: int = 0, flex: float = 0.4, stretch=None, wrap: float = 0.3) -> None:
        """Coussin de neige fermé : dos rond, bord ondulé qui retombe, dessous rentré. Aucun bord plat, aucun creux visible."""
        m, top = ((12, (0, 0.35, 0.65, 0.88, 1)), (8, (0, 0.5, 0.85, 1)), (6, (0, 0.65, 1)))[lod]
        a = np.linspace(0, math.tau, m + 1)
        ph = g.uniform(0, math.tau, 4)
        rim = 1 + 0.20 * np.sin(2 * a + ph[0]) + 0.13 * np.sin(3 * a + ph[1]) + 0.08 * np.sin(5 * a + ph[2])
        edge = 0.30 * np.sin(2 * a + ph[3]) + 0.22 * np.sin(4 * a + ph[1])
        u = np.array(top + ((0.72, 0) if lod == 0 else (0,)))[:, None]
        under = (np.arange(len(u)) >= len(top))[:, None]
        round_ = np.sqrt(np.clip(1 - u ** 2, 0, 1)) ** 1.25
        y = np.where(under, -0.45, 1.0) * h * round_ + (h * edge - wrap * r) * u ** 2
        q = np.stack([np.cos(a) * rim * u * r, y, np.sin(a) * rim * u * r], -1)
        nor = np.stack([np.cos(a) * u / r, np.where(under, -1.0, 1.0) * np.maximum(round_, 0.25 * ~under) / h * np.ones(m + 1), np.sin(a) * u / r], -1)
        nor /= np.linalg.norm(nor, axis=-1, keepdims=True)
        nor += UP * 0.25
        if stretch is not None:   # allongé le long d'une direction
            q = q + stretch * (q @ unit(stretch))[..., None]
        shade = np.where(under[..., None], SNOW_LOW, SNOW + (SNOW_LOW - SNOW) * 0.7 * (u ** 3)[..., None]) * np.ones(q.shape)
        self.sheet(np.asarray(c, float) + q, shade, 0.0, None, np.maximum(y + 0.45 * h + wrap * r * u ** 2, 0) + 0.02, flex, 1.0, nor, None, True)

    def drift(self, spine, widths, thick: float, side, g, lod: int = 0, flex=(0.4, 0.55)) -> None:
        """Bourrelet de neige couché le long d'une branche ou d'un tronc : dos rond, bouts effilés, bords enfouis."""
        n, m = ((7, 5), (4, 3), (3, 3))[lod]
        P = np.asarray(spine, float)
        s = np.linspace(0, len(P) - 1, n)
        axis = np.stack([np.interp(s, np.arange(len(P)), P[:, k]) for k in range(3)], 1)
        w = np.interp(s, np.arange(len(P)), widths) * (1 + 0.18 * g.uniform(-1, 1, n))
        e = np.sin(np.linspace(0.10, math.pi - 0.08, n)) ** 0.5
        j = np.linspace(-1, 1, m)
        tall = thick * (0.55 + 0.45 * g.uniform(0.6, 1.2, n)) * e
        y = tall[:, None] * np.sqrt(np.clip(1 - np.abs(j) ** 2.4, 0, 1)) - 0.35 * (w * e)[:, None] * np.abs(j) ** 2
        off = g.uniform(-0.12, 0.12, n) * w
        pts = axis[:, None] + side * ((j * (w * e)[:, None]) + off[:, None])[..., None] + UP * y[..., None]
        shade = SNOW + (SNOW_LOW - SNOW) * (np.abs(j) ** 3)[None, :, None] * np.ones((n, 1, 1))
        f = np.linspace(flex[0], flex[1], n)[:, None] * np.ones(m)
        self.sheet(pts, shade, 0.0, None, np.maximum(y, 0) + 0.05, f, 1.0, None, UP + side * j[None, :, None] * 0.8)

    def spike(self, a, b, r, col, flex=(0.4, 1.0), catch=0.3, blade=None) -> None:
        """Rameau fin : deux lames croisées, ou une seule (0 à plat, 1 debout)."""
        d = unit(b - a)
        s = unit(np.cross(d, UP if abs(d[1]) < 0.9 else v3(1, 0, 0))) * r
        for w in (s, np.cross(d, s)) if blade is None else ((s, np.cross(d, s))[blade],):
            face = unit(np.cross(w, d))
            face = face if face[1] + 0.3 * face[0] >= 0 else -face
            self.tri(a - w, a + w, b, col, catch, normal=unit(face + UP * 0.35), flex=(flex[0], flex[0], flex[1]), facing=face)

    def export(self, name: str, mats: list | None = None, extra: dict | None = None) -> bpy.types.Object:
        """Objet Blender. `mats` : une peinture par matière, voir peintures() ; `extra` : couleurs de sommet en plus."""
        n = len(self.pos)
        p, m = np.array(self.pos), np.array(self.nor)
        to_blender = lambda a: np.stack([a[:, 0], -a[:, 2], a[:, 1]], 1)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(to_blender(p).tolist(), [], np.arange(n).reshape(-1, 3).tolist())
        c = np.array(self.col)
        c[:, :3] = to_linear(c[:, :3])
        mesh.color_attributes.new("Couleur", "FLOAT_COLOR", "CORNER").data.foreach_set("color", c.astype(np.float32).ravel())
        uv = np.array(self.uv)
        uv[:, 1] = 1 - uv[:, 1]
        mesh.uv_layers.new(name="Neige").data.foreach_set("uv", uv.astype(np.float32).ravel())
        mesh.uv_layers.new(name="Carte").data.foreach_set("uv", np.array(self.uv2).astype(np.float32).ravel())
        mesh.uv_layers.active_index = 0
        mesh.normals_split_custom_set(to_blender(m).tolist())
        for key, c2 in (extra or {}).items():
            mesh.color_attributes.new(key, "FLOAT_COLOR", "CORNER").data.foreach_set("color", np.asarray(c2, np.float32).ravel())
        if mats:
            for m in mats:
                mesh.materials.append(m)
            kind = np.array(self.uv)[::3]
            mesh.polygons.foreach_set("material_index", np.where(kind[:, 1] > 1.5, len(mats) - 1, np.where(kind[:, 0] < -0.5, -kind[:, 0], 0)).round().astype(np.int32))
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def peintures(mode: str, roche: str = "gneiss") -> list:
    """Peintures de contrôle, dans l'ordre : unie, carte, une par couche d'écorce, roche.
    `lumiere` : éclairée ; `teinte` : couleur nue ; `Relief` (ou autre) : l'attribut de ce nom, découpé pareil."""
    out = []
    for what in ["unie", "carte", *list(COUCHES)[:4], roche + "!"]:
        m = bpy.data.materials.new(what)
        n, l = m.node_tree.nodes, m.node_tree.links
        n.clear()
        end, col = n.new("ShaderNodeOutputMaterial"), n.new("ShaderNodeVertexColor")
        col.layer_name = "Couleur" if mode in ("lumiere", "teinte") else mode
        colour, alpha = col.outputs[0], None
        if what != "unie" and (mode in ("lumiere", "teinte") or what == "carte"):
            tex = n.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(str(NATURE / ("rameaux_teinte.png" if what == "carte" else "matieres_teinte.jpg")), check_existing=True)
            uv = n.new("ShaderNodeUVMap")
            uv.uv_map = "Carte"
            if what == "carte":
                l.new(uv.outputs[0], tex.inputs[0])
                alpha = tex.outputs[1]
            else:   # une couche de la pile, repliée sur elle-même
                k, box = COUCHES[what.strip("!")], None
                if what.endswith("!"):   # projection en biais : aucune face n'est étirée
                    box, turn = n.new("ShaderNodeMapping"), n.new("ShaderNodeTexCoord")
                    box.inputs["Rotation"].default_value = (0.75, 0.6, 0.4)
                    l.new(turn.outputs["Object"], box.inputs[0])
                fold, put = n.new("ShaderNodeVectorMath"), n.new("ShaderNodeVectorMath")
                fold.operation, put.operation = "FRACTION", "MULTIPLY_ADD"
                put.inputs[1].default_value, put.inputs[2].default_value = (1, 1 / len(COUCHES), 0), (0, 1 - (k + 1) / len(COUCHES), 0)
                l.new(box.outputs[0] if box else uv.outputs[0], fold.inputs[0])
                l.new(fold.outputs[0], put.inputs[0])
                l.new(put.outputs[0], tex.inputs[0])
            if mode in ("lumiere", "teinte"):
                mul = n.new("ShaderNodeVectorMath")
                mul.operation = "MULTIPLY"
                gain = n.new("ShaderNodeVectorMath")
                gain.operation, gain.inputs[1].default_value = "SCALE", (0, 0, 0)
                gain.inputs["Scale"].default_value = 1 / 0.2140
                l.new(tex.outputs[0], mul.inputs[0])
                l.new(colour, mul.inputs[1])
                l.new(mul.outputs[0], gain.inputs[0])
                colour = gain.outputs[0]
        if mode == "lumiere":
            body = n.new("ShaderNodeBsdfDiffuse")
        else:
            body = n.new("ShaderNodeEmission")
        l.new(colour, body.inputs[0])
        shown = body.outputs[0]
        if mode == "lumiere" and what == "carte":   # les aiguilles laissent passer un peu de lumière
            thin, both = n.new("ShaderNodeBsdfTranslucent"), n.new("ShaderNodeMixShader")
            both.inputs[0].default_value = 0.35
            l.new(colour, thin.inputs[0])
            l.new(shown, both.inputs[1])
            l.new(thin.outputs[0], both.inputs[2])
            shown = both.outputs[0]
        if alpha is not None:
            cut, hole, pick = n.new("ShaderNodeMath"), n.new("ShaderNodeBsdfTransparent"), n.new("ShaderNodeMixShader")
            cut.operation, cut.inputs[1].default_value = "GREATER_THAN", 0.5
            l.new(alpha, cut.inputs[0])
            l.new(cut.outputs[0], pick.inputs[0])
            l.new(hole.outputs[0], pick.inputs[1])
            l.new(shown, pick.inputs[2])
            shown = pick.outputs[0]
        l.new(shown, end.inputs[0])
        out.append(m)
    return out


def clear_scene() -> None:
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def save_glb(path: Path, parts: dict[str, Taille]) -> None:
    """Un .glb par modèle ; un objet par niveau de détail (L0 de près, puis L1 et L2)."""
    clear_scene()
    for name, t in parts.items():
        t.export(name)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_texcoords=True, export_normals=True,
                              export_animations=False, export_skins=False, export_morph=False, export_extras=False)
