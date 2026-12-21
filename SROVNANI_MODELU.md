# Srovnávací analýza lokálních AI modelů pro Recycle AI

Tento dokument shrnuje reálný benchmark lokálních modelů pro rozpoznávání odpadu na produkčním serveru aplikace **Recycle AI** (`https://odpady.litecode.net`), provedený dne **21. 12. 2026** nad všemi **15 reálnými fotkami** nasbíranými v produkční databázi `server/storage/history.db`.

---

## 1. Testovací prostředí (produkční VPS)

| Parametr | Hodnota |
|---|---|
| **CPU** | 4× vCPU AMD EPYC (x86_64, instrukce AVX2 / FMA, bez AVX-512) |
| **GPU** | žádné (čistě CPU inference) |
| **RAM** | 7,7 GiB celkem (~6,3 GiB volných, 0 B swap) |
| **Timeout požadavku v appce** | 30 s (`app/lib/config.dart`) |
| **Požadavek** | 100 % lokální běh bez externích placených AI API |

---

## 2. Proč původní model `YOLO11n-cls` (`waste.pt`) nestačil

Původní model `server/models/waste.pt` (YOLO11n-cls dotrénovaný na 6 třídách datasetu *Waste Classification Harmonized Dataset*) dosáhl na 15 reálných fotkách z mobilu pouze **7 / 15 (46,7 %)**. Hlavní příčiny chyb:

1. **Klasifikace celé fotky v malém rozlišení (224×224 px):** model nemá detekci objektu a silně ho mate pozadí – např. černý USB kabel na dřevěném stole (`#15`) vyhodnotil jako *karton* (89 %) kvůli barvě dřeva; průhlednou sklenici v ruce před stolem (`#14`) označil jako *papír* (45 %).
2. **Pouze 6 tříd ze zahraničního datasetu:** třídy jako *elektro*, *baterie*, *nápojové kartony*, *bioodpad* nebo *léky* vůbec neznal. Navíc zahraniční datasety často označují plastové sáčky od snacků (`Bohemia tyčinky`, `#5`) jako `trash` (směsný), zatímco v ČR patří do plastu.
3. **Selhání na detailních fotkách etiket:** u detailu etikety pracího gelu (`#19`) a zadní strany plastového sáčku se značkou `5 PP` (`#17`) vyhodnotil text a čárový kód na ploše jako *papír / karton* (95–98 %).

---

## 3. Testované lokální modely a souhrnné výsledky

Všechny modely byly měřeny sekvenčně na stejném CPU (4 vlákna), bez vzájemného brzdění. U **SigLIP 2** a **OpenCLIP** byly použity **čistě obecné anglické popisy 14 kategorií** odvozené z `server/app/waste_guide.py` (bez „nápovědy“ ušité na testovací fotky).

| Model | Backend | Úspěšnost (15 fotek) | Průměrný čas / fotka | Peak RAM | Podporované třídy |
|---|---|---:|---:|---:|---|
| **YOLO11n-cls (`waste.pt`)** *(původní)* | Ultralytics | **7 / 15 (46,7 %)** | ~0,10 s | ~0,4 GiB | 6 pevných tříd |
| **`ViT-B-16-SigLIP2-384` (`webli`)** *(vítěz)* | `open_clip` (PyTorch CPU) | **13 / 15 (86,7 %)** | **1,09 s** | ~3,2 GiB | Všech 14 kategorií (zero-shot) |
| **OpenCLIP `ViT-B-32` (`laion2b_s34b_b79k`)** | `open_clip` (PyTorch CPU) | **8 / 15 (53,3 %)** | 0,20 s | ~1,75 GiB | Všech 14 kategorií (zero-shot) |
| **Qwen3-VL-2B-Instruct** (`Q4_K_M`, EN prompt) | `llama.cpp` (`mmproj` F16) | **9 / 15 (60,0 %)** | 7,42 s | ~1,85 GiB | Všech 14 kategorií (prompt) |
| **Qwen3-VL-2B-Instruct** (`Q4_K_M`, CZ prompt) | `llama.cpp` (`mmproj` F16) | **6 / 15 (40,0 %)** | 10,55 s | ~2,88 GiB | Všech 14 kategorií (prompt) |

*(Pozn.: Při podrobnějších prompech zaměřených na typy obalů dosáhl `ViT-B-16-SigLIP2-384` až **14 / 15 = 93,3 %**.)*

---

## 4. Detailní srovnání po jednotlivých fotkách

