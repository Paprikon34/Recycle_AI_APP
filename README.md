# Recycle AI

**Vyfoť odpad a umělá inteligence ti řekne, kam patří.**

Projekt do soutěže **Proměň svůj kraj** (VŠB – Technická univerzita Ostrava).

## Problém

Většina lidí ví, kam patří PET lahev. Ale co účtenka, tetrapak, zrcadlo, hrnek, baterie, úsporná žárovka, léky nebo kuchyňský olej? Právě takové věci končí v nesprávném kontejneru nejčastěji.

## Řešení

Nativní mobilní i webová aplikace (Android, iOS, Web – Flutter):
1. vyfotíš odpad (nebo vybereš fotku z galerie),
2. lokální AI model **ViT (SigLIP 2)** – s možností přepnutí na **YOLO** – na serveru pozná, co to je, a určí, kam to patří (všech 14 kategorií: plast, papír, sklo, kovy, nápojové kartony, bio, textil, elektro, baterie, zářivky, olej, léky, sběrný dvůr, směsný),
3. appka na **mapě** ukáže **nejbližší místo**, kam to vyhodit (kontejner, sběrný dvůr, lékárna), a naviguje tě tam.

```
 app/ (Flutter)                             server/ (Python, FastAPI)
 fotka ──── POST /api/v1/recognize ──────▶  ViT (SigLIP 2) / YOLO ─▶ co to je + kategorie
 poloha ─── GET  /api/v1/places ─────────▶  nejbližší místa (data z OpenStreetMap)
 mapa + navigace ◀──────── JSON ──────────
```

## Stav

- Celá cesta foto → server → lokální AI model (**ViT / SigLIP 2** jako výchozí, přepínatelný na **YOLO** bez restartu) → kategorie + návod → nejbližší místa na mapě.
- Data o místech pro **Moravskoslezský kraj**: **4 264 míst** z OpenStreetMap (kontejnery, sběrné dvory, lékárny) + dynamické dočítání okolí přes Overpass API.
- **Výchozí model:** `ViT-B-16-SigLIP2-384` (`MODEL_BACKEND=vit`) – zero-shot rozpoznává všech 14 kategorií z `server/app/waste_guide.py` a na reálných fotkách z aplikace dosáhl přesnosti **86,7 %** (13/15) oproti **46,7 %** (7/15) původního `YOLO11n-cls`. Podrobný benchmark a srovnání s OpenCLIP a Qwen3-VL-2B viz **[SROVNANI_MODELU.md](SROVNANI_MODELU.md)**.
- **Přepínání modelu v aplikaci:** v **Nastavení** (`/app/`), na přehledu `/prehled` i v `/test` lze za běhu přepínat mezi modely **ViT** a **YOLO**. Každý záznam v přehledu i na obrazovce výsledku nese štítek použitého modelu (`Model: ViT` / `Model: YOLO`).
- **Okamžité doučování modelu ViT:** přihlášený administrátor může v `/prehled` i v detailu záznamu v `/app/` kliknout na **🎓 Doučit ViT** – server uloží SigLIP 2 embedding schválené fotky do SQLite (`vit_examples`) a ViT začne podobné obaly rozpoznávat okamžitě bez přetrénování. Podrobnosti a další možnosti trénování obou modelů viz **[DOUCOVANI_AI.md](DOUCOVANI_AI.md)**.
- Původní model `YOLO11n-cls` (`server/models/waste.pt`) zůstává v repozitáři jako volitelný rychlý backend (`MODEL_BACKEND=yolo`). Trénovací postup a zdroj datasetu jsou v [server/training/README.md](server/training/README.md).
- **Pravidla třídění:** kovové obaly a nápojové kartony patří v Ostravě do žlutého kontejneru (vyhláška č. 12/2021).
  V jiných obcích se pravidla můžou lišit, viz `server/app/waste_guide.py`.

## Spuštění

> **Nejjednodušší:** stáhni projekt (zelené tlačítko **Code → Download ZIP**), rozbal ho
> a dvakrát klikni na **„Spustit na Macu“** nebo **„Spustit na Windows“**. Vše se nainstaluje samo
> a appka se otevře v prohlížeči. Podrobně, i s obrázkovými kroky, v **[NAVOD.md](NAVOD.md)**.
>
> Níže je stručná verze pro vývojáře.

