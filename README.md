# Recycle AI

**Vyfoť odpad a umělá inteligence ti řekne, kam patří.**

Projekt do soutěže **Proměň svůj kraj** (VŠB – Technická univerzita Ostrava).

## Problém

Většina lidí ví, kam patří PET lahev. Ale co účtenka, tetrapak, zrcadlo, hrnek, baterie, úsporná žárovka, léky nebo kuchyňský olej? Právě takové věci končí v nesprávném kontejneru nejčastěji.

## Řešení

Nativní mobilní aplikace (Android + iOS, Flutter – žádný web wrapper):
1. vyfotíš odpad,
2. AI model **YOLO** na serveru pozná, co to je, a určí, kam to patří (plast, sklo, baterie, léky…),
3. appka na **mapě** ukáže **nejbližší místo**, kam to vyhodit (kontejner, sběrný dvůr, lékárna), a naviguje tě tam.

```
 app/ (Flutter)                             server/ (Python, FastAPI)
 fotka ──── POST /api/v1/recognize ──────▶  YOLO ─▶ co to je + kategorie
 poloha ─── GET  /api/v1/places ─────────▶  nejbližší místa (data z OpenStreetMap)
 mapa + navigace ◀──────── JSON ──────────
```

## Stav

- Celá cesta foto → server → AI model (**ViT / SigLIP 2** jako výchozí, volitelně **YOLO**) → kategorie → nejbližší místa na mapě.
- Data o místech pro **Ostravu**: 1 703 kontejnerů, 27 sběrných dvorů, 88 lékáren (OpenStreetMap).
- **Výchozí model:** `ViT-B-16-SigLIP2-384` (`MODEL_BACKEND=vit`) – zero-shot rozpoznává všech 14 kategorií z `server/app/waste_guide.py` a na reálných fotkách z aplikace dosáhl přesnosti **86,7 %** (13/15) oproti **46,7 %** (7/15) původního `YOLO11n-cls`. Podrobný benchmark a srovnání s OpenCLIP a Qwen3-VL-2B viz **[SROVNANI_MODELU.md](SROVNANI_MODELU.md)**.
- Původní model `YOLO11n-cls` (`server/models/waste.pt`) zůstává v repozitáři jako volitelný záložní backend (`MODEL_BACKEND=yolo`). Trénovací postup a zdroj datasetu jsou v [server/training/README.md](server/training/README.md).
- **K ověření:** Ověřit pravidla třídění s OZO Ostrava (např. kam patří nápojové kartony a kovy), viz
  `server/app/waste_guide.py`.

## Spuštění

> **Nejjednodušší:** stáhni projekt (zelené tlačítko **Code → Download ZIP**), rozbal ho
> a dvakrát klikni na **„Spustit na Macu“** nebo **„Spustit na Windows“**. Vše se nainstaluje samo
> a appka se otevře v prohlížeči. Podrobně, i s obrázkovými kroky, v **[NAVOD.md](NAVOD.md)**.
>
> Níže je stručná verze pro vývojáře.

Potřebuješ: Git, [Python 3.9+](https://www.python.org/downloads/) a [Flutter](https://docs.flutter.dev/get-started/install).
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

Pokud chybí `server/models/waste.pt`, při prvním spuštění se stáhne výchozí model `yolo11n.pt`.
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
| Server s vlastním natrénovaným modelem | `MODEL_PATH=models/waste.pt .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000` |
| Aktualizace míst z OpenStreetMap (občas) | `cd server && .venv/bin/python data/import_osm.py` |
| Dokumentace API | http://localhost:8000/docs |
| Trénování AI | návod v [server/training/README.md](server/training/README.md) |
| Aktualizovat přibalenou appku (`server/web/`) | `./tools/build_web.sh` |

## Struktura

| Cesta | Co tam je |
|---|---|
| `app/lib/screens/` | obrazovky: úvod (vyfotit/galerie), výsledek s mapou |
| `app/lib/services/` | komunikace se serverem, poloha |
| `server/app/main.py` | API endpointy |
| `server/app/model.py` | načtení YOLO (sem sáhnout při výměně modelu) |
| `server/app/waste_guide.py` | co je to za odpad → kategorie → jaké kontejnery to berou |
| `server/app/places.py` | hledání nejbližšího místa |
| `server/data/` | místa z OpenStreetMap + skript na jejich stažení |
| `server/training/` | příprava fotek a trénování vlastního modelu |

Mapová data © přispěvatelé [OpenStreetMap](https://www.openstreetmap.org/copyright) (ODbL).

## Tým

- Elen Cieslarova
- Max Martynek
- Damian Dampha
- Antonín Kučera
- Patrik Balog
