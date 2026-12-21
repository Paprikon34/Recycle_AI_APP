# Možnosti dotrénování a doučování AI modelů (Recycle AI)

Tento dokument shrnuje, jak lze v aplikaci **Recycle AI** (`https://odpady.litecode.net`) dále zlepšovat a doučovat oba lokální modely – výchozí **ViT (`ViT-B-16-SigLIP2-384`)** i záložní **YOLO (`server/models/waste.pt`)** – s ohledem na hardware produkčního serveru (4× vCPU AMD EPYC, ~7,7 GiB RAM, bez GPU).

Podrobné výsledky reálného benchmarku obou modelů viz [SROVNANI_MODELU.md](SROVNANI_MODELU.md).

---

## 1. Současný stav v aplikaci

- **Dva přepínatelné lokální modely** (`server/app/model.py`):
  - **ViT (`ViT-B-16-SigLIP2-384`, výchozí):** zero-shot Vision Transformer přes `open_clip`; pokrývá všech **14 kategorií** z `server/app/waste_guide.py` (~1 s / fotka na CPU, přesnost 86,7 % na testovacích fotkách).
  - **YOLO (`server/models/waste.pt`, volitelný):** `YOLO11n-cls` dotrénovaný na 6 širokých třídách (*Waste Classification Harmonized Dataset*, ~0,1 s / fotka na CPU, přesnost 46,7 % na testovacích fotkách).
- **Sběr zpětné vazby:**
  - Fotky, použitý model a rozhodnutí AI se ukládají do `server/storage/history.db` a `server/storage/uploads/`.
  - Uživatel i přihlášený `admin` mohou v `/app/` nebo `/prehled` u každého obalu navrhnout správnou kategorii (`user_category`) a doplnit poznámku (`user_note`).
  - V repozitáři jsou připravené trénovací skripty pro YOLO: `server/training/prepare_dataset.py` a `server/training/train.py` (podrobnosti v `server/training/README.md`).

---

## 2. Možnosti dotrénování modelu **ViT (`ViT-B-16-SigLIP2-384`)**

U modelu ViT je zásadní výhodou, že už při běžné inferenci vytváří kvalitní vektorové otisky obrázků (embeddingy). Lze ho proto zlepšovat ve 4 stupních:

### 2.1 Ladění textových promptů (`VIT_PROMPTS`)
- **Potřeba dat:** 0 fotek
- **Hardware:** bez tréninku, okamžité nasazení
- **Princip:** Úprava nebo rozšíření anglických popisů v `VIT_PROMPTS` v `server/app/model.py` (např. doplnění specifických českých/evropských obalů, které model plete – obal od másla, hliníková potravinářská tuba apod.).
- **Výhody / limity:** Okamžitý efekt bez spotřeby RAM či času; neřeší ale přesně konkrétní lokální značky, pokud nemají obecně popsatelný vzhled.

### 2.2 Paměť schválených fotek přes embeddingy (few-shot / k-NN / Tip-Adapter) ⭐ *doporučeno jako první krok*
- **Potřeba dat:** stačí **1–5 schválených fotek** na konkrétní obal / kategorii
- **Hardware:** běží **přímo na produkčním VPS bez GPU** (výpočet v milisekundách)
- **Princip:**
  - Z každé fotky, kterou přihlášený `admin` v `/prehled` potvrdí nebo opraví (`user_category`), uloží server její normalizovaný SigLIP 2 embedding do SQLite.
  - Při rozpoznávání nové fotky se zkombinuje zero-shot skóre z textových promptů s kosinovou podobností k nejbližším schváleným příkladům.
- **Výhody:** Okamžité doučení bez přetrénování a bez rizika katastrofického zapomínání – jakmile admin schválí např. 2–3 fotky obalu od másla nebo hliníkové tuby (`41 ALU`), ViT podobné obaly pozná ihned.

### 2.3 Linear Probe (lehký klasifikátor nad zmrazeným ViT)
- **Potřeba dat:** cca **30–100 schválených fotek na třídu**
- **Hardware:** trénink trvá **pár sekund přímo na CPU tohoto VPS** (bez GPU)
- **Princip:** Samotný vision encoder SigLIP 2 zůstane zmrazený; nad uloženými embeddingy se jedním příkazem/tlačítkem natrénuje lehká lineární klasifikační vrstva (např. `LogisticRegression` nebo lineární vrstva v PyTorchi), ideálně zkombinovaná se zero-shot hlavičkou (přístup *WiSE-FT*), aby model neztratil schopnost rozpoznávat dosud neviděné předměty.

### 2.4 Plný fine-tuning nebo LoRA vah celého ViT
- **Potřeba dat:** **1 000+ vlastních označených fotek** napříč kategoriemi
- **Hardware:** vyžaduje **GPU** (Google Colab / vlastní NVIDIA GPU)
- **Princip:** Dotrénování vah samotného vision encoderu (nejlépe přes adaptéry LoRA pro omezení zapomínání původních znalostí). Dává smysl až ve chvíli, kdy projekt nasbírá tisíce rozmanitých fotek.

---

## 3. Možnosti dotrénování modelu **YOLO (`server/models/waste.pt`)**

YOLO nemá zero-shot porozumění ani textové prompty – rozpoznává pouze třídy a vzory obsažené v trénovacím datasetu.

