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
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

OVERPASS_ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
]
DEFAULT_ISO = "CZ-80"  # Moravskoslezský kraj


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

    body = urllib.parse.urlencode({"data": query}).encode()
    for attempt in range(len(OVERPASS_ENDPOINTS) * 2):
        endpoint = OVERPASS_ENDPOINTS[attempt % len(OVERPASS_ENDPOINTS)]
        req = urllib.request.Request(
            endpoint, data=body, headers={"User-Agent": "recycle-ai-import"}
        )
        try:
            with urllib.request.urlopen(req, timeout=180) as res:
                return json.load(res)["elements"]
        except Exception as e:  # server bývá přetížený -> zkusit další mirror / počkat
            wait = 3 if attempt < len(OVERPASS_ENDPOINTS) else 10
            print(f"Overpass ({endpoint}) selhal ({e}), zkouším další za {wait} s…", file=sys.stderr)
            time.sleep(wait)
    raise SystemExit("Overpass je nedostupný, zkus to později.")


def simplify(el: dict) -> dict | None:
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
    return {
        "id": f"{el['type']}/{el['id']}",
        "lat": round(lat, 6),
        "lon": round(lon, 6),
        "kind": kind,
        "name": tags.get("name") or tags.get("operator") or "",
        "address": " ".join(x for x in (tags.get("addr:street"), tags.get("addr:housenumber")) if x),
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

    elements = fetch(iso_region=args.iso, bbox=args.bbox)
    places = [p for e in elements if (p := simplify(e)) is not None]
    out = {
        "source": "© přispěvatelé OpenStreetMap (ODbL)",
        "region": args.bbox or f"Moravskoslezský kraj ({args.iso})",
        "downloaded": time.strftime("%Y-%m-%d"),
        "places": places,
    }
    Path(args.out).write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    kinds = {k: sum(p["kind"] == k for p in places) for k in ("container", "centre", "pharmacy")}
    print(f"Uloženo {len(places)} míst do {args.out}: {kinds}")


if __name__ == "__main__":
    main()
