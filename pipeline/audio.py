"""Synthèse de tous les sons du jeu : aucun fichier audio extérieur, donc aucune licence à gérer."""
from __future__ import annotations

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

from .config import ROOT

SR = 44100
OUT = ROOT / "game" / "audio"
rng = np.random.default_rng(4)


def t(sec: float) -> np.ndarray:
    return np.arange(int(sec * SR)) / SR


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(butter(2, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def save(name: str, x: np.ndarray, peak: float = 0.8) -> None:
    """Écrit un ogg mono (n,) ou stéréo (n, 2), crête ramenée à `peak`."""
    x = (x - x.mean(axis=0)) / (np.abs(x).max() + 1e-9) * peak
    OUT.mkdir(parents=True, exist_ok=True)
    with sf.SoundFile(OUT / f"{name}.ogg", "w", SR, 1 if x.ndim == 1 else 2, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(x), SR):
            f.write(x[i:i + SR])


# ---------------------------------------------------------------- boucles sans couture
# Le bruit est tiré dans le domaine des fréquences : sa période est exactement la durée du
# fichier, il n'y a donc aucun raccord à cacher.

def noise(sec: float, shape: list[tuple[float, float]]) -> np.ndarray:
    """Bruit périodique d'écart type 1. `shape` : points (fréquence en Hz, niveau en dB)."""
    n = int(sec * SR)
    f = np.fft.rfftfreq(n, 1 / SR)
    gain = np.interp(np.log2(np.maximum(f, 1e-3)), [np.log2(p[0]) for p in shape], [p[1] for p in shape])
    s = 10 ** (gain / 20) * (rng.standard_normal(len(f)) + 1j * rng.standard_normal(len(f)))
    s[0] = 0
    x = np.fft.irfft(s, n)
    return x / x.std()


def swell(sec: float, lo: float, hi: float, depth: float) -> np.ndarray:
    """Enveloppe aléatoire périodique, moyenne 1, lente (Hz entre lo et hi)."""
    e = noise(sec, [(lo * 0.5, -60), (lo, 0), (hi, 0), (hi * 2, -60)])
    return np.maximum(1 + depth * e, 0.05)


def grains(sec: float, per_second: float, grain, lo: float = 0.2) -> np.ndarray:
    """Petits événements semés au hasard ; ce qui dépasse la fin revient au début."""
    out = np.zeros(int(sec * SR))
    for _ in range(int(sec * per_second)):
        g = grain() * rng.uniform(lo, 1.0) ** 2
        i = rng.integers(0, len(out))
        out[(i + np.arange(len(g))) % len(out)] += g
    return out / (out.std() + 1e-9)


def click(freq: float, sec: float, noisy: float = 0.5) -> np.ndarray:
    x = t(sec)
    return (np.sin(2 * np.pi * freq * x + rng.uniform(0, 6)) * (1 - noisy) + rng.standard_normal(len(x)) * noisy * 0.6) * np.exp(-5 * x / sec) * np.minimum(x * 3000, 1)


def bubble(lo: float, hi: float) -> np.ndarray:
    f, sec = rng.uniform(lo, hi), rng.uniform(0.02, 0.07)
    x = t(sec)
    return np.sin(2 * np.pi * (f * x + f * 4 * x * x)) * np.sin(np.pi * x / sec) ** 2


def wide(make) -> np.ndarray:
    """Deux tirages indépendants : un par oreille, avec une part commune."""
    a, b, c = make(), make(), make()
    return np.stack([a + 0.6 * c, b + 0.6 * c], axis=1)


def loops() -> None:
    # Glisse. Chaque neige a sa couleur : damée = craie, poudre = souffle feutré,
    # glace = sifflement et claquements, lourde = grave et mouillée.
    save("glisse_damee", noise(13, [(80, -30), (350, -8), (1300, 0), (3200, -5), (9000, -22), (18000, -50)]) * swell(13, 6, 22, 0.22) * swell(13, 0.3, 1.2, 0.10)
         + 0.35 * grains(13, 130, lambda: click(rng.uniform(1200, 3600), 0.007, 0.8)), 0.7)
    save("glisse_poudre", noise(15, [(50, -26), (130, -3), (320, 0), (900, -9), (2600, -24), (9000, -52)]) * swell(15, 0.5, 2.5, 0.22), 0.7)
    save("glisse_glace", noise(14, [(200, -40), (900, -14), (2600, -6), (5200, 0), (8200, -6), (15000, -30)]) * swell(14, 9, 34, 0.30)
         + 0.9 * grains(14, 46, lambda: click(rng.choice([620, 940, 1380, 1900]) * rng.uniform(0.93, 1.07), 0.022, 0.25)), 0.7)
    save("glisse_lourde", noise(16, [(50, -22), (150, 0), (420, -3), (1100, -12), (4000, -36), (9000, -60)]) * swell(16, 2, 9, 0.28)
         + 0.45 * grains(16, 60, lambda: bubble(180, 620)), 0.7)
    save("carre", noise(12, [(200, -34), (700, -9), (1500, 0), (2900, -4), (7000, -20), (15000, -48)]) * swell(12, 14, 48, 0.34), 0.7)
    save("derapage", noise(13.5, [(90, -26), (260, -4), (700, 0), (2000, -5), (6000, -18), (15000, -46)]) * swell(13.5, 18, 70, 0.42) * swell(13.5, 1, 4, 0.15), 0.7)
    save("eau_glisse", noise(12.5, [(100, -26), (400, -7), (1500, 0), (4500, -4), (9000, -14), (17000, -40)]) * swell(12.5, 4, 16, 0.24)
         + 0.4 * grains(12.5, 90, lambda: bubble(350, 1500)), 0.7)
    # Air
    save("vent", wide(lambda: noise(17, [(35, -14), (90, 0), (260, -5), (700, -17), (2500, -38), (9000, -66)]) * swell(17, 0.12, 0.7, 0.24)), 0.75)
    save("sifflement", wide(lambda: sum(noise(15, [(f * 0.80, -60), (f * 0.97, 0), (f * 1.03, 0), (f * 1.25, -60)])
                                        * np.maximum(swell(15, 0.1, 0.5, 0.65) - 0.35, 0) for f in (410, 545, 730, 960))), 0.6)
    save("foret", wide(lambda: noise(17.5, [(90, -30), (300, -9), (800, 0), (2200, -6), (5200, -18), (12000, -46)]) * swell(17.5, 0.08, 0.45, 0.32)), 0.6)
    save("sommet", wide(lambda: noise(16.5, [(40, -10), (110, 0), (420, -7), (1500, -20), (5000, -34), (12000, -60)]) * swell(16.5, 0.1, 0.9, 0.36)), 0.65)
    # Remontée : moteur lointain (nombre entier de cycles) et galets de pylône.
    sec = 14.0
    x = t(sec)
    hum = sum(g * np.sin(2 * np.pi * round(f * sec) / sec * x + p)
              for f, g, p in ((49, 1, 0), (98.1, 0.6, 1), (147.3, 0.22, 2), (196.4, 0.16, 3), (294.7, 0.06, 4)))
    roll = np.zeros(len(x))
    for k in range(28):
        i = int((k * 0.5 + rng.normal(0, 0.012)) * SR)
        g = click(rng.uniform(240, 330), 0.06, 0.35) * (1.0 if k % 7 < 4 else 0.5)
        roll[(i + np.arange(len(g))) % len(roll)] += g
    save("remontee", hum * 0.5 * swell(sec, 0.2, 0.9, 0.10) + 0.10 * noise(sec, [(100, -20), (300, 0), (900, -12), (4000, -40)]) + 0.5 * roll, 0.55)


# ---------------------------------------------------------------- bruits brefs

SOFT = [(50, -14), (140, 0), (500, -6), (1600, -18), (6000, -44)]
CRISP = [(150, -22), (500, -5), (1500, 0), (4000, -7), (11000, -28)]


def puff(sec: float, shape: list[tuple[float, float]], decay: float, attack: float = 0.004) -> np.ndarray:
    x = t(sec)
    return noise(sec, shape) * np.minimum(x / attack, 1) * np.exp(-decay * x) * np.minimum((sec - x) * 30, 1)


def thump(f0: float, f1: float, sec: float, decay: float) -> np.ndarray:
    x = t(sec)
    f = f1 + (f0 - f1) * np.exp(-18 * x)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-decay * x) * np.minimum(x * 400, 1) * np.minimum((sec - x) * 30, 1)


def bird(left: float, right: float) -> np.ndarray:
    """Mésange imaginaire, assez loin, d'un côté ou de l'autre."""
    song = []
    for k in range(int(rng.uniform(2, 5))):
        for f, at in ((rng.uniform(4300, 4700), 0.0), (rng.uniform(3500, 3800), 0.13)):
            x = t(0.11)
            song.append((k * 0.30 + at, np.sin(2 * np.pi * f * x + 3.4 * np.sin(2 * np.pi * 26 * x)) * np.sin(np.pi * x / 0.11) ** 1.5))
    s = mix(song, 1.9)
    for d, g in ((0.047, 0.35), (0.113, 0.25), (0.21, 0.16)):
        n = int(d * SR)
        s[n:] += g * s[:-n]
    return np.stack([s * left, s * right], axis=1)


def shots() -> None:
    r = rng.uniform
    for i in range(1, 4):
        save(f"reception_douce_{i}", mix([(0, puff(0.9, SOFT, r(5, 7), 0.02)), (0, 0.9 * thump(r(80, 95), 45, 0.4, 13)),
                                          (0.05, 0.25 * puff(0.8, CRISP, 6, 0.05))], 0.95), 0.75)
        save(f"reception_{i}", mix([(0, 0.8 * puff(0.5, CRISP, r(11, 15))), (0, 1.8 * thump(r(120, 150), 55, 0.4, 14)),
                                    (r(0.03, 0.06), 0.5 * puff(0.4, CRISP, 16)), (0.004, 0.5 * click(r(300, 380), 0.05, 0.3))], 0.65), 0.8)
        parts = [(0, puff(1.6, SOFT, 2.6, 0.02)), (0.02, 0.5 * puff(1.5, CRISP, 3.0, 0.03))]
        at = 0.0
        for k in range(5):   # le corps roule : chocs de plus en plus espacés et faibles
            parts += [(at, (1.6 - 0.28 * k) * thump(r(85, 130), 48, 0.3, 15)), (at, (0.9 - 0.15 * k) * puff(0.3, SOFT, 14))]
            at += r(0.15, 0.24) * (1 + 0.2 * k)
        save(f"chute_{i}", mix(parts, 1.7), 0.8)
        save(f"baton_{i}", mix([(0, puff(0.12, CRISP, 45, 0.001)), (0, 0.5 * click(r(1700, 2300), 0.03, 0.4)), (0.03, 0.3 * puff(0.12, SOFT, 30))], 0.17), 0.5)
        x = t(1.1)   # la glace d'un lac chante : les aigus arrivent avant les graves
        sing = np.sin(2 * np.pi * np.cumsum(190 + r(1300, 2300) * np.exp(-x * r(9, 15))) / SR) * np.exp(-4.5 * x)
        save(f"glace_{i}", mix([(0, sing), (0, 1.3 * click(r(900, 1500), 0.03, 0.8)), (r(0.03, 0.07), 0.8 * click(r(500, 900), 0.05, 0.6)),
                                (r(0.10, 0.18), 0.4 * sing[:SR // 2] * np.linspace(1, 0, SR // 2))], 1.15), 0.65)
        drops = [(0.08 + 0.7 * r(0, 1) ** 1.5, r(0.15, 0.5) * bubble(500, 1900)) for _ in range(26)]
        save(f"eau_{i}", mix([(0, puff(0.9, [(100, -20), (350, -3), (1200, 0), (4000, -5), (11000, -22)], r(5, 7), 0.012)),
                              (0, 0.7 * thump(170, 70, 0.3, 16))] + drops, 1.0), 0.7)
    for i in range(1, 3):
        save(f"saut_{i}", mix([(0, 0.8 * puff(0.45, CRISP, 9, 0.03)), (0.02, 0.5 * puff(0.4, SOFT, 9, 0.03))], 0.5), 0.5)
        falling = noise(1.4, CRISP) * np.interp(t(1.4), [0, 0.25, 0.5, 1.4], [0, 0.05, 0.4, 0]) * swell(1.4, 6, 20, 0.4)
        save(f"arbre_{i}", mix([(0, 2.2 * thump(r(190, 230), 95, 0.35, 16)), (0, click(r(420, 520), 0.10, 0.2)), (0, 0.5 * puff(0.3, CRISP, 16)), (0.05, falling)], 1.45), 0.8)
    save("oiseau_1", bird(1.0, 0.35), 0.35)
    save("oiseau_2", bird(0.4, 1.0), 0.35)


def bell(freq: float, sec: float, soft: float = 4.0) -> np.ndarray:
    x = t(sec)
    return (np.sin(2 * np.pi * freq * x) + 0.35 * np.sin(4 * np.pi * freq * x) * np.exp(-6 * x)
            + 0.12 * np.sin(6 * np.pi * freq * x) * np.exp(-9 * x)) * np.exp(-soft * x) * np.minimum(x * 200, 1)


def mix(parts: list[tuple[float, np.ndarray]], sec: float) -> np.ndarray:
    out = np.zeros(int(sec * SR))
    for start, p in parts:
        i = max(0, int(start * SR))
        n = min(len(p), len(out) - i)
        out[i:i + n] += p[:n]
    return out


def music() -> np.ndarray:
    """Balade lente : accords de piano électrique feutré, basse ronde, notes égrenées."""
    note = lambda n: 440 * 2 ** ((n - 69) / 12)
    beat = 60 / 72
    chords = [[50, 57, 61, 66], [47, 54, 57, 62], [43, 55, 59, 62], [45, 52, 57, 61],
              [50, 57, 61, 64], [42, 54, 57, 61], [43, 55, 59, 66], [45, 55, 57, 64]]
    scale = [62, 64, 66, 69, 71, 74, 76, 78]
    length = len(chords) * 4 * beat * 2
    parts: list[tuple[float, np.ndarray]] = []
    for rep in range(2):
        for i, ch in enumerate(chords):
            start = (rep * len(chords) + i) * 4 * beat
            for j, n in enumerate(ch):
                x = t(4 * beat + 1.6)
                env = np.minimum(x * 14, 1) * np.exp(-0.75 * x)
                trem = 1 + 0.12 * np.sin(2 * np.pi * 4.2 * x)
                parts.append((start + j * 0.035, 0.20 * env * trem * (np.sin(2 * np.pi * note(n) * x) + 0.22 * np.sin(4 * np.pi * note(n) * x))))
            x = t(3.6 * beat)
            parts.append((start, 0.30 * np.exp(-0.9 * x) * np.minimum(x * 30, 1) * np.sin(2 * np.pi * note(ch[0] - 12) * x)))
            for b in range(8):
                if rng.random() < (0.36 if rep == 0 else 0.52):
                    n = scale[rng.integers(0, len(scale))]
                    parts.append((start + b * beat / 2 + rng.normal(0, 0.006), 0.13 * bell(note(n), 1.8, 2.6)))
    tail = 3.0
    x = mix(parts, length + tail)
    x[:int(tail * SR)] += x[-int(tail * SR):]
    x = x[:-int(tail * SR)]
    wet = np.zeros_like(x)
    for d, g in ((0.031, 0.3), (0.047, 0.26), (0.083, 0.2), (0.127, 0.16), (0.211, 0.12), (0.34, 0.08)):
        wet += np.roll(x, int(d * SR)) * g
    y = sosfilt(butter(2, 5200, "lowpass", fs=SR, output="sos"), np.tile(x + wet, 2))[len(x):]
    return y


def main() -> None:
    loops()
    shots()
    save("chime", mix([(0, bell(659, 1.4)), (0.11, bell(880, 1.4)), (0.22, bell(1109, 1.6))], 1.9), 0.55)
    save("secret", mix([(i * 0.085, bell(f, 1.2)) for i, f in enumerate((587, 740, 880, 1175, 1480))], 1.7), 0.5)
    save("click", bell(740, 0.16, 26), 0.4)
    save("hover", bell(990, 0.08, 50), 0.18)
    save("gate", mix([(0, bell(988, 0.4, 10)), (0.05, bell(1318, 0.5, 9))], 0.6), 0.4)
    save("miss", bell(262, 0.35, 11), 0.4)
    x = t(0.22)
    save("photo", band(rng.standard_normal(len(x)), 1500, 7000) * (np.exp(-70 * x) + 0.8 * np.exp(-90 * np.abs(x - 0.09))), 0.6)
    save("music", music(), 0.6)


if __name__ == "__main__":
    main()
