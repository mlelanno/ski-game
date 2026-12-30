"""Sons du jeu, montés à partir de vrais enregistrements libres (CC0 et CC-BY).

`python -m pipeline.audio` télécharge les prises de audio_sources.json dans le cache, les
nettoie, monte les boucles et les bruits brefs de game/audio/ et réécrit docs/credits/v3_son.md.
Une boucle est une mosaïque de passages réels en fondu croisé, refermée sur elle-même.
"""
from __future__ import annotations

import json
import urllib.request

import numpy as np
import soundfile as sf
from scipy.ndimage import maximum_filter1d, uniform_filter1d
from scipy.signal import butter, istft, lfilter, resample_poly, sosfiltfilt, stft

from .config import CACHE, ROOT

SR = 44100
OUT = ROOT / "game" / "audio"
PRISES = CACHE / "sons"
SOURCES: dict[str, dict] = json.loads((ROOT / "pipeline" / "audio_sources.json").read_text("utf8"))
CREDITS = ROOT / "docs" / "credits" / "v3_son.md"
usage: dict[str, set[str]] = {}

# ------------------------------------------------------------------ table de montage
# Boucle : durée (s), niveau (LUFS), stéréo, passe-haut, passe-bas, longueur d'un passage,
# part gardée (du plus calme 0 au plus fort 1), passages [prise, début, fin].
SKI = ["567839", 6.0, 154.0]
BOUCLES = {
    # engins : ralenti et plein régime d'un deux-temps, toile au vent
    "moteur_bas_1": (17, -23, 0, 40, 9000, 2.2, (0.05, 0.6), [["450034", 149, 184]]),
    "moteur_bas_2": (20, -23, 0, 40, 9000, 2.2, (0.05, 0.6), [["450034", 149, 184]]),
    "moteur_haut_1": (18, -21, 0, 60, 12000, 2.5, (0.05, 0.6), [["450034", 24, 58]]),
    "moteur_haut_2": (21, -21, 0, 60, 12000, 2.5, (0.05, 0.6), [["450034", 24, 58]]),
    "voile_1": (17, -26, 0, 70, 12000, 1.4, (0.05, 0.7), [["541088", 2.5, 6.5], ["541088", 19.5, 26.6], ["541088", 37.8, 43]]),
    "voile_2": (19, -26, 0, 70, 12000, 1.4, (0.05, 0.7), [["541088", 2.5, 6.5], ["541088", 19.5, 26.6], ["541088", 37.8, 43]]),
    "glisse_damee_1": (30, -24, 0, 90, 13000, 1.6, (0.10, 0.62), [["567839", 6, 82]]),
    "glisse_damee_2": (34, -24, 0, 90, 13000, 1.6, (0.10, 0.62), [["567839", 82, 154], ["567839", 168, 196]]),
    "glisse_poudre_1": (18, -26, 0, 60, 13000, 5.0, (0, 1), [["612662", 0, 11.4], ["612663", 0, 11.9]]),
    "glisse_poudre_2": (17, -26, 0, 60, 13000, 4.0, (0, 1), [["612664", 0, 9.9], ["612665", 0, 11.9]]),
    "glisse_glace_1": (15, -23, 0, 260, 15000, 1.3, (0, 1), [["826196", 0.3, 5.5], ["593623", 0.15, 0.95],
        ["593623", 1.5, 2.8], ["593623", 3.25, 4.1], ["420634", 6.9, 9.6], ["420634", 12.8, 17.0], ["592379", 0.4, 1.6]]),
    "glisse_glace_2": (20, -23, 0, 300, 15000, 1.2, "aigu", [["567839", 6, 154]]),
    "glisse_lourde_1": (30, -24, 0, 110, 9000, 2.5, (0.1, 0.9), [["243987", 3, 88]]),
    "glisse_lourde_2": (26, -24, 0, 110, 9000, 2.5, (0.1, 0.9), [["243987", 106, 180]]),
    "carre_1": (22, -23, 0, 180, 14000, 1.3, (0.60, 0.93), [["567839", 6, 82]]),
    "carre_2": (25, -23, 0, 180, 14000, 1.3, (0.60, 0.93), [["567839", 82, 196]]),
    "derapage_1": (16, -21, 0, 120, 15000, 1.2, (0.84, 1), [SKI]),
    "derapage_2": (15, -21, 0, 220, 15000, 1.3, (0, 1), [["450847", 0.3, 1.9], ["450847", 2.45, 4.3],
        ["450847", 5.15, 6.8], ["450847", 7.7, 9.05], ["420634", 6.9, 9.6], ["420634", 12.8, 17.0], ["592379", 0.4, 1.7]]),
    "eau_glisse_1": (17, -24, 0, 120, 12000, 3.0, (0, 1), [["260131", 1.9, 18.0]]),
    "eau_glisse_2": (16, -24, 0, 150, 12000, 3.0, (0, 1), [["449005", 111.5, 117.5], ["221764", 0.6, 14.0]]),
    "vent_doux_1": (40, -27, 1, 60, 9000, 8.0, (0, 1), [["688841", 1, 52]]),
    "vent_doux_2": (45, -27, 1, 60, 9000, 8.0, (0, 1), [["688841", 60, 134]]),
    "vent_1": (45, -24, 1, 60, 12000, 8.0, (0, 1), [["51037", 1, 66]]),
    "vent_2": (38, -24, 1, 60, 12000, 8.0, (0, 1), [["719095", 1, 49]]),
    "vent_fort_1": (45, -22, 1, 110, 13000, 7.0, (0.3, 1), [["575245", 1, 98]]),
    "vent_fort_2": (50, -22, 1, 110, 13000, 7.0, (0.3, 1), [["575245", 102, 206]]),
    "foret_1": (60, -26, 1, 80, 11000, 10.0, (0, 1), [["260670", 100, 300]]),
    "foret_2": (32, -26, 1, 80, 11000, 8.0, (0, 1), [["530908", 0.5, 40.5]]),
    "sommet_1": (50, -26, 1, 70, 9000, 8.0, (0, 1), [["135193", 1, 118]]),
    "sommet_2": (45, -26, 1, 70, 9000, 8.0, (0, 1), [["462172", 10, 133]]),
    "remontee_1": (45, -26, 1, 70, 12000, 8.0, (0, 1), [["263134", 1, 16], ["263134", 18, 64]]),
    "remontee_2": (42, -26, 1, 170, 12000, 8.0, (0, 1), [["533015", 18, 66]]),
    "torrent_1": (45, -24, 1, 90, 13000, 8.0, (0, 1), [["869104", 30, 200]]),
    "torrent_2": (40, -24, 1, 90, 13000, 8.0, (0, 1), [["584595", 1, 64]]),
}
# Bruit bref : nombre de variantes, durée (s), niveau (LUFS de l'instant fort), passe-haut,
# passe-bas, retrait du souffle (0 à 1), tranches [prise, début, fin] où chercher les événements ;
# « + » superpose une seconde couche plus faible.
BREFS = {
    "voile_claque": (4, 0.60, -22, 90, 13000, 0.4, [["541088", 19.5, 27]]),
    "pas": (8, 0.50, -27, 90, 12000, 0.6, [["554326", 26, 70]]),
    "baton": (6, 0.24, -27, 250, 13000, 0.4, [["614137", 0, 16]]),
    "saut": (4, 0.55, -25, 90, 11000, 0.5, [["382270", 15, 45]]),
    "reception": (6, 0.55, -20, 45, 12000, 0.5, [["554326", 236, 312]]),
    "reception_douce": (5, 0.90, -23, 50, 3600, 0.5, [["382270", 45, 72]]),
    "chute": (4, 1.70, -18, 40, 12000, 0.4, [["675895", 4, 23.8]], "+", 0.35, [["378358", 0.4, 9.2]]),
    "arbre": (5, 1.10, -18, 45, 14000, 0.3, [["550918", 0.3, 15]], "+", 0.7, [["33206", 14, 33]]),
    "roche": (4, 0.60, -19, 60, 12000, 0.4, [["753925", 0.1, 12]], "+", 0.5, [["675895", 4, 23.8]]),
    "metal": (5, 0.90, -20, 120, 11000, 0.4, [["188206", 0.1, 33]]),
    "glace": (6, 0.55, -23, 150, 14000, 0.4, [["342546", 0.3, 6.5], ["268023", 1, 41]]),
    "eau": (6, 1.30, -20, 60, 12000, 0.3, [["449005", 11, 29], ["449005", 63, 100]]),
    "mesange": (5, 1.80, -26, 2200, 13000, 0.9, [["825281", 7.5, 47]]),
    "pic": (3, 1.60, -26, 1100, 12000, 0.9, [["824907", 15, 102]]),
    "corbeau": (3, 1.50, -26, 450, 9000, 0.9, [["849152", 1, 11]]),
    "pylone": (5, 0.90, -25, 150, 9000, 0.6, [["631819", 5, 180]]),
    "click": (4, 0.13, -27, 250, 9000, 0.4, [["519453", 0.3, 11.5]]),
    "hover": (3, 0.07, -34, 500, 5000, 0.4, [["519453", 0.3, 11.5]]),
    "gate": (3, 0.90, -25, 400, 11000, 0.4, [["213125", 26.5, 33.5]]),
    "miss": (2, 0.40, -23, 60, 4000, 0.3, [["547414", 0, 0.5], ["550918", 0.3, 2]]),
    "photo": (3, 0.45, -26, 150, 12000, 0.4, [["170229", 0, 0.28], ["155385", 3, 17.5]]),
}
# Notes de vrai glockenspiel, rejouées à une autre hauteur (demi-tons, instant en s).
CARILLONS = {
    "chime": (1.7, -24, [("348905", 0, 0.0), ("348905", 5, 0.09)]),
    "secret": (2.4, -24, [("348885", 0, 0.0), ("348885", 4, 0.13), ("348885", 7, 0.26), ("348885", 12, 0.42)]),
}
MUSIQUES = {"musique_1": ("sunset_plains", -24), "musique_2": ("calm_track", -24)}