### 3.1 Přetrénování klasifikátoru (`yolo11n-cls` / `yolo11s-cls`)
- **Potřeba dat:** alespoň **100–300+ různorodých fotek na každou třídu**
- **Hardware:** vyžaduje **GPU** (nejlépe Google Colab s bezplatnou T4 GPU, nebo PC s NVIDIA / Apple Silicon)
- **Klíčové zásady:**
  - **Nesmí se trénovat jen na pár desítkách nových fotek samostatně** (katastrofické zapomínání). Nové adminem schválené fotky se vždy sloučí se základním datasetem (`prepare_dataset.py --src training/fotky --src <zakladni_dataset>`).
  - **Největší zlepšení oproti současnému `waste.pt`:**
    1. použít silnější základ `yolo11s-cls.pt` místo `yolo11n-cls.pt`,
    2. zvednout vstupní rozlišení z `--imgsz 224` na `320` nebo `384`,
    3. doplnit do datasetu chybějící třídy z `waste_guide.py` (elektro, baterie, nápojové kartony, léky, bioodpad, účtenky…) a reálné fotky z mobilu na běžném pozadí.

### 3.2 Přechod z klasifikace na detekci objektů (`yolo11n` / `yolo11s` detect)
- **Potřeba dat:** **200+ fotek na třídu** včetně ručně nakreslených rámečků (bounding boxů)
- **Hardware:** vyžaduje **GPU** + anotační nástroj (Roboflow / CVAT)
- **Princip:** Model nejprve najde konkrétní předmět v záběru a ignoruje pozadí (dřevěný stůl, ruka, pokoj), čímž odstraní hlavní slabinu klasifikace celé fotky. Backend (`server/app/model.py`) i mobilní/webové UI (`app/lib/screens/result_screen.dart`) vykreslování rámečků už podporují.
- **Limity:** Výrazně vyšší pracnost při ručním kreslení rámečků.

---

## 4. Přehledné srovnání možností

| Přístup | Model | Kolik fotek potřeba | Trénink přímo na tomto VPS? | Rychlost zlepšení |
|---|---|---|---|---|
| **Úprava promptů (`VIT_PROMPTS`)** | ViT | 0 | ✅ Ano (ihned) | Okamžité |
| **Paměť schválených fotek (embeddingy)** | ViT | **1–5 na obal** | ✅ **Ano (ihned, bez GPU)** | Okamžité po schválení v `/prehled` |
| **Linear Probe nad embeddingy** | ViT | 30–100 / třída | ✅ Ano (pár sekund na CPU) | Velmi rychlé |
| **Fine-tuning / LoRA** | ViT | 1 000+ | ❌ Ne (Google Colab GPU) | Pomalé, nejvyšší strop |
| **Přetrénování `yolo11s-cls` (320 px)** | YOLO | 100–300 / třída | ❌ Ne (Google Colab GPU) | Po nasbírání datasetu + přetrénování |
| **Přechod na detekci `yolo11s`** | YOLO | 200+ / třída + rámečky | ❌ Ne (Google Colab GPU) | Nejpracnější (ruční anotace) |

---

## 5. Doporučené rozšíření aplikace pro pohodlné doučování

1. **Moderace a schvalování adminem v `/prehled`**
   - Veřejní uživatelé mohou občas zvolit špatnou kategorii omylem nebo schválně.
   - Do doučování (embeddingy pro ViT i export pro YOLO) by proto měly vstupovat jen záznamy, které přihlášený `admin` v `/prehled` zkontroluje a označí tlačítkem **„Schválit pro trénink“** s přesným štítkem z `LABELS` (`server/app/waste_guide.py`).
2. **Okamžité doučování ViT na serveru**
   - Při schválení záznamu v `/prehled` se uloží jeho SigLIP 2 embedding a začne okamžitě zpřesňovat rozpoznávání nových fotek (české obaly jako máslo, tuby, tetrapaky, účtenky).
3. **Export datasetu (.zip) a výměna `waste.pt` pro YOLO**
   - Tlačítko **„Stáhnout schválený dataset (.zip)“** v `/prehled` vyexportuje schválené fotky přímo do složek podle `LABELS`:
     ```text
     dataset_export/
       plastic/
       paper/
       beverage_carton/
       battery/
       receipt/
       ...
     ```
   - Volitelně lze přidat i nahrání nového `waste.pt` přes `/prehled` (se zálohou předchozí verze a přenačtením bez SSH).

---

## 6. Rychlý postup přetrénování YOLO v Google Colab

1. Exportuj schválené fotky z `/prehled` (složky podle `LABELS`) a zkombinuj je se základním datasetem (rozdělení 80 % `train/` a 20 % `val/` přes `server/training/prepare_dataset.py`).
2. Nahraj složku `dataset` do Google Colab (se zapnutým GPU: *Runtime → Change runtime type → T4 GPU*).
3. Spusť v Colabu:
   ```bash
   pip install ultralytics
   yolo classify train data=dataset model=yolo11s-cls.pt epochs=30 imgsz=320
   ```
4. Zkontroluj validační přesnost (`top1`) a stáhni výsledný soubor `runs/classify/train/weights/best.pt`.
5. Nahraď `server/models/waste.pt` novým souborem a přestav kontejner:
   ```bash
   cd /root/Recycle_AI_APP && docker compose up -d --build
   ```
