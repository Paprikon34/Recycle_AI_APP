# Možnosti dotrénování a doučování AI modelů (Recycle AI)

Tento dokument shrnuje, jak lze v aplikaci **Recycle AI** (`https://odpady.litecode.net`) dále zlepšovat a doučovat oba lokální modely – výchozí **ViT (`ViT-B-16-SigLIP2-384`)** i záložní **YOLO (`server/models/waste.pt`)** – s ohledem na hardware produkčního serveru (4× vCPU AMD EPYC, ~7,7 GiB RAM, bez GPU).

Podrobné výsledky reálného benchmarku obou modelů viz [SROVNANI_MODELU.md](SROVNANI_MODELU.md).

---

## 1. Současný stav v aplikaci

- **Dva přepínatelné lokální modely** (`server/app/model.py`, přepínatelné v Nastavení `/app/`, v `/prehled` i v `/test` bez restartu serveru):
  - **ViT (`ViT-B-16-SigLIP2-384`, výchozí):** zero-shot Vision Transformer přes `open_clip` + podpora okamžitého few-shot doučování přes schválené embeddingy; pokrývá všech **14 kategorií** z `server/app/waste_guide.py` (~1 s / fotka na CPU, přesnost 86,7 % v základním zero-shot režimu).
  - **YOLO (`server/models/waste.pt`, volitelný):** `YOLO11n-cls` dotrénovaný na 6 širokých třídách (*Waste Classification Harmonized Dataset*, ~0,1 s / fotka na CPU, přesnost 46,7 % na testovacích fotkách).
- **Sběr zpětné vazby a aktivní doučování ViT:**
  - Fotky, použitý model a rozhodnutí AI se ukládají do `server/storage/history.db` a `server/storage/uploads/`.
  - Uživatel i přihlášený `admin` mohou v `/app/` nebo `/prehled` u každého obalu navrhnout správnou kategorii (`user_category`) a doplnit poznámku (`user_note`).
  - **Nasazené doučování ViT:** přihlášený `admin` má v `/prehled` i v detailu záznamu v `/app/` tlačítko **🎓 Doučit ViT**, které spočítá SigLIP 2 embedding dané fotky, uloží ho do tabulky `vit_examples` v `history.db` a ihned ho začne používat při rozpoznávání nových fotek (bez restartu serveru).
  - V repozitáři jsou připravené trénovací skripty pro YOLO: `server/training/prepare_dataset.py` a `server/training/train.py` (podrobnosti v `server/training/README.md`).

---

## 2. Možnosti dotrénování modelu **ViT (`ViT-B-16-SigLIP2-384`)**

U modelu ViT je zásadní výhodou, že už při běžné inferenci vytváří kvalitní vektorové otisky obrázků (embeddingy). Lze ho proto zlepšovat ve 4 stupních:

### 2.1 Ladění textových promptů (`VIT_PROMPTS`)
- **Potřeba dat:** 0 fotek
- **Hardware:** bez tréninku, okamžité nasazení
- **Princip:** Úprava nebo rozšíření anglických popisů v `VIT_PROMPTS` v `server/app/model.py` (např. doplnění specifických českých/evropských obalů, které model plete – obal od másla, hliníková potravinářská tuba apod.).
- **Výhody / limity:** Okamžitý efekt bez spotřeby RAM či času; neřeší ale přesně konkrétní lokální značky, pokud nemají obecně popsatelný vzhled.

### 2.2 Paměť schválených fotek přes embeddingy (few-shot / Tip-Adapter) ✅ *již implementováno v aplikaci*
- **Potřeba dat:** stačí **1–5 schválených fotek** na konkrétní obal / kategorii
- **Hardware:** běží **přímo na produkčním VPS bez GPU** (výpočet v milisekundách)
- **Jak to funguje v kódu (`server/app/model.py`, `storage.py`, `main.py`):**
  - Přihlášený `admin` v `/prehled` (nebo v detailu záznamu v `/app/`) klikne na **🎓 Doučit ViT** a vybere přesný štítek z `LABELS` (dialog ho automaticky předvyplní podle `user_category` nebo původní detekce).
  - Endpoint `POST /api/v1/admin/vit-examples/{scan_id}` spočítá normalizovaný `float32` SigLIP 2 embedding fotky, uloží ho do tabulky `vit_examples` v `history.db` a přenačte paměť v `WasteModel` (odebrání přes `DELETE /api/v1/admin/vit-examples/{scan_id}`).
  - Při rozpoznávání nové fotky se k zero-shot logitu příslušného štítku přičte afinitní boost `18.0 * exp(-8.0 * (1 - sim))` pouze tehdy, pokud je kosinová podobnost se schváleným příkladem `sim >= 0.62`. Nepodobné fotky dostanou boost `0`, takže nedochází ke zkreslení ostatních tříd.
- **Ověřený efekt na reálných fotkách:** schválením obalu od másla (`#13` → `trash`) a hliníkové tuby Tatra (`#3` → `metal_can`) se oba případy okamžitě opravily na 100 % jistotu, zatímco nepodobné fotky (sklenice `#14`, USB kabel `#15`) zůstaly zcela nedotčeny.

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

## 5. Stav nástrojů pro doučování v aplikaci

### Hotovo a nasazeno
1. **Moderace a okamžité doučování ViT v `/prehled` i `/app/`**
   - Tlačítko **🎓 Doučit ViT** u každého záznamu (pouze pro přihlášeného admina) s výběrem štítku z `GET /api/v1/labels`, zobrazením zeleného štítku `🎓 Doučeno ViT` a počtem doučených příkladů v hlavičce (`/api/v1/health`, `/api/v1/history`).
   - Možnost štítek kdykoli upravit nebo fotku z paměti doučování odebrat (`DELETE /api/v1/admin/vit-examples/{scan_id}`); při smazání záznamu se embedding smaže automaticky.
2. **Přepínání modelů ViT / YOLO za běhu**
   - V Nastavení (`/app/`), v `/prehled` i v `/test` lze přepínat mezi **ViT** a **YOLO** bez restartu serveru a porovnávat jejich chování.

### Možná budoucí rozšíření (zejména pro YOLO)
1. **Export schváleného datasetu (`.zip`) z `/prehled`**
   - Tlačítko **„Stáhnout schválený dataset (.zip)“**, které vyexportuje schválené fotky přímo do složek podle `LABELS`:
     ```text
     dataset_export/
       plastic/
       paper/
       beverage_carton/
       battery/
       receipt/
       ...
     ```
2. **Nahrání nového `waste.pt` přímo přes `/prehled`**
   - Umožnilo by po přetrénování YOLO v Google Colab nahrát nový soubor modelu se zálohou předchozí verze a přenačtením bez SSH.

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
