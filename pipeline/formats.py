"""Fichiers de données du jeu : tout est sans perte. Même lecture dans game/core/station_data.gd (octets).

Une grille à 4 octets par case (relief en float32, surface, arbres) est une image WebP sans perte ; le reste est en gzip.
"""
from __future__ import annotations

import gzip
import io
import json
from pathlib import Path

import numpy as np
from PIL import Image


def lire(path: Path) -> bytes:
    brut = path.read_bytes()
    if brut[:4] == b"RIFF":
        return Image.open(io.BytesIO(brut)).convert("RGBA").tobytes()
    return gzip.decompress(brut)


def ecrire_grille(path: Path, a: np.ndarray) -> None:
    """`a` : une grille de float32, ou d'octets par groupes de quatre."""
    a = np.ascontiguousarray(a)
    b = io.BytesIO()
    Image.fromarray(a.view(np.uint8).reshape(a.shape[0], -1, 4)).save(b, "WEBP", lossless=True, exact=True, quality=100, method=5)
    path.write_bytes(b.getvalue())


def ecrire_gz(path: Path, data: bytes) -> None:
    path.write_bytes(gzip.compress(data, 9, mtime=0))


def ecrire_arbres(path: Path, a: np.ndarray) -> None:
    """Quatre octets par arbre, sur des lignes de 2048 : la texture que lit la forêt lointaine."""
    plein = np.zeros((max(1, -(-len(a) // 2048)) * 2048, 4), np.uint8)
    plein[:len(a)] = a
    ecrire_grille(path, plein.reshape(-1, 2048, 4))


def lire_arbres(folder: Path) -> np.ndarray:
    n = sum(b[3] for b in json.loads((folder / "nature.json").read_text(encoding="utf-8"))["blocks"])
    return np.frombuffer(lire(folder / "nature.bin"), np.uint8).reshape(-1, 4)[:n]


def lire_json(path: Path) -> dict:
    return json.loads(gzip.decompress(path.read_bytes()))


def ecrire_json(path: Path, doc: dict) -> None:
    ecrire_gz(path, json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode())
