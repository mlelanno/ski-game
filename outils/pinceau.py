"""Fabrique game/textures/pinceau.png : matière de gouache répétable (voir gouache.gdshaderinc)."""
from pathlib import Path

import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(7)
fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")


def field(sx: float, sy: float, power: float = 0.0) -> np.ndarray:
    """Bruit filtré répétable ; sx, sy = nombre typique de motifs par côté."""
    spec = np.fft.fft2(rng.standard_normal((N, N)))
    env = np.exp(-((fx / sx) ** 2 + (fy / sy) ** 2))
    if power:
        env *= np.hypot(fx / sx, fy / sy) ** power
    v = np.real(np.fft.ifft2(spec * env))
    rank = np.empty(N * N)
    rank[np.argsort(v, axis=None)] = np.linspace(0, 1, N * N)  # histogramme plat : contraste maîtrisé
    return rank.reshape(N, N)


# Coups de pinceau : poils longs, interrompus par des manques de peinture.
hair, gaps = field(260, 10, 0.6), field(34, 9)
brush = np.clip(hair * 0.42 + gaps * 0.58, 0, 1)
grain = field(420, 420, 0.8)
wash = field(5, 5) * 0.65 + field(17, 17) * 0.35
# Hachures : traits verticaux tremblés, d'épaisseur variable, à la manière des rochers des cartes suisses.
x = np.arange(N)[None, :] / N
wobble = (field(6, 14) - 0.5) * 0.035 + (field(24, 40) - 0.5) * 0.008
line = np.abs((((x + wobble) * 46) % 1.0) - 0.5) * 2
width = 0.20 + 0.62 * field(30, 9)
hatch = np.clip((line - (1 - width)) / 0.18, 0, 1) * (field(40, 12) > 0.22)

out = Path(__file__).resolve().parent.parent / "game" / "textures"
out.mkdir(exist_ok=True)
rgba = np.stack([brush, grain, wash, hatch], -1)
Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA").save(out / "pinceau.png")
print("ok", out / "pinceau.png")
