"""La carte du monde du menu a un fond fin sous chaque station."""
import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
CARTE = json.loads((ROOT / "game/data/monde/carte.json").read_text(encoding="utf-8"))


@pytest.mark.parametrize("fiche", sorted((ROOT / "stations").glob("*.json")), ids=lambda f: f.stem)
@pytest.mark.parametrize("genre,marge,finesse", [("regions", 2.0, 55), ("massifs", 0.3, 180)])
def test_fond_sous_la_station(fiche, genre, marge, finesse):
    b = json.loads(fiche.read_text(encoding="utf-8"))["bbox"]
    lat, lon = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    assert any(c["cadre"][0] + marge < lon < c["cadre"][2] - marge and c["cadre"][1] + marge < lat < c["cadre"][3] - marge
               and c["large"] / (c["cadre"][2] - c["cadre"][0]) >= finesse for c in CARTE[genre])
