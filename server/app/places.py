"""
Hledání nejbližšího místa, kam odpad vyhodit.

Primárně používá lokální data/places.json (celý Moravskoslezský kraj, v paměti = milisekundy).
Pokud je uživatel mimo pokrytí lokálních dat (např. jiný kraj v ČR), server automaticky
dotáže OpenStreetMap (Overpass API) v okolí jeho polohy, doplní adresu a oblast nacachuje.
"""

import json
import math
import threading
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from .waste_guide import CATEGORIES, OSTRAVA_EXTRA_OSM

DATA_FILE = Path(__file__).resolve().parent.parent / "data" / "places.json"
DEFAULT_MAX_DISTANCE_M = 30_000  # 30 km – nezobrazovat nesmyslně vzdálená místa přes půl republiky
LIVE_CACHE_TTL_S = 6 * 3600
OVERPASS_ENDPOINTS = (
    "https://overpass.openstreetmap.fr/api/interpreter",
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
)
PHOTON_REVERSE_URL = "https://photon.komoot.io/reverse"


def _distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6_371_000
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _overpass_query(query: str, timeout: int = 12) -> List[Dict]:
    body = urllib.parse.urlencode({"data": query}).encode()
    for endpoint in OVERPASS_ENDPOINTS:
        req = urllib.request.Request(
            endpoint,
            data=body,
            headers={"User-Agent": "recycle-ai-live/1.0"},
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as res:
                raw = res.read().decode("utf-8", errors="replace")
                data = json.loads(raw)
                elements = data.get("elements")
                if isinstance(elements, list):
                    return elements
        except Exception:
            continue
    return []


def _format_area(city: str, district: str) -> str:
    city = city.strip()
    district = district.strip()
    if district.lower().startswith("nečleněn"):
        district = ""
    if city and district and district.lower() != city.lower():
        if city.lower() in district.lower():
            return district
        return f"{city} – {district}"
    return city or district


def _build_address_from_tags(tags: Dict, fallback_area: str = "") -> str:
    street = (tags.get("addr:street") or "").strip()
    houseno = (
        tags.get("addr:housenumber")
        or tags.get("addr:streetnumber")
        or tags.get("addr:conscriptionnumber")
        or ""
    ).strip()
    place_tag = (tags.get("addr:place") or "").strip()
    street_part = f"{street} {houseno}".strip() if street else f"{place_tag} {houseno}".strip()

    city = (tags.get("addr:city") or "").strip()
    district = (tags.get("addr:suburb") or "").strip()
    area_part = _format_area(city, district) or fallback_area

    if street_part and area_part:
        if area_part.lower() in street_part.lower() or (
            city and street_part.lower().startswith(city.lower())
        ):
            return street_part
        return f"{street_part}, {area_part}"
    return street_part or area_part


def _reverse_geocode_photon(lat: float, lon: float) -> str:
    url = f"{PHOTON_REVERSE_URL}?lat={lat:.6f}&lon={lon:.6f}&lang=default"
    req = urllib.request.Request(url, headers={"User-Agent": "recycle-ai-live/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=3) as res:
            data = json.loads(res.read().decode("utf-8", errors="replace"))
        feats = data.get("features") or []
        if not feats:
            return ""
        props = feats[0].get("properties") or {}
        street = (props.get("street") or "").strip()
        houseno = (props.get("housenumber") or "").strip()
        street_part = f"{street} {houseno}".strip() if street else ""
        city = (props.get("city") or props.get("town") or props.get("village") or "").strip()
        district = (props.get("district") or props.get("locality") or "").strip()
        area_part = _format_area(city, district)
        if street_part and area_part:
            return f"{street_part}, {area_part}"
        return street_part or area_part or (props.get("county") or "").strip()
    except Exception:
        return ""


def _simplify_osm(el: Dict, fallback_area: str = "") -> Optional[Dict]:
    tags = el.get("tags") or {}
    lat = el.get("lat") or (el.get("center") or {}).get("lat")
    lon = el.get("lon") or (el.get("center") or {}).get("lon")
    if not lat or not lon:
        return None
    if tags.get("amenity") == "pharmacy":
        kind = "pharmacy"
    elif tags.get("recycling_type") == "centre":
        kind = "centre"
    else:
        kind = "container"
    return {
        "id": f"{el['type']}/{el['id']}",
        "lat": round(lat, 6),
        "lon": round(lon, 6),
        "kind": kind,
        "name": tags.get("name") or tags.get("operator") or "",
        "address": _build_address_from_tags(tags, fallback_area=fallback_area),
        "opening_hours": tags.get("opening_hours", ""),
        "accepts": sorted(
            k.split(":", 1)[1]
            for k, v in tags.items()
            if k.startswith("recycling:") and v == "yes"
        ),
        "_has_street": bool((tags.get("addr:street") or tags.get("addr:place") or "").strip()),
    }


class Places:
    def __init__(self, path: Path = DATA_FILE) -> None:
        data = json.loads(path.read_text()) if path.exists() else {"places": [], "source": ""}
        self.places: List[Dict] = data["places"]
        self.source: str = data.get("source", "")
        # Bounding box lokálního datasetu (Moravskoslezský kraj) pro rychlé rozhodnutí,
        # kdy stačí lokální data a kdy dotázat Overpass v okolí polohy uživatele.
        if self.places:
            self._min_lat = min(p["lat"] for p in self.places)
            self._max_lat = max(p["lat"] for p in self.places)
            self._min_lon = min(p["lon"] for p in self.places)
            self._max_lon = max(p["lon"] for p in self.places)
        else:
            self._min_lat = self._max_lat = self._min_lon = self._max_lon = 0.0
        self._live_lock = threading.Lock()
        # (grid_lat, grid_lon, radius_m) -> (timestamp, list_of_places)
        self._live_cache: Dict[Tuple[int, int, int], Tuple[float, List[Dict]]] = {}
        self._addr_cache: Dict[str, str] = {}

    def _in_local_bounds(self, lat: float, lon: float, margin: float = 0.05) -> bool:
        if not self.places:
            return False
        return (
            self._min_lat - margin <= lat <= self._max_lat + margin
            and self._min_lon - margin <= lon <= self._max_lon + margin
        )

    def _accepts(self, place: Dict, category: str) -> bool:
        cat = CATEGORIES[category]
        if place["kind"] not in cat["kinds"]:
            return False
        if place["kind"] in ("centre", "pharmacy"):
            return True  # sběrný dvůr bere (skoro) všechno, lékárna léky
        accepted = cat["osm"]
        if "ostrava" in place["address"].lower():
            accepted = accepted + OSTRAVA_EXTRA_OSM.get(category, [])
        return any(a in place["accepts"] for a in accepted)

    def _fetch_live_around(self, lat: float, lon: float, radius_m: int) -> List[Dict]:
        # Zaokrouhlení na ~2 km buňky pro efektivní cache při přepínání kategorií
        step = 0.02 if radius_m <= 5_000 else 0.08
        key = (round(lat / step), round(lon / step), radius_m)
        now = time.time()
        with self._live_lock:
            cached = self._live_cache.get(key)
            if cached and now - cached[0] < LIVE_CACHE_TTL_S:
                return cached[1]

        query = f"""[out:json][timeout:12];
(
  nwr["amenity"="recycling"](around:{radius_m},{lat:.5f},{lon:.5f});
  nwr["amenity"="pharmacy"](around:{radius_m},{lat:.5f},{lon:.5f});
);
out center tags;
is_in({lat:.5f},{lon:.5f})->.a;
area.a["boundary"="administrative"]["admin_level"~"^(8|9|10)$"];
out tags;
"""
        elements = _overpass_query(query, timeout=12)
        city = ""
        district = ""
        for el in elements:
            if el.get("type") == "area":
                tags = el.get("tags") or {}
                lvl = str(tags.get("admin_level", ""))
                name = (tags.get("name") or "").strip()
                if lvl == "8" and not city:
                    city = name
                elif lvl in ("9", "10") and not district:
                    district = name
        fallback_area = _format_area(city, district)

        live_places: List[Dict] = []
        for el in elements:
            if el.get("type") == "area":
                continue
            item = _simplify_osm(el, fallback_area=fallback_area)
            if item is not None:
                live_places.append(item)

        with self._live_lock:
            if len(self._live_cache) > 128:
                self._live_cache.clear()
            self._live_cache[key] = (now, live_places)
        return live_places

    def _enrich_live_addresses(self, items: List[Dict]) -> List[Dict]:
        """Doplní přesnou ulici a obec k live výsledkům, které ji neměly v OSM tazích."""
        need = [p for p in items if not p.get("_has_street") and p["id"] not in self._addr_cache][:10]
        if need:
            with ThreadPoolExecutor(max_workers=5) as ex:
                results = list(ex.map(lambda p: _reverse_geocode_photon(p["lat"], p["lon"]), need))
            for p, resolved in zip(need, results):
                if resolved:
                    self._addr_cache[p["id"]] = resolved
        return [{**p, "address": self._addr_cache.get(p["id"]) or p["address"]} for p in items]

    def _search_list(
        self,
        pool: List[Dict],
        category: str,
        lat: float,
        lon: float,
        limit: int,
        max_distance_m: Optional[int],
    ) -> List[Dict]:
        found = []
        for p in pool:
            if not self._accepts(p, category):
                continue
            dist = round(_distance_m(lat, lon, p["lat"], p["lon"]))
            if max_distance_m and max_distance_m > 0 and dist > max_distance_m:
                continue
            found.append({**p, "distance_m": dist})
        found.sort(key=lambda p: p["distance_m"])
        return found[:limit]

    def nearest(
        self,
        category: str,
        lat: float,
        lon: float,
        limit: int = 5,
        max_distance_m: Optional[int] = DEFAULT_MAX_DISTANCE_M,
    ) -> List[Dict]:
        if category not in CATEGORIES:
            return []

        # 1. Rychlé lokální hledání (Moravskoslezský kraj)
        if self._in_local_bounds(lat, lon):
            local = self._search_list(self.places, category, lat, lon, limit, max_distance_m)
            if local:
                return local

        # 2. Uživatel je mimo lokální dataset -> automatický live dotaz na OSM kolem jeho polohy
        for radius in (3_000, 12_000):
            if max_distance_m and max_distance_m > 0 and radius > max_distance_m:
                radius = max_distance_m
            live_pool = self._fetch_live_around(lat, lon, radius)
            found = self._search_list(live_pool, category, lat, lon, limit, max_distance_m)
            if len(found) >= min(limit, 3) or radius == 12_000:
                if found:
                    return self._enrich_live_addresses(found)
        return []
