"""Synthèse de tous les sons du jeu : aucun fichier audio extérieur, donc aucune licence à gérer."""
from __future__ import annotations

import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

from .config import ROOT

SR = 44100
OUT = ROOT / "game" / "audio"
rng = np.random.default_rng(4)


def t(sec: float) -> np.ndarray:
    return np.arange(int(sec * SR)) / SR


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(butter(2, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def loopable(x: np.ndarray, fade: float = 1.0) -> np.ndarray:
    """Fond la fin dans le début pour une boucle sans claquement."""
    n = int(fade * SR)
    w = np.sqrt(np.linspace(0, 1, n))
    head = x[:n] * w + x[-n:] * w[::-1]
    return np.concatenate([head, x[n:-n]])


def save(name: str, x: np.ndarray, peak: float = 0.8) -> None:
    x = x / (np.abs(x).max() + 1e-9) * peak
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        with wave.open(f.name, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((x * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f.name, "-c:a", "libvorbis", "-q:a", "4", str(OUT / f"{name}.ogg")], check=True)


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
    n = rng.standard_normal
    x = t(9)
    gust = 0.65 + 0.35 * np.sin(2 * np.pi * x / 4.1) * np.sin(2 * np.pi * x / 2.7 + 1)
    save("wind", loopable(band(n(len(x)), 180, 750) * gust), 0.7)
    x = t(5)
    save("snow", loopable(band(n(len(x)), 900, 5200) * (0.8 + 0.2 * np.sin(2 * np.pi * 3.1 * x)), 0.6), 0.6)
    save("carve", loopable(band(n(len(x)), 420, 2400) * (0.7 + 0.3 * band(n(len(x)), 4, 18) * 6), 0.6), 0.7)
    save("lift", loopable(0.5 * np.sin(2 * np.pi * 82 * x) + 0.25 * np.sin(2 * np.pi * 164.6 * x)
                          + 0.3 * band(n(len(x)), 120, 480) * (1 + 0.6 * np.sign(np.sin(2 * np.pi * 1.7 * x))), 0.6), 0.5)
    save("chime", mix([(0, bell(659, 1.4)), (0.11, bell(880, 1.4)), (0.22, bell(1109, 1.6))], 1.9), 0.55)
    save("secret", mix([(i * 0.085, bell(f, 1.2)) for i, f in enumerate((587, 740, 880, 1175, 1480))], 1.7), 0.5)
    save("click", bell(740, 0.16, 26), 0.4)
    save("hover", bell(990, 0.08, 50), 0.18)
    save("gate", mix([(0, bell(988, 0.4, 10)), (0.05, bell(1318, 0.5, 9))], 0.6), 0.4)
    save("miss", bell(262, 0.35, 11), 0.4)
    x = t(0.4)
    save("jump", band(n(len(x)), 500, 3000) * np.exp(-9 * x), 0.5)
    x = t(0.6)
    save("land", band(n(len(x)), 90, 900) * np.exp(-11 * x) + 0.6 * np.sin(2 * np.pi * 70 * x) * np.exp(-16 * x), 0.8)
    x = t(0.9)
    save("crash", band(n(len(x)), 150, 2600) * np.exp(-5 * x) * (1 + np.sin(2 * np.pi * 9 * x)), 0.7)
    x = t(0.22)
    save("photo", band(n(len(x)), 1500, 7000) * (np.exp(-70 * x) + 0.8 * np.exp(-90 * np.abs(x - 0.09))), 0.6)
    save("music", music(), 0.6)


if __name__ == "__main__":
    main()
