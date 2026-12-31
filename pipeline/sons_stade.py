"""Sons du stade, calculés de toutes pièces : `python -m pipeline.sons_stade`.

Foule : des centaines de voix faites d'une impulsion glottale passée dans trois formants, plus des
applaudissements. Cloches de vache : modes inharmoniques frappés. Départ : trois bips et un long.
"""
from __future__ import annotations

import numpy as np
from scipy.signal import butter, lfilter, sosfilt

from .audio import SR, ecrit

rng = np.random.default_rng(2026)
VOYELLES = [(730, 1090, 2440), (570, 840, 2410), (660, 1720, 2410), (490, 1350, 1690)]


def voix(duree: float, base: float, cri: float) -> np.ndarray:
    n = int(duree * SR)
    t = np.linspace(0, 1, n)
    f = base * (1 + cri * 0.35 * np.sin(np.pi * np.clip(t * 1.25, 0, 1))) * (1 + 0.012 * np.sin(2 * np.pi * (5 + rng.random()) * t * duree))
    ph = np.cumsum(f) / SR
    x = np.maximum(np.sin(2 * np.pi * ph), 0) ** 3 - 0.2 + 0.12 * rng.standard_normal(n)
    y = np.zeros(n)
    for k, c in enumerate(VOYELLES[rng.integers(4)]):
        c *= 0.93 + 0.2 * rng.random()
        r = np.exp(-np.pi * (90 + 50 * k) / SR)
        y += lfilter([1 - r], [1, -2 * r * np.cos(2 * np.pi * c / SR), r * r], x) * (1, 0.6, 0.25)[k]
    env = np.minimum(t / 0.12, 1) * np.minimum((1 - t) / 0.35, 1)
    return y * env / (np.abs(y).max() + 1e-9)


def pose(y: np.ndarray, x: np.ndarray, i: int, pan: float, g: float) -> None:
    """Ajoute en tournant : la boucle se referme sur elle-même."""
    k = (i + np.arange(len(x))) % len(y)
    y[k, 0] += x * g * np.cos(pan * np.pi / 2)
    y[k, 1] += x * g * np.sin(pan * np.pi / 2)


def lointain(x: np.ndarray, haut: float) -> np.ndarray:
    return sosfilt(butter(1, [140, haut], "bandpass", fs=SR, output="sos"), x, axis=0)


def claque() -> np.ndarray:
    n = int(0.03 * SR)
    x = rng.standard_normal(n) * np.exp(-np.arange(n) / SR / 0.005)
    c = 900 + 1500 * rng.random()
    return sosfilt(butter(2, [c * 0.6, c * 1.6], "bandpass", fs=SR, output="sos"), x)


def cloche(base: float) -> np.ndarray:
    n = int(0.55 * SR)
    t = np.arange(n) / SR
    y = sum(a * np.sin(2 * np.pi * base * m * t + k) * np.exp(-t / d)
            for k, (m, a, d) in enumerate([(1, 1, .16), (1.51, .8, .12), (2.32, .55, .08), (3.4, .4, .05), (4.9, .22, .03)]))
    return y * np.minimum(t / 0.0015, 1)


def foule(sec: float, voixs: int, claques: int, cri: float) -> np.ndarray:
    y = np.zeros((int(sec * SR), 2))
    for _ in range(voixs):
        homme = rng.random() < 0.6
        x = voix(rng.uniform(0.35, 1.1 + cri), rng.normal(150 if homme else 260, 28) * (1 + 0.5 * cri), cri)
        pose(y, x, rng.integers(len(y)), rng.random(), rng.uniform(0.15, 1) ** 2)
    for _ in range(claques):
        pose(y, claque(), rng.integers(len(y)), rng.random(), rng.uniform(0.1, 0.7))
    return y


def main() -> None:
    y = foule(16, 620, 260, 0.1)
    ecrit("foule_stade_1", np.roll(lointain(np.vstack([y, y]), 3200)[len(y):], 0, axis=0), -27)
    for i in range(3):
        n = int(3.6 * SR)
        x = np.zeros((n, 2))
        for _ in range(170):
            d = int(abs(rng.normal(0.15, 0.45)) * SR)
            v = voix(rng.uniform(0.7, 2.0), rng.normal(rng.choice([210, 350]), 40), 1.0)[: max(n - d, 0)]
            pose(x, v, min(d, n - 1), rng.random(), rng.uniform(0.2, 1) ** 2)
        for _ in range(520):
            d = int(rng.triangular(0.1, 0.9, 3.4) * SR)
            pose(x, claque()[: n - d], d, rng.random(), rng.uniform(0.2, 1.0))
        t = np.linspace(0, 1, n)[:, None]
        ecrit(f"clameur_{i + 1}", lointain(x, 5200) * np.minimum(t / 0.05, 1) * (1 - t) ** 1.1, -20, True)
    for i in range(3):
        n = int(2.6 * SR)
        x = np.zeros((n, 2))
        for _ in range(3):
            base, pas, d, pan = rng.uniform(520, 980), rng.uniform(0.13, 0.2), rng.uniform(0, 0.3), rng.random()
            while d < 1.9:
                k = int(d * SR)
                pose(x, cloche(base)[: n - k], k, pan, rng.uniform(0.5, 1))
                d += pas * rng.uniform(0.85, 1.2)
        ecrit(f"cloches_{i + 1}", x, -25, True)
    for nom, f, d in (("bip_1", 880, 0.16), ("bip_long_1", 1320, 0.55)):
        t = np.arange(int(d * SR)) / SR
        x = (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(6 * np.pi * f * t)) * np.minimum(t / 0.004, 1) * np.minimum((d - t) / 0.03, 1)
        ecrit(nom, x[:, None], -25, True)
    depart()


def depart() -> None:
    """La barrette ou la grille qui lâche, et le souffle du coureur qui pousse."""
    for i in range(3):
        t = np.arange(int(0.5 * SR)) / SR
        x = sum(a * np.sin(2 * np.pi * f * rng.uniform(0.96, 1.04) * t) * np.exp(-t / d)
                for f, a, d in ((310, 1.0, .05), (742, .7, .07), (1480, .5, .05), (2630, .3, .035)))
        x += sosfilt(butter(2, [700, 6000], "bandpass", fs=SR, output="sos"), rng.standard_normal(len(t))) * np.exp(-t / 0.012) * 1.6
        k = int(rng.uniform(0.07, 0.10) * SR)
        x[k:] += 0.45 * x[:-k].copy()
        ecrit(f"portillon_{i + 1}", x[:, None] * np.minimum(t / 0.001, 1)[:, None], -20, True)
    for i in range(3):
        t = np.arange(int(0.42 * SR)) / SR
        x = sosfilt(butter(2, [380, 2600 + 300 * i], "bandpass", fs=SR, output="sos"), rng.standard_normal(len(t)))
        x += 0.5 * voix(0.42, 118 + 9 * i, 0.2)[:len(t)] * x.std() * 3
        env = np.minimum(t / 0.03, 1) * np.exp(-np.maximum(t - 0.09, 0) / 0.085)
        ecrit(f"souffle_effort_{i + 1}", (x * env)[:, None], -26, True)


if __name__ == "__main__":
    main()
