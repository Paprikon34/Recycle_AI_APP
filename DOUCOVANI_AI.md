# Doučování AI modelu z fotek uživatelů (Recycle AI)

Tento dokument shrnuje, jak využít fotky a opravy kategorií, které uživatelé posílají přes aplikaci na **https://odpady.litecode.net**, k postupnému zpřesňování a rozšiřování AI modelu.

---

## 1. Jak to funguje dnes

- **Model:** `server/models/waste.pt` je klasifikační model **YOLO11n-cls** (hodnotí celou fotku a přiřadí jí třídu – není potřeba ručně kreslit rámečky).
- **Současné třídy:** 6 širokých tříd (`cardboard`, `glass`, `metal`, `paper`, `plastic`, `trash`), natrénováno na ~29 849 obrázcích (*Waste Classification Harmonized Dataset*).
- **Ukládání v aplikaci:**
  - Fotky a rozhodnutí AI se ukládají do `server/storage/history.db` a `server/storage/uploads/`.
  - Uživatel (i přihlášený `admin`) může u každého obalu vybrat jinou správnou kategorii (`user_category`) a doplnit poznámku (`user_note`).
  - V projektu už jsou připravené trénovací skripty `server/training/prepare_dataset.py` a `server/training/train.py` (podrobnosti v `server/training/README.md`).

---

## 2. Důležité zásady, aby se model opravdu zlepšoval

1. **Schvalování adminem (moderace dat)**
   - Veřejní uživatelé mohou občas zvolit špatnou kategorii omylem nebo schválně.
   - Do trénovacího datasetu by proto měly vstupovat jen fotky, které přihlášený `admin` v `/prehled` zkontroluje a označí jako **schválené pro trénink** (s přesným štítkem třídy z `server/app/waste_guide.py`, např. `beverage_carton`, `battery`, `receipt`, `plastic`, `glass`…).
2. **Netrénovat jen na pár nových fotkách samostatně (katastrofické zapomínání)**
   - Kdyby se model přetrénoval jen na 20 nových fotkách, zapomněl by původních ~30 000 obrázků.
   - Nové schválené fotky z aplikace se vždy **sloučí se základním datasetem** (`prepare_dataset.py --src training/fotky --src <zakladni_dataset>`).
   - Pro každou **novou kategorii** (např. nápojové kartony, baterie, účtenky, elektro, léky) je vhodné nasbírat alespoň **desítky, ideálně 100+ různorodých fotek** z mobilu (různé světlo, pozadí, úhly, zmačkané i celé obaly).
3. **Kde trénovat (GPU vs. CPU)**
   - Produkční VPS má pouze 4 CPU jádra bez GPU – trénování desetitisíců fotek by na něm bylo pomalé.
   - Nejrychlejší a bezplatná cesta je **Google Colab** (s GPU zdarma – trénování zabere pár minut) nebo počítač s NVIDIA GPU / Apple Silicon (M1/M2/M3).

---

## 3. Doporučené rozšíření aplikace pro pohodlné doučování

### A. Admin schvalování, export datasetu a výměna modelu v `/prehled`
- **Tlačítko „Schválit do tréninku“** u každého záznamu v `/prehled` (jen pro přihlášeného `admin`) s výběrem přesného trénovacího labelu (`LABELS` z `waste_guide.py`).
- **Tlačítko „Stáhnout dataset (.zip)“**, které vyexportuje všechny schválené fotky rovnou do složek podle názvu třídy (připravené pro `prepare_dataset.py` nebo přímo pro Google Colab):
  ```text
  dataset_export/
    plastic/
    paper/
    beverage_carton/
    battery/
    receipt/
    ...
  ```
- **Nahrání nového `waste.pt` v `/prehled`** (volitelně) – nahraje nový natrénovaný model na server (do `server/storage/models/`), udělá zálohu starého a za běhu ho přenačte bez nutnosti přístupu přes SSH.

### B. Rychlé „okamžité doučení“ i z malého počtu fotek (volitelně)
- Kromě plného přetrénování YOLO lze přidat **paměť schválených obalů přes vektorovou podobnost (embeddingy)**:
  - Z každé adminem schválené fotky se spočítá vektorový otisk (embedding) a uloží do databáze.
  - Při novém focení se fotka porovná jak s YOLO modelem, tak se schválenými příklady – jakmile admin schválí např. 3–5 fotek českého tetrapaku, účtenky nebo konkrétního obalu, aplikace dokáže podobný obal rozpoznat hned, aniž by se muselo čekat na 100+ fotek a plné přetrénování.

---

## 4. Rychlý postup přetrénování v Google Colab

1. Exportuj schválené fotky z `/prehled` (složky podle `LABELS`) a zkombinuj je se základním datasetem (rozdělení 80 % `train/` a 20 % `val/` přes `prepare_dataset.py`).
2. Nahraj složku `dataset` do Google Colab (s zapnutým GPU: *Runtime → Change runtime type → T4 GPU*).
3. Spusť v Colabu:
   ```bash
   pip install ultralytics
   yolo classify train data=dataset model=yolo11n-cls.pt epochs=30 imgsz=224
   ```
   *(Pro přesnější model lze použít `yolo11s-cls.pt`.)*
4. Zkontroluj validační přesnost (`top1`) a stáhni výsledný soubor `runs/classify/train/weights/best.pt`.
5. Nahraď `server/models/waste.pt` novým souborem a přestav kontejner:
   ```bash
   cd /root/Recycle_AI_APP && docker compose up -d --build
   ```
