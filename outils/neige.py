"""Fabrique game/data/neige/relief.bin : les formes de la neige, lues par le jeu et par les shaders.

Image répétable de 1024 x 1024, quatre canaux en virgule flottante 16 bits, valeurs 0..1 :
  R = vagues de vent (congères), crêtes en travers du vent (vent selon +x)
  G = sastrugi, lames allongées dans le sens du vent
  B = bosses de piste non damée
  A = grain : croûte et petits paquets
Relançable : python outils/neige.py
"""
import gzip
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

N = 1024
OUT = Path(__file__).resolve().parents[1] / "game" / "data" / "neige" / "relief.bin"
rng = np.random.default_rng(1936)


def noise(size_x: float, size_y: float) -> np.ndarray:
    """Bruit gaussien répétable ; tailles des taches en pixels."""
    a = gaussian_filter(rng.standard_normal((N, N)), (size_y, size_x), mode="wrap")
    return (a - a.mean()) / a.std()


def unit(a: np.ndarray) -> np.ndarray:
    lo, hi = np.percentile(a, [0.5, 99.5])
    return np.clip((a - lo) / (hi - lo), 0, 1)


def warp(a: np.ndarray, dx: np.ndarray, dy: np.ndarray) -> np.ndarray:
    y, x = np.mgrid[0:N, 0:N].astype(float)
    return map_coordinates(a, [y + dy, x + dx], order=1, mode="grid-wrap")


def steepen(a: np.ndarray, push: float) -> np.ndarray:
    """Penche les crêtes sous le vent : dos long au vent, face courte derrière."""
    return warp(a, -(a - 0.5) * push, np.zeros_like(a))


waves = unit(noise(22, 52) + 0.55 * noise(11, 30) + 0.2 * noise(5, 12))
waves = steepen(waves, 46)
waves = unit(gaussian_filter(waves, 1.5, mode="wrap") ** 1.25)

# Lames effilées : longues dans le vent, étroites en travers, nez raide face au vent. Pas de lignes de niveau.
blades = np.clip(noise(38, 6.5) + 0.45, 0, None) * np.clip(0.55 + 0.45 * noise(60, 22), 0, 1)
blades = steepen(unit(blades), -22)
blades = unit(warp(blades, 0 * blades, 7 * noise(40, 40)))
blades = gaussian_filter(blades, 1.6, mode="wrap") ** 0.7

# Bosses : quinconce irrégulier, sommet rond et creux marqué entre deux.
cells = 8
pts = np.array([[(i + 0.5 * (j % 2) + rng.uniform(-0.2, 0.2)) * N / cells, (j + rng.uniform(-0.2, 0.2)) * N / cells]
                for j in range(cells) for i in range(cells)]) % N
y, x = np.mgrid[0:N, 0:N]
dist, _ = cKDTree(pts, boxsize=N).query(np.stack([(x + 9 * noise(30, 30)) % N, (y + 9 * noise(30, 30)) % N], -1).reshape(-1, 2), k=2)
gap = (dist[:, 1] - dist[:, 0]).reshape(N, N)
bumps = 1.0 - np.exp(-gap / (0.26 * N / cells))
bumps = unit(gaussian_filter(bumps, 5, mode="wrap"))

grain = unit(noise(9, 7) * 0.5 + noise(3.5, 3) * 0.35 + noise(1.3, 1.3) * 0.25)

img = np.stack([waves, blades, bumps, grain], -1).astype("<f2")
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_bytes(gzip.compress(img.tobytes(), 9, mtime=0))
print(OUT, OUT.stat().st_size // 1024, "Ko", [round(float(img[..., i].mean()), 2) for i in range(4)])


# ---- Crêtes de la roche (cretes.bin) : fractale à arêtes, répétée tous les 160 m par le jeu.
# R = hauteur 0..1, G = grandes taches 0..1, B et A = pente de R selon x et y (par largeur d'image).
def ridge(size: float) -> np.ndarray:
    return np.clip(1.0 - np.abs(noise(size, size)) / 1.5, 0, 1) ** 1.5


first = ridge(44)
second = ridge(20)
third = ridge(9)
ridges = first + 0.45 * second * (0.3 + first) + 0.18 * third * (0.3 + second)
# Le skieur lisse la pente sur 1,7 m : rien de plus court que cela dans la hauteur.
ridges = unit(gaussian_filter(ridges, 5.0, mode="wrap"))
ridges = gaussian_filter(ridges, 2.0, mode="wrap")
slope_x = (np.roll(ridges, -1, 1) - np.roll(ridges, 1, 1)) * 0.5 * N
slope_y = (np.roll(ridges, -1, 0) - np.roll(ridges, 1, 0)) * 0.5 * N
spots = unit(noise(70, 70) + 0.5 * noise(24, 24) + 0.25 * noise(8, 8))
img = np.stack([ridges, spots, slope_x, slope_y], -1).astype("<f2")
OUT = OUT.with_name("cretes.bin")
OUT.write_bytes(gzip.compress(img.tobytes(), 9, mtime=0))
print(OUT, OUT.stat().st_size // 1024, "Ko, pente max", round(float(np.hypot(slope_x, slope_y).max()), 1), "moyenne", round(float(ridges.mean()), 2))


# ---- Nuage de poudreuse (nuage.webp) : volutes répétables pour les gerbes et les panaches de crête.
puff = noise(60, 60) + 0.6 * noise(26, 26) + 0.35 * noise(11, 11) + 0.2 * noise(5, 5)
puff = unit(warp(puff, 26 * noise(48, 48), 26 * noise(48, 48)))
puff = Image.fromarray((puff * 255).astype(np.uint8)).resize((512, 512), Image.BOX).convert("RGB")
OUT = OUT.parents[2] / "textures" / "nuage.webp"
puff.save(OUT, quality=92)
print(OUT, OUT.stat().st_size // 1024, "Ko")
