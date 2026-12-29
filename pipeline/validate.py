"""Compare chaque station générée aux chiffres officiels -> docs/VALIDATION.md."""
from __future__ import annotations

import json

from .config import OUTPUT, ROOT, all_ids, load_station

LIMITS = {"vertical_m": 0.10, "top_m": 0.03, "bottom_m": 0.06, "pistes": 0.35, "lifts": 0.25}
LABEL = {"vertical_m": "Dénivelé (m)", "top_m": "Point haut (m)", "bottom_m": "Point bas (m)",
         "pistes": "Pistes nommées", "lifts": "Remontées"}
MAX_SLOPE = 120  # au-delà, le tracé ou le relief est suspect


def measure(doc: dict) -> dict[str, float]:
    """Chiffres tirés du jeu : extrêmes des remontées, nombre de pistes et d'appareils."""
    lifts = doc["lifts"]
    top, bottom = max(l["top_m"] for l in lifts), min(l["bottom_m"] for l in lifts)
    return {"top_m": top, "bottom_m": bottom, "vertical_m": top - bottom,
            "pistes": sum(p["tracked"] for p in doc["pistes"]), "lifts": len(lifts)}


def gap(value: float, official: float) -> float:
    return (value - official) / official


def check(doc: dict) -> list[dict]:
    m = measure(doc)
    rows = []
    for key, limit in LIMITS.items():
        ref = doc["official"].get(key)
        if ref:
            e = gap(m[key], ref)
            rows.append({"key": key, "value": m[key], "official": ref, "gap": e, "alert": abs(e) > limit})
    return rows


def write_report() -> str:
    names = {"rge_alti": "RGE ALTI (IGN)", "copernicus": "Copernicus GLO-30", "usgs_3dep": "3DEP (USGS)", "swissalti3d": "swissALTI3D"}
    out = ["# Validation automatique", "",
           "Fichier généré par `python -m pipeline.validate`. Les mesures viennent du relief réel, avant exagération.",
           "Une alerte signale un écart au-delà du seuil ; elle ne bloque pas la génération.", ""]
    for i in all_ids():
        path = OUTPUT / i / "station.json"
        if not path.exists():
            continue
        doc = json.loads(path.read_text(encoding="utf-8"))
        sources = ", ".join(f"[{u.split('/')[2]}]({u})" for u in doc["official"]["sources"])
        out += [f"## {doc['name']}", "", f"Relief : {names[doc['relief_source']]}, maille {doc['cell']:g} m, exagération "
                f"x{doc['exaggeration']:g}. Chiffres de référence : {sources}.", "",
                "| Mesure | Jeu | Officiel | Écart | État |", "|---|---|---|---|---|"]
        for r in check(doc):
            out.append(f"| {LABEL[r['key']]} | {r['value']} | {r['official']} | {r['gap']:+.1%} | {'ALERTE' if r['alert'] else 'OK'} |")
        steep = [p for p in doc["pistes"] if p["tracked"] and p["max_slope_pct"] > MAX_SLOPE]
        out += ["", f"Pistes à pente suspecte (> {MAX_SLOPE} %) : {', '.join(p['name'] for p in steep) or 'aucune'}.", ""]
        out += ["| Piste | Couleur | Longueur | Dénivelé | Pente max (50 m) |", "|---|---|---|---|---|"]
        top = sorted((p for p in doc["pistes"] if p["tracked"]), key=lambda p: -p["length_m"])[:8]
        out += [f"| {p['name']} | {p['difficulty']} | {p['length_m']} m | {p['vertical_m']} m | {p['max_slope_pct']} % |" for p in top] + [""]
    text = "\n".join(out)
    (ROOT / "docs" / "VALIDATION.md").write_text(text, encoding="utf-8")
    return text


if __name__ == "__main__":
    print(write_report())
