"""Compacte les textures CC0 de Poly Haven (docs/credits/v3_neige.md) pour le terrain.

Une image par matière : RG = normale (u vers la droite, v vers le bas), B = clarté x occlusion
ramenée à une moyenne de 0,5, A = hauteur. La couleur vient des pigments de chaque station.
Usage : python outils/roche.py <dossier des originaux 2k>
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parents[1] / "game" / "textures"


def read(name: str, kind: str, size: int, channel: int | None = None) -> np.ndarray:
    path = next(SRC.glob(f"{name}_{kind}.*"))
    im = Image.open(path)
    if im.mode.startswith("I"):
        im = Image.fromarray((np.asarray(im) / 257).astype(np.uint8))
    a = np.asarray(im.convert("RGB").resize((size, size), Image.LANCZOS)) / 255.0
    return a if channel is None else a[..., channel]


for name, out, size, flat in [("marble_cliff_05", "roche_paroi", 2048, 300), ("rock_face_03", "roche_grain", 1024, 200), ("snow_02", "neige_grain", 1024, 120)]:
    nor = read(name, "nor_gl", size)
    nor = nor - nor.mean((0, 1)) + 0.5                # à plat en moyenne : la pente vient du relief
    lum = read(name, "Diffuse", size).mean(-1) * read(name, "arm", size, 0)
    # Les grandes taches feraient voir la répétition : on ne garde que le détail.
    lum = lum / np.maximum(gaussian_filter(lum, flat * size / 2048, mode="wrap"), 1e-3)
    tall = read(name, "Displacement", size, 0)
    lo, hi = np.percentile(tall, [1, 99])
    img = np.stack([nor[..., 0], 1.0 - nor[..., 1], np.clip(lum * 0.5, 0, 1), np.clip((tall - lo) / (hi - lo), 0, 1)], -1)
    path = OUT / f"{out}.webp"
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(path, quality=93, method=6, exact=True)
    print(path, path.stat().st_size // 1024, "Ko", img.mean((0, 1)).round(2), img.std((0, 1)).round(2))