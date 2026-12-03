"""
Znalostní báze: co je to za odpad a kam patří (ČR).

Klíč = label, který vrací AI model. Hodnoty = co ukážeme uživateli.
is_uncommon = True -> věc, kterou lidi často vyhazují špatně (hlavní přidaná hodnota appky).

POZOR: Pravidla třídění se liší podle obce (např. kovy, nápojové kartony).
Před vydáním ověřit u svozové firmy / na webu kraje a doplnit zdroje.
"""

from typing import Dict

# Barvy kontejnerů pro UI
YELLOW = "#F5C518"   # plast
BLUE = "#1E88E5"     # papír
GREEN = "#2E7D32"    # sklo
BROWN = "#795548"    # bioodpad
ORANGE = "#FB8C00"   # nápojové kartony (kde jsou)
GREY = "#757575"     # kovy
BLACK = "#212121"    # směsný odpad
RED = "#C62828"      # nebezpečný odpad / zpětný odběr
WHITE = "#ECEFF1"    # textil

WASTE_GUIDE: Dict[str, Dict] = {
    # --- Běžné věci ---
    "plastic_bottle": {
        "name": "PET lahev",
        "bin": "Žlutý kontejner – plast",
        "bin_color": YELLOW,
        "tip": "Sešlápni ji, ušetří místo. Víčko můžeš nechat na lahvi.",
        "is_uncommon": False,
    },
    "paper": {
        "name": "Papír / karton",
        "bin": "Modrý kontejner – papír",
        "bin_color": BLUE,
        "tip": "Krabice rozlož. Mastný nebo mokrý papír do papíru nepatří.",
        "is_uncommon": False,
    },
    "glass_bottle": {
        "name": "Skleněná lahev / sklenice",
        "bin": "Zelený kontejner – sklo (čiré sklo do bílého, pokud je)",
        "bin_color": GREEN,
        "tip": "Stačí vyprázdnit, vymývat není nutné.",
        "is_uncommon": False,
    },
    "food_waste": {
        "name": "Zbytky jídla / slupky",
        "bin": "Hnědý kontejner – bioodpad",
        "bin_color": BROWN,
        "tip": "Maso a kosti do většiny hnědých popelnic nepatří, ověř si pravidla obce.",
        "is_uncommon": False,
    },
    "metal_can": {
        "name": "Plechovka",
        "bin": "Kovy (šedý kontejner, v některých obcích žlutý s plastem)",
        "bin_color": GREY,
        "tip": "Hliník se dá recyklovat donekonečna.",
        "is_uncommon": False,
    },

    # --- Věci, které lidi často třídí špatně ---
    "receipt": {
        "name": "Účtenka (termopapír)",
        "bin": "Směsný odpad – NE do papíru",
        "bin_color": BLACK,
        "tip": "Termopapír obsahuje chemikálie, které znečišťují recyklovaný papír.",
        "is_uncommon": True,
    },
    "beverage_carton": {
        "name": "Nápojový karton (tetrapak)",
        "bin": "Oranžový kontejner, jinde žlutý – podle obce",
        "bin_color": ORANGE,
        "tip": "Není to papír! Je to kombinace papíru, plastu a hliníku.",
        "is_uncommon": True,
    },
    "battery": {
        "name": "Baterie",
        "bin": "Sběrný box na baterie (obchody, úřady, sběrný dvůr)",
        "bin_color": RED,
        "tip": "Nikdy do koše – obsahují těžké kovy a mohou způsobit požár ve svozu.",
        "is_uncommon": True,
    },
    "small_electronics": {
        "name": "Drobná elektronika",
        "bin": "Červený kontejner na elektro, zpětný odběr v obchodě nebo sběrný dvůr",
        "bin_color": RED,
        "tip": "Obsahuje cenné kovy, které se dají znovu využít.",
        "is_uncommon": True,
    },
    "light_bulb_led": {
        "name": "Úsporná / LED žárovka, zářivka",
        "bin": "Zpětný odběr (obchody, sběrný dvůr)",
        "bin_color": RED,
        "tip": "Úsporky a zářivky obsahují rtuť. Klasická wolframová žárovka patří do směsného.",
        "is_uncommon": True,
    },
    "mirror": {
        "name": "Zrcadlo",
        "bin": "Sběrný dvůr / směsný odpad – NE do skla",
        "bin_color": BLACK,
        "tip": "Zrcadlo má kovovou vrstvu, která do recyklace skla nepatří.",
        "is_uncommon": True,
    },
    "ceramics": {
        "name": "Keramika / porcelán (hrnek, talíř)",
        "bin": "Směsný odpad nebo sběrný dvůr – NE do skla",
        "bin_color": BLACK,
        "tip": "I malý střep keramiky dokáže znehodnotit tunu recyklovaného skla.",
        "is_uncommon": True,
    },
    "medicine": {
        "name": "Léky",
        "bin": "Lékárna – zdarma je přijme",
        "bin_color": RED,
        "tip": "Papírovou krabičku a příbalový leták dej do papíru.",
        "is_uncommon": True,
    },
    "cooking_oil": {
        "name": "Použitý kuchyňský olej",
        "bin": "Sběrná nádoba na jedlé oleje nebo sběrný dvůr",
        "bin_color": RED,
        "tip": "Nelij ho do odpadu, ucpává kanalizaci. Slij ho do PET lahve.",
        "is_uncommon": True,
    },
    "greasy_pizza_box": {
        "name": "Mastná krabice od pizzy",
        "bin": "Směsný odpad (čistou část můžeš odtrhnout do papíru)",
        "bin_color": BLACK,
        "tip": "Tuk znehodnocuje papír při recyklaci.",
        "is_uncommon": True,
    },
    "textile": {
        "name": "Oblečení / textil",
        "bin": "Bílý kontejner na textil (čisté a suché)",
        "bin_color": WHITE,
        "tip": "Nositelné oblečení můžeš darovat, třeba do charity.",
        "is_uncommon": True,
    },
}

UNKNOWN = {
    "name": "Nerozpoznaná věc",
    "bin": "Nejsem si jistý – zkus jinou fotku nebo se podívej na pravidla obce",
    "bin_color": BLACK,
    "tip": "Vyfoť předmět zblízka a na jednolitém pozadí.",
    "is_uncommon": False,
}


def get_guide(label: str) -> Dict:
    return WASTE_GUIDE.get(label, UNKNOWN)