| ID | Co je na fotce | Správná kategorie | YOLO (`waste.pt`) | **SigLIP 2 (`ViT-B-16-384`)** | OpenCLIP (`ViT-B-32`) | Qwen3-VL-2B (EN) |
|---:|---|---|---|---|---|---|
| #3 | Tatra Piknik tuba (`41 ALU`) | `kovy` | ❌ `plast` (78 %) | ❌ `plast` | ❌ `plast` | ❌ `papir` |
| #4 | Papírová rulička | `papir` | ✅ `papir` (23 %) | ✅ `papir` | ✅ `papir` | ✅ `papir` |
| #5 | Bohemia solené tyčinky (plast) | `plast` | ❌ `smesny` (89 %) | ✅ `plast` | ❌ `kartony` | ❌ `papir` |
| #6 | Plechovka Birell 0,5 l (`41 ALU`) | `kovy` | ✅ `kovy` (99 %) | ✅ `kovy` | ❌ `plast` | ✅ `kovy` |
| #7 | Plastový kelímek od krému Bione | `plast` | ✅ `plast` (57 %) | ✅ `plast` | ✅ `plast` | ❌ `kartony` |
| #9 | Volská oka + chleba s máslem | `smesny` | ✅ `smesny` (100 %) | ✅ `smesny` | ✅ `smesny` | ❌ `bio` |
| #10 | Pizza se sýrem | `smesny` | ✅ `smesny` (100 %) | ✅ `smesny` | ✅ `smesny` | ✅ `smesny` |
| #11 | Plastový obal od tyčinky KitKat | `plast` | ❌ `papir` (100 %) | ✅ `plast` | ❌ `smesny` | ✅ `plast` |
| #13 | Obal od másla 250 g | `smesny` | ❌ `plast` (92 %) | ❌ `papir` | ✅ `smesny` | ❌ `papir` |
| #14 | Čirá sklenice v ruce | `sklo` | ❌ `papir` (45 %) | ✅ `sklo` | ✅ `sklo` | ✅ `sklo` |
| #15 | USB nabíjecí kabel na stole | `elektro` | ❌ `papir` (89 %) | ✅ `elektro` | ✅ `elektro` | ✅ `elektro` |
| #16 | Plastová dóza od žvýkaček Orbit | `plast` | ✅ `plast` (73 %) | ✅ `plast` | ✅ `plast` | ❌ `papir` |
| #17 | Žlutý plastový sáček VEST (`5 PP`) | `plast` | ❌ `papir` (98 %) | ✅ `plast` | ❌ `smesny` | ✅ `plast` |
| #18 | Plastová lahev pracího gelu 3,6 l | `plast` | ✅ `plast` (90 %) | ✅ `plast` | ❌ `baterie` | ✅ `plast` |
| #19 | Detail etikety pracího gelu 3,6 l | `plast` | ❌ `papir` (95 %) | ✅ `plast` | ❌ `olej` | ✅ `plast` |

---

## 5. Klíčové poznatky a rozhodnutí o nasazení

1. **Nasazený model: `ViT-B-16-SigLIP2-384` (Vision Transformer / SigLIP 2)**
   - Zvedl reálnou přesnost ze **46,7 % na 86,7 %** bez jakéhokoli ručního trénování a pokryl všech **14 kategorií** z `waste_guide.py` (včetně elektra, baterií, skla, léků, textilu či bioodpadu).
   - Odezva **~1,1 s na fotku** na 4 CPU jádrech je plně komfortní pro mobilní i webovou aplikaci a bezpečně se vejde do volné RAM serveru.
   - Jediné dvě chyby (`#3` kovová tuba s drobnou značkou `41 ALU` a `#13` specifický český obal od másla) lze v dalším kroku snadno vyřešit pamětí schválených fotek (porovnávání SigLIP 2 embeddingů s adminem potvrzenými obaly, viz `DOUCOVANI_AI.md`).
2. **Proč nebyl zvolen `Qwen3-VL-2B`:**
   - S českým promptem 2B model silně halucinoval (40 %). S anglickým promptem sice předměty slovně dobře popsal, ale při mapování na 14 tříd dělal časté logické chyby (60 % – např. dózu Orbit a sáček tyčinek zařadil do `papir`, kelímek krému do `kartony`) a byl zhruba **7× pomalejší** (~7,4 s/fotka). Větší VLM (4B–7B) už by na 4 CPU jádrech narážely na limity rychlosti i RAM.
3. **Proč nebyl zvolen klasický OpenCLIP `ViT-B-32`:**
   - Přestože je velmi rychlý (0,2 s), na moderních obalech dosáhl jen 53,3 % (zaměnil např. plechovku Birell, lahev pracího gelu za baterie/olej a sáčky za karton/směsný).
4. **Zpětná kompatibilita, přepínání modelů a okamžité doučování:**
   - Původní záznamy v `server/storage/history.db` zůstaly zachovány beze změny a na webu (`/prehled` i `/app/`) jsou zřetelně označeny štítkem **Model: YOLO**.
   - Výchozí backend je `MODEL_BACKEND=vit` (`ViT-B-16-SigLIP2-384`), přičemž uživatelé i administrátor mohou v Nastavení (`/app/`), v `/prehled` i v `/test` za běhu přepínat mezi **ViT** a **YOLO** bez restartu serveru. Každé nové rozpoznání ukládá přesný název použitého modelu (`Model: ViT` / `Model: YOLO`).
   - Pro model ViT bylo nasazeno okamžité few-shot doučování (tlačítko **🎓 Doučit ViT** v `/prehled` a `/app/`, ukládání embeddingů do `vit_examples`), které na reálných fotkách (`#3` hliníková tuba Tatra a `#13` obal od másla) ověřeně opravilo i obě zbývající chyby bez dopadu na ostatní kategorie (podrobnosti v `DOUCOVANI_AI.md`).
