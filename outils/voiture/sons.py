"""Sons de la Logan : diesel quatre cylindres, démarreur, portière. Tout est synthétisé, rien d'enregistré.

python outils/voiture/sons.py  ->  game/audio/logan_*.wav
"""
import wave
from pathlib import Path

import numpy as np

F = 22050
OU = Path(__file__).parents[2] / "game/audio"
hasard = np.random.default_rng(2009)


def ecrire(nom, x, niveau=0.8):
    x = np.tanh(x / np.abs(x).max() * 1.3)
    x = (x / np.abs(x).max() * niveau * 32767).astype("<i2")
    with wave.open(str(OU / f"logan_{nom}.wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(F)
        w.writeframes(x.tobytes())


def moteur(tours, cycles, graves, claque, souffle):
    """Boucle exacte de `cycles` cycles à quatre temps : chaque explosion résonne et claque un peu autrement."""
    n = int(round(cycles * 2 * 60 / tours * F))
    t = np.arange(int(0.12 * F)) / F
    coup = sum(a * np.exp(-t * k) * np.sin(2 * np.pi * f * t + ph) for f, a, k, ph in graves)
    x = np.zeros(n)
    force = [1.0, 0.90, 1.05, 0.94]
    for i in range(cycles * 4):
        p = int(i * n / (cycles * 4)) + int(hasard.normal(0, F * 0.00025))
        bruit = hasard.normal(size=len(t)) * np.exp(-t * 260)
        bruit = np.convolve(bruit, [0.25, 0.5, 0.25], "same") - np.convolve(bruit, np.ones(14) / 14, "same")
        g = force[i % 4] * hasard.normal(1.0, 0.05)
        np.add.at(x, (p + np.arange(len(t))) % n, g * (coup + claque * bruit))
    b = np.fft.rfft(hasard.normal(size=n))      # souffle d'admission, périodique lui aussi
    f = np.fft.rfftfreq(n, 1 / F)
    b *= np.exp(-((np.log(np.maximum(f, 1) / 420)) / 0.8) ** 2)
    b = np.fft.irfft(b, n)
    return x + souffle * b / b.std()


ecrire("ralenti", moteur(1000, 24, [(66, 1.0, 26, 0), (133, 0.75, 38, 0.6), (240, 0.40, 60, 0.2), (520, 0.18, 95, 0)], 0.75, 0.045))
ecrire("charge", moteur(2400, 48, [(80, 1.0, 34, 0), (160, 0.85, 44, 0.4), (320, 0.50, 70, 0.9), (610, 0.24, 110, 0), (980, 0.10, 150, 0)], 0.40, 0.10))

t = np.arange(int(0.85 * F)) / F      # démarreur : pignon qui peine sur chaque compression, puis le moteur prend
peine = 0.65 + 0.35 * np.sin(2 * np.pi * 9.5 * t)
phase = 2 * np.pi * np.cumsum(150 + 60 * peine) / F
x = (np.sin(phase) + 0.6 * np.sin(2.01 * phase) + 0.35 * np.sin(5.03 * phase)) * peine + 0.25 * hasard.normal(size=len(t))
ecrire("demarreur", x * np.minimum(t * 40, 1) * np.clip((0.85 - t) * 9, 0, 1), 0.45)

t = np.arange(int(0.35 * F)) / F      # portière : tôle creuse, puis la gâche
x = np.sin(2 * np.pi * 92 * t) * np.exp(-t * 26) + 0.6 * np.sin(2 * np.pi * 171 * t) * np.exp(-t * 38)
x += 0.5 * hasard.normal(size=len(t)) * np.exp(-t * 120)
k = int(0.035 * F)
x[k:] += 0.45 * hasard.normal(size=len(t) - k) * np.exp(-t[:-k] * 300)
ecrire("portiere", x, 0.8)