Potřebuješ: Git, [Python 3.9+](https://www.python.org/downloads/) (pro veřejný server 3.11+, starší nemá opravené knihovny) a [Flutter](https://docs.flutter.dev/get-started/install).
Příkazy jsou pro Mac/Linux, rozdíly pro Windows jsou vždy pod nimi.

### 1. Spustit server (AI + mapa)

Jen poprvé – stáhne knihovny (i PyTorch, trvá to pár minut):

```bash
cd server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

Spuštění (pokaždé):

```bash
cd server
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
```

> **Windows:** místo `.venv/bin/` piš `.venv\Scripts\`, např. `.venv\Scripts\uvicorn app.main:app --host 0.0.0.0 --port 8000`.
> Místo `python3` je `python`.

Při prvním spuštění s výchozím backendem `MODEL_BACKEND=vit` se automaticky stáhnou váhy modelu `ViT-B-16-SigLIP2-384` (~1,5 GB, ukládají se do cache `HF_HOME`). Pro lehčí spuštění jen s YOLO lze nastavit `MODEL_BACKEND=yolo` (použije `server/models/waste.pt`, případně stáhne `yolo11n.pt`).
Server běží, dokud okno terminálu nezavřeš (zastavení: `Ctrl+C`).

### 2a. Vyzkoušet appku na počítači (nejrychlejší)

V **druhém** okně terminálu (server musí běžet):

```bash
cd app
flutter build web --base-href /app/
```

Pak otevři v prohlížeči **http://localhost:8000/app/**. Je to stejná appka jako na mobilu, jen v prohlížeči
(místo fotoaparátu se vybírá soubor). Po změně kódu stačí příkaz zopakovat a stránku obnovit.

Hotová verze appky je přibalená v `server/web/`, takže **http://localhost:8000** funguje i bez Flutteru.
Krok 2a je potřeba jen po změně kódu appky. Aby změnu viděli i ostatní, spusť `./tools/build_web.sh`
(aktualizuje `server/web/`) a commitni ji. Jednodušší testovací stránka serveru je na http://localhost:8000/test.

### 2b. Spustit appku na telefonu

Potřebuješ navíc **Xcode** (iPhone, jen na Macu) nebo **Android Studio** (Android).

```bash
cd app
./setup.sh        # jen poprvé: nastaví oprávnění ke kameře a poloze a stáhne balíčky
flutter devices   # ukáže připojený telefon / emulátor
flutter run --dart-define=API_URL=http://<IP-tveho-pocitace>:8000
```

- Telefon a počítač se serverem musí být **ve stejné Wi-Fi**.
- IP počítače: Mac `ipconfig getifaddr en0`, Windows `ipconfig` (řádek „IPv4 Address“).
- Adresu serveru jde změnit i přímo v appce: **Nastavení → Adresa serveru**.
- Android emulátor: `http://10.0.2.2:8000`, iOS simulátor: `http://localhost:8000`.
- **Windows:** `setup.sh` nejde spustit; místo něj stačí `flutter pub get` (oprávnění pro Android už jsou v gitu).

### Další příkazy

| Co | Příkaz |
|---|---|
| Kontrola kódu a testy appky (bez telefonu) | `cd app && flutter analyze && flutter test` |
| Server s výchozím modelem ViT (SigLIP 2) | `MODEL_BACKEND=vit .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000` |
| Server s výchozím modelem YOLO (`waste.pt`) | `MODEL_BACKEND=yolo MODEL_PATH=models/waste.pt .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000` |
| Spuštění v produkci (Docker Compose) | `docker compose up -d --build` |
| Aktualizace míst z OpenStreetMap (občas) | `cd server && .venv/bin/python data/import_osm.py` |
| Dokumentace API (Swagger) | http://localhost:8000/docs |
| Webový přehled a správa (přihlášení) | http://localhost:8000/prehled |
| Srovnávací analýza lokálních AI modelů | [SROVNANI_MODELU.md](SROVNANI_MODELU.md) |
| Doučování ViT a trénování YOLO | [DOUCOVANI_AI.md](DOUCOVANI_AI.md), [server/training/README.md](server/training/README.md) |
| Aktualizovat přibalenou appku (`server/web/`) | `./tools/build_web.sh` |

## Struktura

| Cesta | Co tam je |
|---|---|
| `app/lib/screens/` | obrazovky: Třídit, Výsledek s mapou, Mapa, Přehled (vč. doučování ViT), SWAP, Nastavení (vč. výběru modelu) |
| `app/lib/services/` | komunikace se serverem (`ApiService`), GPS poloha (`LocationService`) |
| `server/app/main.py` | FastAPI endpointy (rozpoznávání, mapa, autentizace, správa modelu a ViT doučování) |
| `server/app/model.py` | správa modelů **ViT (SigLIP 2)** + **YOLO** a few-shot embeddingy (Tip-Adapter) |
| `server/app/storage.py` | SQLite databáze (`history.db` – skeny, uživatelé, nastavení, `vit_examples`) a ukládání fotek |
| `server/app/static/` | webový přehled `/prehled` (`history.html`) a testovací stránka `/test` (`test.html`) |
| `server/app/waste_guide.py` | 20 štítků (`LABELS`) → 14 kategorií (`CATEGORIES`) → kontejnery, rady a OSM tagy |
| `server/app/places.py` | hledání nejbližšího místa (lokální data + Overpass cache) |
| `server/data/` | místa z OpenStreetMap + skript na jejich stažení |
| `server/training/` | příprava fotek a trénování vlastního YOLO modelu |
| `SROVNANI_MODELU.md` | benchmark YOLO vs. SigLIP 2 (ViT) vs. OpenCLIP vs. Qwen3-VL-2B na reálných fotkách |
| `DOUCOVANI_AI.md` | postup okamžitého doučování ViT i dotrénování YOLO |
| `Recycle_AI.apk` | hotový instalační balíček Android aplikace (v0.2.0, napojený na `https://odpady.litecode.net`) |

## Licence a zdroje

| Součást | Model / balíček / zdroj | Licence |
|---|---|---|
| **Výchozí AI model (ViT)** | [Google SigLIP 2](https://huggingface.co/google/siglip2-base-patch16-384) (`timm/ViT-B-16-SigLIP2-384`) | **Apache-2.0** |
| **Knihovny pro ViT** | `open-clip-torch` (MIT), `timm` (Apache-2.0), `transformers` (Apache-2.0), `PyTorch` (BSD-3-Clause) | **MIT / Apache-2.0 / BSD** |
| **Volitelný AI model (YOLO)** | [Ultralytics YOLO11](https://github.com/ultralytics/ultralytics) (`ultralytics`, váhy odvozené z `yolo11n-cls.pt` v `server/models/waste.pt`) | **AGPL-3.0** *(nebo komerční Ultralytics Enterprise)* |
| **Trénovací dataset pro `waste.pt`** | [Waste Classification Harmonized Dataset](https://huggingface.co/datasets/TrashBusters/combined) | **MIT** |
| **Mapová data** | © přispěvatelé [OpenStreetMap](https://www.openstreetmap.org/copyright) | **ODbL** |
| **Aplikace a backend** | Flutter (BSD-3-Clause), FastAPI (MIT), Pillow (MIT-CMU) | **BSD / MIT** |

> **Poznámka k AGPL-3.0:** Model **ViT (SigLIP 2)** a všechny jeho knihovny jsou pod permisivními licencemi **Apache-2.0 / MIT** (volné i pro případné uzavřené komerční použití). Volitelný backend **YOLO (`ultralytics`)** podléhá licenci **AGPL-3.0**, která při síťovém provozu vyžaduje zveřejnění zdrojových kódů serveru pod AGPL-3.0 (pro otevřený soutěžní/studentský repozitář je v pořádku; pro případné uzavřené nasazení lze závislost `ultralytics` a `waste.pt` jednoduše odebrat a používat čistě ViT).

## Tým

- Elen Cieslarova
- Max Martynek
- Damian Dampha
- Antonín Kučera
- Patrik Balog