# ------------------------------------------------------------------ outils
def prise(nom: str, a: float = 0, b: float | None = None, pour: str = "") -> np.ndarray:
    """Passage (n, 2) d'une prise, à 44,1 kHz."""
    usage.setdefault(nom, set()).add(pour.rstrip("_0123456789"))
    s = SOURCES[nom]
    p = PRISES / s["fichier"]
    if not p.exists():
        PRISES.mkdir(parents=True, exist_ok=True)
        q = urllib.request.Request(s["audio"], headers={"User-Agent": "GrandDomaine/3"})
        p.write_bytes(urllib.request.urlopen(q, timeout=300).read())
    with sf.SoundFile(p) as f:
        f.seek(int(a * f.samplerate))
        x = f.read(-1 if b is None else int((b - a) * f.samplerate), always_2d=True)
        sr = f.samplerate
    x = x[:, [0, -1]]
    return x if sr == SR else resample_poly(x, SR, sr, axis=0)


def filtre(x: np.ndarray, bas: float, haut: float) -> np.ndarray:
    return sosfiltfilt(butter(2, [bas, min(haut, 21000)], "bandpass", fs=SR, output="sos"), x, axis=0)


def rms(x: np.ndarray, sec: float) -> np.ndarray:
    m = (x ** 2).mean(1) if x.ndim > 1 else x ** 2
    return np.sqrt(np.maximum(uniform_filter1d(m, max(int(sec * SR), 1)), 1e-14))


