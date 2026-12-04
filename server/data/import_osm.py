"""
Stáhne z OpenStreetMap místa, kam se dá odpad vyhodit, a uloží je do JSON pro server.

  - kontejnery a sběrné dvory (amenity=recycling)
  - lékárny (amenity=pharmacy) – berou staré léky

Spuštění (ze složky server/):
  .venv/bin/python data/import_osm.py                 # Ostrava (výchozí)
  .venv/bin/python data/import_osm.py --bbox 49.55,17.95,50.10,18.55 --out data/places_msk.json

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

OVERPASS = "https://overpass-api.de/api/interpreter"
OSTRAVA_BBOX = "49.75,18.10,49.90,18.40"  # jih,západ,sever,východ


def fetch(bbox: str) -> list:
    query = f"""
    [out:json][timeout:90];
    ( nwr["amenity"="recycling"]({bbox});
      nwr["amenity"="pharmacy"]({bbox}); );
    out center tags;
    """
    body = urllib.parse.urlencode({"data": query}).encode()
    for attempt in range(5):
        req = urllib.request.Request(OVERPASS, data=body, headers={"User-Agent": "recycle-ai-import"})
        try:
            with urllib.request.urlopen(req, timeout=120) as res:
                return json.load(res)["elements"]
        except Exception as e:  # server bývá přetížený -> zkusit znovu s čekáním
            wait = 10 * 2 ** attempt
            print(f"Overpass selhal ({e}), zkouším znovu za {wait} s…", file=sys.stderr)
            time.sleep(wait)
    raise SystemExit("Overpass je nedostupný, zkus to později.")


def simplify(el: dict) -> dict:
    tags = el.get("tags", {})
    lat = el.get("lat") or el.get("center", {}).get("lat")
    lon = el.get("lon") or el.get("center", {}).get("lon")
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
        "accepts": sorted(k.split(":", 1)[1] for k, v in tags.items()
                          if k.startswith("recycling:") and v == "yes"),
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--bbox", default=OSTRAVA_BBOX)
    ap.add_argument("--out", default=str(Path(__file__).parent / "places.json"))
    args = ap.parse_args()

    places = [simplify(e) for e in fetch(args.bbox)]
    places = [p for p in places if p["lat"] and p["lon"]]
    out = {
        "source": "© přispěvatelé OpenStreetMap (ODbL)",
        "bbox": args.bbox,
        "downloaded": time.strftime("%Y-%m-%d"),
        "places": places,
    }
    Path(args.out).write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    kinds = {k: sum(p["kind"] == k for p in places) for k in ("container", "centre", "pharmacy")}
    print(f"Uloženo {len(places)} míst do {args.out}: {kinds}")


if __name__ == "__main__":
    main()
