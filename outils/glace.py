"""Texture de glace répétable (game/textures/glace.png), entièrement calculée.

R = grandes fissures, G = fissures fines et rayures, B = bulles, A = congères (plaques de neige).
Usage : python outils/glace.py
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

N = 1024
rng = np.random.default_rng(12)
yy, xx = np.mgrid[0:N, 0:N] / N


def noise(sx, sy=None):
    n = gaussian_filter(rng.standard_normal((N, N)), (sy or sx, sx), mode="wrap")
    return n / n.std()


def cracks(count, warp, keep, width):
    """Bords de cellules de Voronoï, déformés ; chaque bord a sa force, certains manquent."""
    p = rng.random((count, 2))
    tiled = np.concatenate([p + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    ident = np.tile(np.arange(count), 9)
    wx = xx + warp * (0.22 * noise(38) + 0.20 * noise(9)) + warp * 0.07 * noise(2.5)
    wy = yy + warp * (0.22 * noise(38) + 0.20 * noise(9)) + warp * 0.07 * noise(2.5)
    q = np.stack([wx.ravel(), wy.ravel()], 1)
    _, i = cKDTree(tiled).query(q, k=2, workers=2)
    a, b = tiled[i[:, 0]], tiled[i[:, 1]]
    ab = b - a
    d = np.einsum("ij,ij->i", (a + b) / 2 - q, ab) / np.hypot(ab[:, 0], ab[:, 1])
    lo, hi = np.minimum(ident[i[:, 0]], ident[i[:, 1]]), np.maximum(ident[i[:, 0]], ident[i[:, 1]])
    h = np.modf(np.abs(np.sin(lo * 12.9898 + hi * 78.233) * 43758.5453))[0]
    force = np.where(h < keep, 0.35 + 0.65 * h / keep, 0)
    w = width * (0.5 + force)
    return (force * np.exp(-np.abs(d) * N / w)).reshape(N, N)


big = cracks(46, 0.010, 0.62, 2.2)
fade = np.clip(0.75 + 0.35 * noise(45), 0.15, 1)
r = np.clip(big * fade * 1.25, 0, 1)
g = np.maximum(cracks(210, 0.006, 0.42, 1.3) * np.clip(noise(60) * 0.6 + 0.45, 0, 1), 0)
g = np.maximum(g, np.clip(noise(26, 0.8) - 2.3, 0, 1) * 0.5)

bub = np.zeros((N, N))
swarm = np.clip(noise(55) - 0.35, 0, 1)
for _ in range(5200):
    x, y = rng.integers(0, N, 2)
    if rng.random() > swarm[y, x]:
        continue
    rad = rng.choice([1.6, 2.4, 3.6, 6.0], p=[0.5, 0.3, 0.15, 0.05])
    k = int(rad + 2)
    ys, xs = np.mgrid[-k:k + 1, -k:k + 1]
    d = np.hypot(xs, ys)
    disc = np.clip(rad - d + 0.5, 0, 1) * (0.35 + 0.65 * np.clip(d / rad, 0, 1) ** 3)
    iy, ix = (y + ys) % N, (x + xs) % N
    bub[iy, ix] = np.maximum(bub[iy, ix], disc * rng.uniform(0.5, 1))

drift = noise(95, 60) * 0.6 + noise(34, 20) * 0.42 + noise(12, 6) * 0.2 + noise(4, 2) * 0.08
rank = np.argsort(np.argsort(drift.ravel())).reshape(N, N) / (N * N)   # répartition uniforme : le seuil est une surface

out = np.stack([r, np.clip(g, 0, 1), bub, rank], -1)
Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(Path(__file__).resolve().parents[1] / "game" / "textures" / "glace.png")
prev = Image.fromarray((np.concatenate([out[..., 0], out[..., 1], out[..., 2], out[..., 3]], 1) * 255).astype(np.uint8))
prev.resize((2048, 512)).save(r"D:\OpenSkiTour\venv-tmp\glace_apercu.png")