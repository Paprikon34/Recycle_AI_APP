"""
Hledání nejbližšího místa, kam odpad vyhodit.

Data: data/places.json (stažené z OpenStreetMap skriptem data/import_osm.py).
Hledá se lokálně v paměti (pár tisíc bodů = milisekundy), bez volání cizích služeb.
"""

import json
import math
from pathlib import Path
from typing import Dict, List

from .waste_guide import CATEGORIES

DATA_FILE = Path(__file__).resolve().parent.parent / "data" / "places.json"


def _distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6_371_000
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


class Places:
    def __init__(self, path: Path = DATA_FILE) -> None:
        data = json.loads(path.read_text()) if path.exists() else {"places": [], "source": ""}
        self.places: List[Dict] = data["places"]
        self.source: str = data.get("source", "")

    def _accepts(self, place: Dict, category: str) -> bool:
        cat = CATEGORIES[category]
        if place["kind"] not in cat["kinds"]:
            return False
        if place["kind"] in ("centre", "pharmacy"):
            return True  # sběrný dvůr bere (skoro) všechno, lékárna léky
        return any(a in place["accepts"] for a in cat["osm"])

    def nearest(self, category: str, lat: float, lon: float, limit: int = 5) -> List[Dict]:
        if category not in CATEGORIES:
            return []
        found = [
            {**p, "distance_m": round(_distance_m(lat, lon, p["lat"], p["lon"]))}
            for p in self.places
            if self._accepts(p, category)
        ]
        found.sort(key=lambda p: p["distance_m"])
        return found[:limit]
