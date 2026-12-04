"""
Co je to za odpad (label od AI) -> do jaké kategorie patří -> jaká místa na mapě ho berou.

LABELS:     klíč = název třídy, kterou vrací AI model (stejné názvy musí mít složky
            v trénovacím datasetu, viz training/README.md).
CATEGORIES: kam s tím. "osm" = hodnoty recycling:* z OpenStreetMap, podle kterých
            hledáme nejbližší místo (viz places.py). Sběrné dvory berou všechno kromě léků.

POZOR: Pravidla se liší podle obce (např. kam patří nápojové kartony a kovy).
Ověřit u OZO Ostrava / na webu města a případně upravit "osm".
"""

from typing import Dict, List, Optional, TypedDict


class Category(TypedDict):
    name: str            # krátký název pro UI
    bin: str             # kam s tím
    color: str           # barva pro UI (hex)
    osm: List[str]       # které kontejnery (recycling:*) to berou
    kinds: List[str]     # typy míst: container / centre / pharmacy


CATEGORIES: Dict[str, Category] = {
    "plast": {"name": "Plast", "bin": "Žlutý kontejner", "color": "#F5C518",
              "osm": ["plastic", "plastic_bottles", "plastic_packaging"], "kinds": ["container", "centre"]},
    "papir": {"name": "Papír", "bin": "Modrý kontejner", "color": "#1E88E5",
              "osm": ["paper", "cardboard", "paper_packaging", "magazines", "newspaper"],
              "kinds": ["container", "centre"]},
    "sklo": {"name": "Sklo", "bin": "Zelený (bílý) kontejner", "color": "#2E7D32",
             "osm": ["glass", "glass_bottles"], "kinds": ["container", "centre"]},
    "kovy": {"name": "Kovy", "bin": "Kontejner na kovy", "color": "#9E9E9E",
             "osm": ["cans", "scrap_metal", "aluminium"], "kinds": ["container", "centre"]},
    "kartony": {"name": "Nápojové kartony", "bin": "Kontejner na nápojové kartony", "color": "#FB8C00",
                "osm": ["beverage_cartons", "cartons"], "kinds": ["container", "centre"]},
    "bio": {"name": "Bioodpad", "bin": "Hnědý kontejner", "color": "#795548",
            "osm": ["organic", "green_waste", "garden_waste"], "kinds": ["container", "centre"]},
    "textil": {"name": "Textil a obuv", "bin": "Kontejner na textil", "color": "#ECEFF1",
               "osm": ["clothes", "shoes"], "kinds": ["container", "centre"]},
    "elektro": {"name": "Elektro", "bin": "Červený kontejner na elektro / sběrný dvůr", "color": "#C62828",
                "osm": ["electrical_appliances", "small_appliances", "electrical_items"],
                "kinds": ["container", "centre"]},
    "baterie": {"name": "Baterie", "bin": "Sběrný box na baterie / sběrný dvůr", "color": "#C62828",
                "osm": ["batteries"], "kinds": ["container", "centre"]},
    "zarivky": {"name": "Úsporky a zářivky", "bin": "Zpětný odběr / sběrný dvůr", "color": "#C62828",
                "osm": ["low_energy_bulbs", "fluorescent_tubes"], "kinds": ["container", "centre"]},
    "olej": {"name": "Jedlý olej", "bin": "Nádoba na jedlé oleje", "color": "#C62828",
             "osm": ["cooking_oil"], "kinds": ["container", "centre"]},
    "leky": {"name": "Léky", "bin": "Lékárna", "color": "#C62828",
             "osm": [], "kinds": ["pharmacy"]},
    "sberny_dvur": {"name": "Sběrný dvůr", "bin": "Sběrný dvůr", "color": "#616161",
                    "osm": [], "kinds": ["centre"]},
    "smesny": {"name": "Směsný odpad", "bin": "Černá popelnice na směsný odpad (doma)", "color": "#212121",
               "osm": [], "kinds": []},
}

# label od AI -> (český název, kategorie)
LABELS: Dict[str, tuple] = {
    "plastic_bottle": ("PET lahev", "plast"),
    "plastic": ("Plast", "plast"),
    "paper": ("Papír", "papir"),
    "cardboard": ("Karton", "papir"),
    "glass": ("Sklo", "sklo"),
    "metal_can": ("Plechovka", "kovy"),
    "beverage_carton": ("Nápojový karton", "kartony"),
    "food_waste": ("Zbytky jídla", "bio"),
    "textile": ("Oblečení", "textil"),
    "shoes": ("Boty", "textil"),
    "small_electronics": ("Elektronika", "elektro"),
    "battery": ("Baterie", "baterie"),
    "light_bulb": ("Úsporná žárovka / zářivka", "zarivky"),
    "cooking_oil": ("Kuchyňský olej", "olej"),
    "medicine": ("Léky", "leky"),
    "mirror": ("Zrcadlo", "sberny_dvur"),
    "ceramics": ("Keramika / porcelán", "sberny_dvur"),
    "receipt": ("Účtenka", "smesny"),
    "greasy_pizza_box": ("Mastná krabice od pizzy", "smesny"),
    "trash": ("Směsný odpad", "smesny"),
}


def get_label(label: str) -> Optional[tuple]:
    """(název, klíč kategorie) nebo None, pokud label neznáme."""
    return LABELS.get(label)