def lufs(x: np.ndarray, bloc: float = 0.4, fort: bool = False) -> float:
    """Niveau intégré ITU-R BS.1770 (48 kHz ramené à 44,1). `fort` : le bloc le plus fort."""
    if x.ndim == 1:
        x = x[:, None]
    y = lfilter([1.5308412300, -2.6509799952, 1.1690790799], [1, -1.6636551132, 0.7125954280], x, axis=0)
    y = lfilter([1, -2, 1], [1, -1.9891696736, 0.9891990357], y, axis=0)
    n = min(int(bloc * SR), len(y))
    p = (y ** 2).sum(1)
    b = np.array([p[i:i + n].mean() for i in range(0, len(p) - n + 1, max(n // 4, 1))]) + 1e-14
    if fort:
        return float(-0.691 + 10 * np.log10(b.max()))
    L = -0.691 + 10 * np.log10(b)
    b = b[L > -70] if (L > -70).any() else b
    b = b[-0.691 + 10 * np.log10(b) > -0.691 + 10 * np.log10(b.mean()) - 10]
    return float(-0.691 + 10 * np.log10(b.mean()))


def debruite(x: np.ndarray, part: float) -> np.ndarray:
    """Retire le souffle constant : profil pris dans les instants les plus calmes de la tranche."""
    f, _, z = stft(x.T, SR, nperseg=1024, noverlap=768)
    p = np.abs(z)
    fond = np.quantile(p, 0.15, axis=2, keepdims=True) * 2.2
    g = np.clip(1 - part * (fond / (p + 1e-12)) ** 2, 1 - part * 0.97, 1)
    g = uniform_filter1d(g, 3, axis=2)
    return istft(z * g, SR, nperseg=1024, noverlap=768)[1].T[:len(x)]


def calme_les_pics(x: np.ndarray, rapport: float = 4.5) -> np.ndarray:
    """Baisse seulement les claquements qui dépassent `rapport` fois le niveau voisin."""
    a = np.abs(x).max(1)
    pic = maximum_filter1d(a, int(0.004 * SR))
    g = np.minimum(1, rapport * rms(x, 0.5) / (pic + 1e-9))
    return x * uniform_filter1d(g, int(0.004 * SR))[:, None]


def ecrit(nom: str, x: np.ndarray, niveau: float, fort: bool = False, qualite: float = 0.55) -> None:
    x = x * 10 ** ((niveau - lufs(x, 0.1 if fort else 0.4, fort)) / 20)
    crete = np.abs(x).max()
    if crete > 0.89:   # jamais au-dessus de -1 dB
        x = x * 0.89 / crete
    with sf.SoundFile(OUT / f"{nom}.ogg", "w", SR, x.shape[1], format="OGG", subtype="VORBIS",
                      compression_level=qualite) as f:
        for i in range(0, len(x), SR):
            f.write(x[i:i + SR])


# ------------------------------------------------------------------ boucles
def signature(x: np.ndarray) -> np.ndarray:
    f = np.fft.rfftfreq(len(x), 1 / SR)
    p = np.abs(np.fft.rfft(x.mean(1))) ** 2
    bords = np.geomspace(100, 14000, 13)
    return np.array([10 * np.log10(p[(f >= a) & (f < b)].mean() + 1e-12) for a, b in zip(bords[:-1], bords[1:])])


def boucle(nom: str) -> dict:
    sec, niveau, stereo, bas, haut, long, part, passages = BOUCLES[nom]
    rng = np.random.default_rng(sum(map(ord, nom)))
    fondu = min(0.45 * long, 2.0)
    L, F = int(long * SR), int(fondu * SR)
    bouts, places = [], []
    for k, (p, a, b) in enumerate(passages):
        x = prise(p, a, b, nom)
        x = calme_les_pics(filtre(x if stereo else x.mean(1, keepdims=True), bas, haut))
        n = max((len(x) - L) // (L - F) + 1, 0)
        reste = len(x) - L if n else 0
        for i in range(n):
            d = int(i * reste / max(n - 1, 1))
            bouts.append(x[d:d + L])
            places.append((p, k, d))
    sig = np.array([signature(b) for b in bouts])
    force = sig.mean(1)
    if part == "aigu":   # passages les plus durs : part d'aigu la plus forte
        force = sig[:, 7:].mean(1) - sig[:, 1:6].mean(1)
        part = (0.55, 1.0)
    garde = np.where((force >= np.quantile(force, part[0])) & (force <= np.quantile(force, part[1])))[0]
    n = max(round(sec * SR / (L - F)), 2)
    total = n * (L - F)
    # Chaque passage sert une fois avant de resservir ; on enchaîne vers un timbre proche.
    def memes(i: int, j: int) -> bool:
        return places[i][:2] == places[j][:2] and abs(places[i][2] - places[j][2]) < L

    ordre, dispo, peignes = [], [], 0
    for _ in range(n):
        if not dispo:
            dispo = list(garde)
        # Deux passages qui partagent un bout de la même prise feraient un effet de peigne
        # dans le fondu : jamais voisins, y compris le dernier avec le premier.
        voisins = ordre[-1:] + (ordre[:1] if len(ordre) == n - 1 else [])
        libres = [c for c in dispo if not any(memes(c, v) for v in voisins)]
        if not libres:
            libres = [c for c in garde if not any(memes(c, v) for v in voisins)] or dispo
            peignes += any(memes(libres[0], v) for v in voisins)
        choix = rng.permutation(libres)[:4]
        if ordre:
            choix = sorted(choix, key=lambda c: np.abs(sig[c] - sig[ordre[-1]]).mean())
        ordre.append(int(choix[0]))
        if choix[0] in dispo:
            dispo.remove(choix[0])
    y = np.zeros((total, bouts[0].shape[1]))
    w = np.ones(L)
    w[:F] = np.sin(np.linspace(0, np.pi / 2, F))
    w[-F:] = np.cos(np.linspace(0, np.pi / 2, F))
    for i, j in enumerate(ordre):
        b = bouts[j] / (np.sqrt((bouts[j] ** 2).mean()) + 1e-9)
        y[(i * (L - F) + np.arange(L)) % total] += b * w[:, None]
    # Aplanit les bosses : c'est le jeu qui fait monter et descendre le son. Le tour complet
    # est traité en cercle, la couture reste donc invisible.
    lent = 0.35 if not stereo else 2.5
    e = np.sqrt(uniform_filter1d((y ** 2).mean(1), int(lent * SR), mode="wrap"))
    y *= np.clip((np.median(e) / (e + 1e-9)) ** (0.8 if not stereo else 0.45), 0.35, 2.5)[:, None]
    ecrit(nom, y, niveau)
    return {"passages": n, "distincts": len(set(ordre)), "peignes": peignes, "s": total / SR}


# ------------------------------------------------------------------ bruits brefs
def evenements(tranches: list, nb: int, duree: float, bas: float, haut: float, part: float, nom: str) -> list[np.ndarray]:
    """Les `nb` attaques les plus nettes des tranches, espacées, réparties entre les prises."""
    trouve = []
    for t, (p, a, b) in enumerate(tranches):
        x = prise(p, a, b, nom).mean(1, keepdims=True)
        if len(x) > SR:
            x = debruite(x, part)
        marge = int(0.012 * SR)
        x = np.pad(filtre(x, bas, haut), ((marge, int(duree * SR)), (0, 0)))
        e = rms(x, 0.02)
        n = int(max(duree, 0.35) * SR)
        libre = e.copy()
        for rang in range(nb):
            i = int(libre.argmax())
            if libre[i] < 0.12 * e.max():
                break
            # remonte jusqu'au début de l'attaque
            fen = e[max(i - int(0.25 * min(duree, 1.2) * SR), 0):i + 1]
            faible = np.where(fen < 0.12 * e[i])[0]
            d = i - (len(fen) - 1 - (faible[-1] if len(faible) else 0))
            d = max(d - marge, 0)
            trouve.append((rang, t, x[d:d + int(duree * SR)]))
            libre[max(i - n, 0):i + n] = 0
    trouve.sort(key=lambda q: q[:2])
    sorties = []
    for _, _, y in trouve[:nb]:
        n, m, q = len(y), int(0.003 * SR), int(0.4 * len(y))
        y = y.copy()
        y[:m] *= np.linspace(0, 1, m)[:, None]
        y[n - q:] *= (np.cos(np.linspace(0, np.pi / 2, q)) ** 2)[:, None]
        sorties.append(y)
    return sorties


def bref(nom: str) -> dict:
    nb, duree, niveau, bas, haut, part, tranches, *plus = BREFS[nom]
    y = evenements(tranches, nb, duree, bas, haut, part, nom)
    if plus:
        z = evenements(plus[2], nb, duree, bas, haut, part, nom)
        for i in range(len(y)):
            c = z[i % len(z)]
            y[i] = y[i] / np.abs(y[i]).max() + plus[1] * c / np.abs(c).max()
    for i, x in enumerate(y):
        ecrit(f"{nom}_{i + 1}", x, niveau, True)
    return {"variantes": len(y), "s": duree}


def carillon(nom: str) -> dict:
    duree, niveau, notes = CARILLONS[nom]
    y = np.zeros((int(duree * SR), 1))
    for p, demi, t in notes:
        x = filtre(debruite(prise(p, 0, None, nom).mean(1, keepdims=True), 0.8), 400, 12000)
        x = resample_poly(x, 1000, round(1000 * 2 ** (demi / 12)), axis=0)
        i = int(t * SR)
        n = min(len(x), len(y) - i)
        y[i:i + n] += x[:n] * 0.8
    q = int(0.5 * len(y))
    y[-q:] *= (np.cos(np.linspace(0, np.pi / 2, q)) ** 2)[:, None]
    ecrit(f"{nom}_1", y, niveau, True)
    return {"variantes": 1, "s": duree}


def musique(nom: str) -> dict:
    p, niveau = MUSIQUES[nom]
    x = prise(p, 0, None, nom)
    n = int(2 * SR)
    x[:n] *= np.linspace(0, 1, n)[:, None]
    x[-n:] *= np.linspace(1, 0, n)[:, None]
    ecrit(nom, x, niveau, qualite=0.7)
    return {"s": len(x) / SR}


def credits() -> None:
    L = ["# Crédits : sons de la V3", "",
         "Écrit par `python -m pipeline.audio`. Chaque licence a été lue sur la page du fichier. "
         "Aucune prise « NC », « ND » ou sans licence claire.", "",
         "Modifications communes : coupe, filtrage, retrait du souffle, niveau, fondus croisés, conversion en OGG. "
         "Les prises de Freesound sont les aperçus publics de la page, sous la même licence.", "",
         "| Son du jeu | Prise | Auteur | Licence |", "|---|---|---|---|"]
    lien = {"CC0 1.0": "https://creativecommons.org/publicdomain/zero/1.0/",
            "CC-BY 3.0": "https://creativecommons.org/licenses/by/3.0/", "CC-BY 4.0": "https://creativecommons.org/licenses/by/4.0/"}
    for n in sorted(usage, key=lambda n: (SOURCES[n]["licence"] == "CC0 1.0", sorted(usage[n]))):
        s = SOURCES[n]
        L.append(f"| {', '.join(sorted(usage[n]))} | [{s['titre'].replace('|', '/')}]({s['page']}) | {s['auteur']} | [{s['licence']}]({lien[s['licence']]}) |")
    CREDITS.parent.mkdir(parents=True, exist_ok=True)
    CREDITS.write_text("\n".join(L) + "\n", "utf8", newline="\n")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for table, faire in ((BOUCLES, boucle), (BREFS, bref), (CARILLONS, carillon), (MUSIQUES, musique)):
        for nom in table:
            print(f"{nom:18s}", faire(nom), flush=True)
    inutiles = set(SOURCES) - set(usage)
    assert not inutiles, f"sources sans emploi : {inutiles}"
    credits()


if __name__ == "__main__":
    main()
