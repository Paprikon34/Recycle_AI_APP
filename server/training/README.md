# Trénování YOLO modelu na odpad

> **Poznámka:** Výchozím AI modelem serveru je od verze 0.6 **ViT (`ViT-B-16-SigLIP2-384`)** se zero-shot rozpoznáváním všech 14 kategorií a okamžitým doučováním přes schválené fotky (viz [../../SROVNANI_MODELU.md](../../SROVNANI_MODELU.md) a [../../DOUCOVANI_AI.md](../../DOUCOVANI_AI.md)).
> Tento návod se týká **volitelného rychlého YOLO modelu** (`server/models/waste.pt`), na který lze kdykoli přepnout v Nastavení aplikace nebo přes `MODEL_BACKEND=yolo`.

Repozitář obsahuje vlastní YOLO model `server/models/waste.pt`.
Je dotrénovaný z YOLO11n-cls na šesti širokých třídách: cardboard, glass, metal, paper,
plastic a trash. Na validační části dosáhl top-1 přesnosti 92,1 % a top-5 99,84 %.

Model byl natrénován na [Waste Classification Harmonized Dataset](https://huggingface.co/datasets/TrashBusters/combined),
který je uveden pod licencí MIT. Dataset obsahuje 29 849 obrázků; jeho třídy nezahrnují
baterie, léky ani další specifické kategorie. Výsledek proto není ověřením místních pravidel
třídění ani zárukou přesnosti na skutečných fotkách z mobilu.

## Jaký typ modelu

Použijeme **YOLO klasifikaci** (`yolo11n-cls`): model se podívá na celou fotku a řekne, co na ní je.

- Fotky stačí **roztřídit do složek** podle druhu. Žádné ruční kreslení rámečků.
- Sedí to na appku: uživatel fotí jednu věc, kterou chce vyhodit.
- Později jde přejít na detekci (rámečky, víc věcí na jedné fotce). Ta ale vyžaduje
  označit každou věc rámečkem (např. v Roboflow nebo CVAT), takže je to mnohem víc práce.

## 1. Nasbírat fotky

Složka = druh odpadu. Názvy složek musí odpovídat labelům v `server/app/waste_guide.py` (`LABELS`):

```
server/training/fotky/
  battery/            baterie
  receipt/            účtenky
  beverage_carton/    tetrapaky
  plastic_bottle/     PET lahve
  glass/              sklo
  paper/  cardboard/  metal_can/  food_waste/  textile/  shoes/
  small_electronics/  light_bulb/  medicine/  cooking_oil/
  mirror/  ceramics/  greasy_pizza_box/  trash/
```

Kolik fotek a jaké:
- **Aspoň 100 na druh**, ideálně 300+. Rozdělte si to v týmu (5 lidí × 20 fotek = 100).
- Foťte **mobilem, jako to bude dělat uživatel**: různá pozadí (stůl, ruka, zem), různé světlo,
  úhly, zmačkané i celé, s etiketou i bez.
- Do každé složky jen fotky toho druhu. Jedna špatně zařazená fotka model mate.
- Druhy, které nemáte, prostě vynechte. Model se naučí jen ty, které dostane.

### Hotové veřejné datasety (ušetří práci)

Na začátek se dá použít veřejný dataset a doplnit ho vlastními fotkami toho, co v něm chybí
(účtenky, tetrapaky, léky, žárovky…):
- **Garbage Classification (12 tříd)** na Kaggle: baterie, bio, sklo, karton, oblečení, kov,
  papír, plast, boty, směsný. Jeho názvy složek (`biological`, `brown-glass`, `clothes`…)
  `prepare_dataset.py` sám převede na naše (tabulka `ALIASES`).
- **TrashNet** (6 tříd) nebo datasety na **Roboflow Universe** (hledat „waste classification“).

Před použitím zkontrolujte licenci datasetu (pro soutěž je potřeba ji uvést).

## 2. Připravit dataset

Ze složky `server/`:

```bash
.venv/bin/python training/prepare_dataset.py --src training/fotky
# víc zdrojů najednou (vlastní fotky + stažený dataset):
.venv/bin/python training/prepare_dataset.py --src training/fotky --src ~/Downloads/garbage_classification
```

Skript rozdělí fotky na trénovací (80 %) a ověřovací (20 %) část do `training/dataset/`,
vypíše počty a upozorní na druhy s málo fotkami nebo na složky, které nezná.

## 3. Natrénovat

```bash
.venv/bin/python training/train.py --epochs 30
```

- Na Macu s čipem M1/M2/M3 to jede na GPU (`mps`). Pár tisíc fotek zabere zhruba desítky minut.
- Bez GPU je to pomalé. Pak je lepší **Google Colab** (GPU zdarma): nahrajte tam `training/dataset`
  a spusťte `pip install ultralytics` a
  `yolo classify train data=dataset model=yolo11n-cls.pt epochs=30 imgsz=224`.
  Výsledný `best.pt` stáhněte do `server/models/waste.pt`.
- Na konci se vypíše **přesnost (top1)** na ověřovacích fotkách, které model při učení neviděl.
  Pod 80 % = potřeba víc nebo rozmanitějších fotek.

## 4. Spustit server s novým modelem

```bash
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Appku ani API není potřeba měnit. Nejlepší test je vyfotit věci, které v datasetu nebyly.

## Když to tipuje špatně

- Plete si dva druhy → přidejte fotky obou, hlavně těch podobných (sklo vs. plast).
- Funguje na datasetu, ale ne na fotkách z mobilu → dataset má jiné fotky (studiové, bílé pozadí).
  Přidejte vlastní fotky z mobilu.
- Přesnější model: `--model yolo11s-cls.pt` (pomalejší, ale chytřejší).
