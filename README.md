# ♻️ Recycle AI

**Vyfoť odpad a umělá inteligence ti řekne, kam patří.**

Projekt do soutěže **Proměň svůj kraj** (VŠB – Technická univerzita Ostrava).

## 🌍 Problém

Většina lidí ví, kam patří PET lahev. Ale co účtenka, tetrapak, zrcadlo, hrnek, baterie, úsporná žárovka, léky nebo kuchyňský olej? Právě takové věci končí v nesprávném kontejneru nejčastěji.

## 💡 Řešení

Nativní mobilní aplikace (Android + iOS, Flutter – žádný web wrapper):
1. vyfotíš odpad,
2. AI model **YOLO** na serveru pozná, co to je, a určí, kam to patří (plast, sklo, baterie, léky…),
3. appka na **mapě** ukáže **nejbližší místo**, kam to vyhodit (kontejner, sběrný dvůr, lékárna), a naviguje tě tam.

```
 📱 app/ (Flutter)                          🖥️ server/ (Python, FastAPI)
 fotka ──── POST /api/v1/recognize ──────▶  YOLO ─▶ co to je + kategorie
 poloha ─── GET  /api/v1/places ─────────▶  nejbližší místa (data z OpenStreetMap)
 mapa + navigace ◀──────── JSON ──────────
```

## 🚧 Stav

- ✅ Celá cesta foto → server → YOLO → kategorie → nejbližší místa na mapě.
- ✅ Data o místech pro **Ostravu**: 1 703 kontejnerů, 27 sběrných dvorů, 88 lékáren (OpenStreetMap).
- ⚠️ **AI zatím rozpoznává špatně.** Běží obecný model `yolo11n.pt`, který se nikdy neučil na odpadu
  (pozná jen lahev, hrnek, telefon, ovoce…). **Další krok: natrénovat vlastní model**, návod je
  v [server/training/README.md](server/training/README.md).
- ⚠️ Ověřit pravidla třídění s OZO Ostrava (např. kam patří nápojové kartony a kovy), viz
  `server/app/waste_guide.py`.

## ▶️ Spuštění

### 1. Server

```bash
cd server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt     # stáhne i PyTorch, chvíli to trvá
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
```

- **Vyzkoušení v prohlížeči:** http://localhost:8000 (nahraj fotku, uvidíš výsledek i mapu; kliknutím do mapy změníš polohu).
- API dokumentace: http://localhost:8000/docs
- Vlastní model: `MODEL_PATH=models/waste.pt .venv/bin/uvicorn …`
- Aktualizace míst z OpenStreetMap (občas, např. jednou za měsíc): `.venv/bin/python data/import_osm.py`
  (jiné město: parametr `--bbox`).

### 2. Mobilní appka

Potřebuješ [Flutter](https://docs.flutter.dev/get-started/install) a k tomu Xcode (iPhone) nebo Android Studio (Android).

```bash
export PATH="$HOME/development/flutter/bin:$PATH"   # pokud máš Flutter v ~/development/flutter
cd app
./setup.sh      # jen poprvé: vygeneruje android/ a ios/, nastaví oprávnění (kamera, poloha)
flutter run --dart-define=API_URL=http://<IP-tveho-pocitace>:8000
```

- Telefon a počítač se serverem musí být ve stejné Wi-Fi. IP počítače: `ipconfig getifaddr en0` (Mac).
- Adresu serveru jde změnit i v appce (ozubené kolo vpravo nahoře).
- Kontrola kódu a testy (nepotřebují telefon): `flutter analyze` a `flutter test`.
- **Náhled appky na počítači** (bez telefonu): `flutter build web --base-href /app/`, pak běžící server
  ukáže appku na http://localhost:8000/app/. Na mobilu appka běží nativně, tohle je jen náhled.

## 📁 Struktura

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

## 👥 Tým

- Elen Cieslarova
- Max Martynek
- Damian Dampha
- Antonín Kučera
- Patrik Balog
