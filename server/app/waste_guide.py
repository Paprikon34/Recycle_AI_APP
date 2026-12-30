"""
Co je to za odpad (label od AI) -> do jaké kategorie patří -> jaká místa na mapě ho berou.

LABELS:     klíč = název třídy, kterou vrací AI model (stejné názvy musí mít složky
            v trénovacím datasetu, viz training/README.md).
CATEGORIES: kam s tím. "osm" = hodnoty recycling:* z OpenStreetMap, podle kterých
            hledáme nejbližší místo (viz places.py). Sběrné dvory berou všechno kromě léků.

POZOR: Pravidla se liší podle obce (např. kam patří nápojové kartony a kovy).
Texty platí pro Ostravu; její výjimky pro mapu jsou v OSTRAVA_EXTRA_OSM.
"""

from typing import Dict, List, Optional, TypedDict


class Category(TypedDict):
    name: str            # krátký název pro UI
    bin: str             # kam s tím
    tip: str             # stručný návrh / návod jak odpad připravit a kam hodit
    color: str           # barva pro UI (hex)
    osm: List[str]       # které kontejnery (recycling:*) to berou
    kinds: List[str]     # typy míst: container / centre / pharmacy


CATEGORIES: Dict[str, Category] = {
    "plast": {
        "name": "Plast",
        "bin": "Žlutý kontejner",
        "tip": "Sešlápni PET lahve a kelímky, prázdné obaly a fólie dej do žlutého kontejneru. Silně znečištěné obaly od jídla patří do směsného odpadu.",
        "color": "#F5C518",
        "osm": ["plastic", "plastic_bottles", "plastic_packaging"],
        "kinds": ["container", "centre"],
    },
    "papir": {
        "name": "Papír",
        "bin": "Modrý kontejner",
        "tip": "Rozlož krabice a suchý papír, noviny či čisté papírové obaly vhoď do modrého kontejneru. Mastný nebo mokrý papír a účtenky patří do směsného odpadu.",
        "color": "#1E88E5",
        "osm": ["paper", "cardboard", "paper_packaging", "magazines", "newspaper"],
        "kinds": ["container", "centre"],
    },
    "sklo": {
        "name": "Sklo",
        "bin": "Zelený (bílý) kontejner",
        "tip": "Prázdné lahve a sklenice dej do zeleného (čiré sklo do bílého) kontejneru. Zrcadla, keramika, porcelán ani žárovky sem nepatří.",
        "color": "#2E7D32",
        "osm": ["glass", "glass_bottles"],
        "kinds": ["container", "centre"],
    },
    "kovy": {
        "name": "Kovy",
        "bin": "Žlutý kontejner (v Ostravě)",
        "tip": "Prázdné plechovky, konzervy a kovové obaly patří v Ostravě do žlutého kontejneru na plast. Jinde mohou mít vlastní šedý kontejner – řiď se nápisem na nádobě. Obaly od barev a chemikálií odvez na sběrný dvůr.",
        "color": "#F5C518",
        "osm": ["cans", "scrap_metal", "aluminium", "metal_packaging", "small_metal"],
        "kinds": ["container", "centre"],
    },
    "kartony": {
        "name": "Nápojové kartony",
        "bin": "Žlutý kontejner (v Ostravě)",
        "tip": "Prázdný a sešlápnutý karton od mléka nebo džusu patří v Ostravě do žlutého kontejneru na plast. Jinde mohou mít vlastní kontejner na nápojové kartony – řiď se nápisem na nádobě.",
        "color": "#F5C518",
        "osm": ["beverage_cartons", "cartons"],
        "kinds": ["container", "centre"],
    },
    "bio": {
        "name": "Bioodpad",
        "bin": "Hnědý kontejner",
        "tip": "Zbytky ovoce, zeleniny, kávová sedlina a zahradní odpad patří do hnědého kontejneru bez plastových sáčků.",
        "color": "#795548",
        "osm": ["organic", "green_waste", "garden_waste"],
        "kinds": ["container", "centre"],
    },
    "textil": {
        "name": "Textil a obuv",
        "bin": "Kontejner na textil",
        "tip": "Čisté oblečení a spárovanou obuv vhoď zabalené v tašce do kontejneru na textil.",
        "color": "#ECEFF1",
        "osm": ["clothes", "shoes"],
        "kinds": ["container", "centre"],
    },
    "elektro": {
        "name": "Elektro",
        "bin": "Červený kontejner na elektro / sběrný dvůr",
        "tip": "Drobnou elektroniku, kabely a spotřebiče vhoď do červeného kontejneru na elektro nebo odevzdej na sběrném dvoře či v obchodě.",
        "color": "#C62828",
        "osm": ["electrical_appliances", "small_appliances", "electrical_items"],
        "kinds": ["container", "centre"],
    },
    "baterie": {
        "name": "Baterie",
        "bin": "Sběrný box na baterie / sběrný dvůr",
        "tip": "Použité baterie nikdy neházej do směsného odpadu – odevzdej je do sběrného boxu v obchodě, škole nebo na sběrném dvoře.",
        "color": "#C62828",
        "osm": ["batteries"],
        "kinds": ["container", "centre"],
    },
    "zarivky": {
        "name": "Úsporky a zářivky",
        "bin": "Zpětný odběr / sběrný dvůr",
        "tip": "Úsporné žárovky a zářivky odevzdej v obchodě v rámci zpětného odběru nebo na sběrném dvoře.",
        "color": "#C62828",
        "osm": ["low_energy_bulbs", "fluorescent_tubes"],
        "kinds": ["container", "centre"],
    },
    "olej": {
        "name": "Jedlý olej",
        "bin": "Nádoba na jedlé oleje",
        "tip": "Vychladlý kuchyňský olej přelij do dobře uzavřené PET lahve a vhoď do nádoby na jedlé oleje.",
        "color": "#C62828",
        "osm": ["cooking_oil"],
        "kinds": ["container", "centre"],
    },
    "leky": {
        "name": "Léky",
        "bin": "Lékárna",
        "tip": "Nepoužité nebo prošlé léky odnes zpět do jakékoliv lékárny, nikdy je nevyhazuj do koše ani do záchodu.",
        "color": "#C62828",
        "osm": [],
        "kinds": ["pharmacy"],
    },
    "sberny_dvur": {
        "name": "Sběrný dvůr",
        "bin": "Sběrný dvůr",
        "tip": "Keramiku, porcelán, zrcadla a specifický či objemný odpad odvez na sběrný dvůr.",
        "color": "#616161",
        "osm": [],
        "kinds": ["centre"],
    },
    "smesny": {
        "name": "Směsný odpad",
        "bin": "Černá popelnice na směsný odpad (doma)",
        "tip": "Tento odpad nelze dále recyklovat – patří do černé popelnice na směsný odpad u domu.",
        "color": "#212121",
        "osm": [],
        "kinds": [],
    },
}

# Ostrava: nádoba PLAST (žlutá, nebo černá se žlutým víkem) je i na nápojové kartony a kovové
# obaly (vyhláška č. 12/2021). V OSM to u kontejnerů většinou chybí, proto tam pro tyto
# kategorie bereme i kontejnery na plast (viz places.py).
OSTRAVA_EXTRA_OSM: Dict[str, List[str]] = {
    "kovy": CATEGORIES["plast"]["osm"],
    "kartony": CATEGORIES["plast"]["osm"],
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


# Speciální trénovací štítek pro fotky, které nejsou odpad (doučení filtru v modelu ViT)
NOT_WASTE_LABEL = "not_waste"
NOT_WASTE_NAME = "Není odpad"


def get_label(label: str) -> Optional[tuple]:
    """(název, klíč kategorie) nebo None, pokud label neznáme."""
    return LABELS.get(label)


def get_trainable_label_name(label: str) -> Optional[str]:
    """Český název štítku pro doučování ViT (včetně speciálního 'not_waste')."""
    if label == NOT_WASTE_LABEL:
        return NOT_WASTE_NAME
    info = LABELS.get(label)
    return info[0] if info else None


def is_trainable_label(label: str) -> bool:
    return label in LABELS or label == NOT_WASTE_LABEL
