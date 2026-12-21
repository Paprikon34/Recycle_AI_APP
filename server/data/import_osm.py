"""
Stáhne z OpenStreetMap místa, kam se dá odpad vyhodit, a uloží je do JSON pro server.

  - kontejnery a sběrné dvory (amenity=recycling)
  - lékárny (amenity=pharmacy) – berou staré léky

Spuštění (ze složky server/):
  python3 data/import_osm.py                             # Moravskoslezský kraj (CZ-80, výchozí)
  python3 data/import_osm.py --bbox 49.75,18.10,49.90,18.40  # jen vybraný obdélník

Data © přispěvatelé OpenStreetMap, licence ODbL – v appce musí být uvedeno.
Pouštěj jen občas (např. jednou za měsíc), veřejný Overpass server je sdílený.
"""

import argparse
import json
import math
import sys
import time
import urllib.parse
import urllib.request
from collections import defaultdict
from pathlib import Path

OVERPASS_ENDPOINTS = [
    "https://overpass.openstreetmap.fr/api/interpreter",
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
]
DEFAULT_ISO = "CZ-80"  # Moravskoslezský kraj
STREET_MAX_DIST_M = 150.0


def _overpass(query: str) -> list:
    body = urllib.parse.urlencode({"data": query}).encode()
    for attempt in range(len(OVERPASS_ENDPOINTS) * 2):
        endpoint = OVERPASS_ENDPOINTS[attempt % len(OVERPASS_ENDPOINTS)]
        req = urllib.request.Request(
            endpoint, data=body, headers={"User-Agent": "recycle-ai-import/2.0"}
        )
        try:
            with urllib.request.urlopen(req, timeout=240) as res:
                raw = res.read().decode("utf-8", errors="replace")
                data = json.loads(raw)
                elements = data.get("elements")
                if not elements:
                    raise ValueError("prázdná odpověď")
                return elements
        except Exception as e:  # server bývá přetížený -> zkusit další mirror / počkat
            wait = 3 if attempt < len(OVERPASS_ENDPOINTS) else 10
            print(f"Overpass ({endpoint}) selhal ({e}), zkouším další za {wait} s…", file=sys.stderr)
            time.sleep(wait)
    raise SystemExit("Overpass je nedostupný, zkus to později.")


def fetch(iso_region: str | None = DEFAULT_ISO, bbox: str | None = None) -> list:
    if bbox:
        query = f"""
        [out:json][timeout:120];
        ( nwr["amenity"="recycling"]({bbox});
          nwr["amenity"="pharmacy"]({bbox}); );
        out center tags;
        """
    else:
        query = f"""
        [out:json][timeout:180];
        area["ISO3166-2"="{iso_region}"]->.region;
        ( nwr["amenity"="recycling"](area.region);
          nwr["amenity"="pharmacy"](area.region); );
        out center tags;
        """
    return _overpass(query)


def fetch_admin_boundaries(iso_region: str | None = DEFAULT_ISO, bbox: str | None = None) -> list:
    """Stáhne hranice obcí (admin_level 8) a částí obcí (9, 10) + body sídel pro přiřazení lokality."""
    if bbox:
        query = f"""
        [out:json][timeout:180];
        ( relation["boundary"="administrative"]["admin_level"~"^(8|9|10)$"]({bbox});
          node["place"~"^(city|town|village|suburb|quarter|hamlet|neighbourhood)$"]({bbox}); );
        out geom;
        """
    else:
        query = f"""
        [out:json][timeout:180];
        area["ISO3166-2"="{iso_region}"]->.region;
        ( relation["boundary"="administrative"]["admin_level"~"^(8|9|10)$"](area.region);
          node["place"~"^(city|town|village|suburb|quarter|hamlet|neighbourhood)$"](area.region); );
        out geom;
        """
    return _overpass(query)


def fetch_named_streets(iso_region: str | None = DEFAULT_ISO, bbox: str | None = None) -> list:
    """Stáhne pojmenované ulice (střed + geometrie zjednodušeně po bodech) pro doplnění ulice ke kontejnerům."""
    if bbox:
        query = f"""
        [out:json][timeout:180];
        way["highway"]["name"]({bbox});
        out geom qt;
        """
    else:
        query = f"""
        [out:json][timeout:240];
        area["ISO3166-2"="{iso_region}"]->.region;
        way["highway"]["name"](area.region);
        out geom qt;
        """
    return _overpass(query)


def _dist_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    # Rychlá equirectangular aproximace přesná na <0.2 % pro krátké vzdálenosti
    dy = (lat2 - lat1) * 111_320.0
    dx = (lon2 - lon1) * 111_320.0 * math.cos(math.radians((lat1 + lat2) * 0.5))
    return math.hypot(dx, dy)


