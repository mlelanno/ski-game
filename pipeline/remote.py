"""Lecture partielle de GeoTIFF distants (COG) par requêtes HTTPS vérifiées.

On passe par `requests` plutôt que par le client HTTP de GDAL : certificats,
reprises et erreurs 404 sont gérés au même endroit pour toutes les sources.
"""
from __future__ import annotations

import io
import time

import rasterio
import requests

from .osm import UA

BLOCK = 1 << 18
_session = requests.Session()
_session.headers.update(UA)


class MissingTile(Exception):
    """La tuile n'existe pas (pleine mer)."""


class HttpFile(io.RawIOBase):
    """Fichier distant en lecture seule, avec blocs gardés en mémoire."""

    def __init__(self, url: str) -> None:
        self.url, self.pos, self.blocks = url, 0, {}
        first = self._get(0, BLOCK - 1)
        self.size = int(first.headers["Content-Range"].split("/")[1])
        self.blocks[0] = first.content

    def _get(self, a: int, b: int) -> requests.Response:
        for i in range(6):
            try:
                r = _session.get(self.url, headers={"Range": f"bytes={a}-{b}"}, timeout=40)
                if r.status_code == 404:
                    raise MissingTile(self.url)
                if r.status_code == 206:
                    return r
            except requests.RequestException:
                pass
            time.sleep(1 + i)
        raise RuntimeError(f"téléchargement impossible : {self.url}")

    def readable(self) -> bool:
        return True

    def seekable(self) -> bool:
        return True

    def tell(self) -> int:
        return self.pos

    def seek(self, offset: int, whence: int = 0) -> int:
        self.pos = offset + (0, self.pos, self.size)[whence]
        return self.pos

    def read(self, n: int = -1) -> bytes:
        end = self.size if n is None or n < 0 else min(self.pos + n, self.size)
        if self.pos >= end:
            return b""
        i0, i1 = self.pos // BLOCK, (end - 1) // BLOCK
        todo = [i for i in range(i0, i1 + 1) if i not in self.blocks]
        if todo:  # une seule requête pour la plage manquante
            data = self._get(todo[0] * BLOCK, min((todo[-1] + 1) * BLOCK, self.size) - 1).content
            for k, i in enumerate(range(todo[0], todo[-1] + 1)):
                self.blocks[i] = data[k * BLOCK:(k + 1) * BLOCK]
        data = b"".join(self.blocks[i] for i in range(i0, i1 + 1))
        out = data[self.pos - i0 * BLOCK:end - i0 * BLOCK]
        self.pos = end
        return out


def open_cog(url: str) -> rasterio.DatasetReader:
    probe = HttpFile(url)  # lève MissingTile avant que GDAL ne masque l'erreur

    def opener(path: str, mode: str = "rb") -> io.RawIOBase:
        if not path.endswith(".tif"):
            raise FileNotFoundError(path)
        probe.seek(0)
        return probe

    return rasterio.open(url.replace("https://", "/distant/"), opener=opener)