def _stitch_rings(ways: list[list[tuple[float, float]]]) -> list[list[tuple[float, float]]]:
    """Spojí navazující OSM cesty do uzavřených polygonů."""
    remaining = [w for w in ways if len(w) >= 2]
    rings: list[list[tuple[float, float]]] = []
    while remaining:
        ring = list(remaining.pop(0))
        changed = True
        while changed and ring[0] != ring[-1]:
            changed = False
            for i, w in enumerate(remaining):
                if w[0] == ring[-1]:
                    ring.extend(w[1:])
                    remaining.pop(i)
                    changed = True
                    break
                if w[-1] == ring[-1]:
                    ring.extend(reversed(w[:-1]))
                    remaining.pop(i)
                    changed = True
                    break
                if w[-1] == ring[0]:
                    ring = w[:-1] + ring
                    remaining.pop(i)
                    changed = True
                    break
                if w[0] == ring[0]:
                    ring = list(reversed(w[1:])) + ring
                    remaining.pop(i)
                    changed = True
                    break
        if len(ring) >= 4:
            rings.append(ring)
    return rings


def _point_in_ring(lat: float, lon: float, ring: list[tuple[float, float]]) -> bool:
    inside = False
    n = len(ring)
    j = n - 1
    for i in range(n):
        yi, xi = ring[i]
        yj, xj = ring[j]
        if ((yi > lat) != (yj > lat)) and (
            lon < (xj - xi) * (lat - yi) / ((yj - yi) or 1e-12) + xi
        ):
            inside = not inside
        j = i
    return inside


class LocationIndex:
    """Rychlé lokální přiřazení obce, městské části a nejbližší ulice k souřadnicím."""

    def __init__(self, admin_elements: list, street_elements: list) -> None:
        # Polygons by admin_level: list of (name, bbox, outer_rings, inner_rings)
        self.polygons: dict[int, list] = {8: [], 9: [], 10: []}
        self.place_nodes: list[tuple[float, float, str, str]] = []

        for el in admin_elements:
            tags = el.get("tags", {})
            name = (tags.get("name") or "").strip()
            if not name:
                continue
            if el.get("type") == "node":
                lat, lon = el.get("lat"), el.get("lon")
                if lat and lon:
                    self.place_nodes.append((lat, lon, name, tags.get("place", "")))
                continue
            if el.get("type") != "relation":
                continue
            try:
                level = int(tags.get("admin_level", "0"))
            except ValueError:
                continue
            if level not in self.polygons:
                continue

            outer_ways: list[list[tuple[float, float]]] = []
            inner_ways: list[list[tuple[float, float]]] = []
            for m in el.get("members", []):
                if m.get("type") != "way" or not m.get("geometry"):
                    continue
                pts = [(p["lat"], p["lon"]) for p in m["geometry"]]
                if m.get("role") == "inner":
                    inner_ways.append(pts)
                else:
                    outer_ways.append(pts)
            outers = _stitch_rings(outer_ways)
            inners = _stitch_rings(inner_ways)
            if not outers:
                continue
            all_pts = [pt for r in outers for pt in r]
            bbox = (
                min(p[0] for p in all_pts),
                max(p[0] for p in all_pts),
                min(p[1] for p in all_pts),
                max(p[1] for p in all_pts),
            )
            self.polygons[level].append((name, bbox, outers, inners))

        # Spatial grid (~500 m cells) for named streets
        self.cell_deg = 0.005
        self.street_grid: dict[tuple[int, int], list[tuple[float, float, str]]] = defaultdict(list)
        for el in street_elements:
            name = (el.get("tags", {}).get("name") or "").strip()
            geom = el.get("geometry") or []
            if not name or not geom:
                continue
            # Index every vertex + midpoint of long segments for accurate nearest-street matching
            prev = None
            for p in geom:
                lat, lon = p["lat"], p["lon"]
                self._add_street_pt(lat, lon, name)
                if prev is not None and _dist_m(prev[0], prev[1], lat, lon) > 80:
                    self._add_street_pt((prev[0] + lat) * 0.5, (prev[1] + lon) * 0.5, name)
                prev = (lat, lon)

    def _add_street_pt(self, lat: float, lon: float, name: str) -> None:
        key = (int(lat / self.cell_deg), int(lon / self.cell_deg))
        self.street_grid[key].append((lat, lon, name))

    def _find_admin(self, lat: float, lon: float, level: int) -> str:
        for name, (min_lat, max_lat, min_lon, max_lon), outers, inners in self.polygons[level]:
            if not (min_lat <= lat <= max_lat and min_lon <= lon <= max_lon):
                continue
            if any(_point_in_ring(lat, lon, r) for r in outers) and not any(
                _point_in_ring(lat, lon, r) for r in inners
            ):
                return name
        return ""

    def _nearest_place_node(self, lat: float, lon: float) -> str:
        best_name = ""
        best_dist = float("inf")
        for nlat, nlon, name, _ in self.place_nodes:
            d = _dist_m(lat, lon, nlat, nlon)
            if d < best_dist:
                best_dist = d
                best_name = name
        return best_name if best_dist <= 10_000 else ""

    def nearest_street(self, lat: float, lon: float, max_dist_m: float = STREET_MAX_DIST_M) -> str:
        cx, cy = int(lat / self.cell_deg), int(lon / self.cell_deg)
        best_name = ""
        best_dist = max_dist_m
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for slat, slon, name in self.street_grid.get((cx + dx, cy + dy), ()):
                    d = _dist_m(lat, lon, slat, slon)
                    if d < best_dist:
                        best_dist = d
                        best_name = name
        return best_name

    def describe(self, lat: float, lon: float, tags: dict) -> str:
        # 1. Ulice / popisné místo z tagů, jinak nejbližší pojmenovaná ulice
        street = (tags.get("addr:street") or "").strip()
        houseno = (
            tags.get("addr:housenumber")
            or tags.get("addr:streetnumber")
            or tags.get("addr:conscriptionnumber")
            or ""
        ).strip()
        place_tag = (tags.get("addr:place") or "").strip()

        if street:
            street_part = f"{street} {houseno}".strip()
        elif place_tag:
            street_part = f"{place_tag} {houseno}".strip()
        else:
            street_part = self.nearest_street(lat, lon)

        # 2. Obec a městská část z tagů nebo přesného polygonu admin_level 8 / 9 / 10
        city = (tags.get("addr:city") or "").strip() or self._find_admin(lat, lon, 8)
        district = (
            (tags.get("addr:suburb") or "").strip()
            or self._find_admin(lat, lon, 9)
            or self._find_admin(lat, lon, 10)
        )
        if district.lower().startswith("nečleněn"):
            district = ""
        if not city:
            city = self._nearest_place_node(lat, lon)

        # Složení obce a části bez duplicit (např. "Ostrava – Poruba" nebo "Ostrava-Jih")
        area_part = ""
        if city and district and district.lower() != city.lower():
            if city.lower() in district.lower():
                area_part = district
            else:
                area_part = f"{city} – {district}"
        else:
            area_part = city or district

        # Složení ulice a obce bez duplicit
        if street_part and area_part:
            if area_part.lower() in street_part.lower() or (
                city and street_part.lower().startswith(city.lower())
            ):
                return street_part
            return f"{street_part}, {area_part}"
        return street_part or area_part


def simplify(el: dict, loc_index: LocationIndex | None = None) -> dict | None:
    tags = el.get("tags", {})
    lat = el.get("lat") or el.get("center", {}).get("lat")
    lon = el.get("lon") or el.get("center", {}).get("lon")
    if not lat or not lon:
        return None
    if tags.get("amenity") == "pharmacy":
        kind = "pharmacy"
    elif tags.get("recycling_type") == "centre":
        kind = "centre"
    else:
        kind = "container"
    address = (
        loc_index.describe(lat, lon, tags)
        if loc_index is not None
        else " ".join(x for x in (tags.get("addr:street"), tags.get("addr:housenumber")) if x)
    )
    return {
        "id": f"{el['type']}/{el['id']}",
        "lat": round(lat, 6),
        "lon": round(lon, 6),
        "kind": kind,
        "name": tags.get("name") or tags.get("operator") or "",
        "address": address,
        "opening_hours": tags.get("opening_hours", ""),
        # OSM klíče recycling:* = yes, např. ["plastic", "paper", "glass"]
        "accepts": sorted(
            k.split(":", 1)[1]
            for k, v in tags.items()
            if k.startswith("recycling:") and v == "yes"
        ),
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--iso", default=DEFAULT_ISO, help="ISO3166-2 kód kraje (výchozí CZ-80 = MSK)")
    ap.add_argument("--bbox", default=None, help="Volitelný bbox jih,západ,sever,východ místo --iso")
    ap.add_argument("--out", default=str(Path(__file__).parent / "places.json"))
    args = ap.parse_args()

    print("1/3 Stahuji kontejnery, sběrné dvory a lékárny z OpenStreetMap…", file=sys.stderr)
    elements = fetch(iso_region=args.iso, bbox=args.bbox)
    print(f"    Staženo {len(elements)} objektů.", file=sys.stderr)

    print("2/3 Stahuji hranice obcí a městských částí…", file=sys.stderr)
    admin_elements = fetch_admin_boundaries(iso_region=args.iso, bbox=args.bbox)
    print(f"    Staženo {len(admin_elements)} územních prvků.", file=sys.stderr)

    print("3/3 Stahuji pojmenované ulice…", file=sys.stderr)
    street_elements = fetch_named_streets(iso_region=args.iso, bbox=args.bbox)
    print(f"    Staženo {len(street_elements)} úseků ulic.", file=sys.stderr)

    loc_index = LocationIndex(admin_elements, street_elements)
    places = [p for e in elements if (p := simplify(e, loc_index)) is not None]
    out = {
        "source": "© přispěvatelé OpenStreetMap (ODbL)",
        "region": args.bbox or f"Moravskoslezský kraj ({args.iso})",
        "downloaded": time.strftime("%Y-%m-%d"),
        "places": places,
    }
    Path(args.out).write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    kinds = {k: sum(p["kind"] == k for p in places) for k in ("container", "centre", "pharmacy")}
    with_addr = sum(bool(p["address"]) for p in places)
    print(f"Uloženo {len(places)} míst do {args.out}: {kinds} (s lokalitou: {with_addr}/{len(places)})")


if __name__ == "__main__":
    main()
