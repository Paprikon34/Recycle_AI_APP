# ♻️ Recycle AI

**Vyfoť odpad a umělá inteligence ti řekne, kam patří.**

Projekt do soutěže **Proměň svůj kraj** (VŠB – Technická univerzita Ostrava).

---

## 🌍 Problém

Většina lidí ví, že PET lahev patří do žlutého kontejneru. Ale co:

- **účtenka?** → nepatří do papíru (termopapír), patří do směsného
- **tetrapak?** → není to papír, patří do oranžového (nebo žlutého) kontejneru
- **zrcadlo nebo hrnek?** → nepatří do skla, znehodnotí jeho recyklaci
- **baterie, úsporná žárovka, starý mobil?** → nepatří do koše vůbec, jsou nebezpečné
- **léky, kuchyňský olej?** → lékárna, sběrná nádoba na oleje

Právě takové věci končí v nesprávném kontejneru nejčastěji. Kazí recyklaci a některé (baterie) můžou způsobit i požár při svozu.

## 💡 Řešení

Mobilní aplikace, ve které stačí **vyfotit předmět**. AI ho rozpozná a ukáže:

1. **co to je**
2. **do jakého kontejneru nebo kam to odnést** (barevně, na první pohled)
3. **proč** – krátké vysvětlení nebo zajímavost
4. upozornění, když jde o věc, kterou **lidi často třídí špatně**

Zaměřujeme se hlavně na **méně známé druhy odpadu**, ne jen na plast, papír a sklo.

## 🏗️ Jak to funguje (architektura)

```
┌──────────────────┐   fotka (HTTP POST)   ┌────────────────────────┐
│  Mobilní appka   │ ────────────────────▶ │  Náš server (API)      │
│  (Flutter)       │                       │  Python + FastAPI      │
│  Android / iOS   │ ◀──────────────────── │  ├─ AI model           │
└──────────────────┘   výsledek (JSON)     │  └─ databáze třídění   │
                                           └────────────────────────┘
```

- **Appka** (`app/`) – Flutter, jeden kód pro Android i iOS. Fotí, posílá fotku, zobrazuje výsledek.
- **Server** (`server/`) – Python, FastAPI. Na našem serveru běží AI model, který fotku rozpozná. Server pak podle databáze (`waste_guide.py`) přidá, kam věc patří.
- AI běží **na serveru, ne v telefonu** → appka je malá a funguje i na slabších telefonech. Model můžeme vylepšovat bez aktualizace appky.

### API

| Metoda | Adresa | Popis |
|---|---|---|
| `GET` | `/api/v1/health` | Ověření, že server běží |
| `POST` | `/api/v1/recognize` | Pošle fotku (pole `image`), vrátí výsledek |

Ukázka odpovědi:

```json
{
  "label": "receipt",
  "name": "Účtenka (termopapír)",
  "confidence": 0.72,
  "bin": "Směsný odpad – NE do papíru",
  "bin_color": "#212121",
  "tip": "Termopapír obsahuje chemikálie, které znečišťují recyklovaný papír.",
  "is_uncommon": true,
  "alternatives": [{ "label": "paper", "name": "Papír / karton", "confidence": 0.15 }]
}
```

Interaktivní dokumentace API: po spuštění serveru na `http://localhost:8000/docs`.

## 📁 Struktura projektu

```
Recycle_AI_APP/
├── app/                      # Flutter mobilní aplikace
│   ├── pubspec.yaml          # závislosti appky
│   └── lib/
│       ├── main.dart         # start appky, vzhled
│       ├── config.dart       # adresa serveru
│       ├── models/           # datové třídy (výsledek z API)
│       ├── services/         # komunikace se serverem
│       └── screens/          # obrazovky (domů, výsledek)
├── server/                   # API server s AI
│   ├── requirements.txt      # Python knihovny
│   ├── app/
│   │   ├── main.py           # API endpointy
│   │   ├── model.py          # obal kolem AI modelu (zatím DEMO)
│   │   └── waste_guide.py    # databáze: co kam patří
│   └── models/               # sem patří soubor s modelem (není v gitu)
└── docs/                     # podklady pro soutěž
```

## 🚀 Spuštění

### Server

Potřeba: Python 3.9+

```bash
cd server
python3 -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

> ⚠️ Zatím běží **DEMO model**: vrací ukázkový výsledek, aby šla vyzkoušet celá appka. Skutečný AI model se napojí v `server/app/model.py`.

### Appka

Potřeba: [Flutter](https://docs.flutter.dev/get-started/install) 3.27+, Android Studio (Android) nebo Xcode (iOS, jen na Macu).

```bash
cd app
flutter create . --platforms=android,ios --org cz.recycleai   # jen poprvé: vygeneruje složky android/ a ios/
flutter pub get
flutter run --dart-define=API_URL=http://<IP-počítače-se-serverem>:8000
```

Po `flutter create` je potřeba povolit:

- **iOS** – do `ios/Runner/Info.plist` přidat `NSCameraUsageDescription` a `NSPhotoLibraryUsageDescription` (text, proč appka chce fotoaparát).
- **Android** – pro vývoj přes `http://` (bez https) přidat do `android/app/src/main/AndroidManifest.xml` k `<application>` atribut `android:usesCleartextTraffic="true"`. Na ostrý server pak použít https.

## 🗺️ Plán

- [x] Základ appky: vyfocení → odeslání → zobrazení výsledku
- [x] Základ serveru: API + databáze třídění (zatím DEMO model)
- [ ] Vybrat a napojit AI model (hotový model dotrénovaný na odpad)
- [ ] Rozšířit databázi o další méně známé věci + ověřit pravidla a doplnit zdroje
- [ ] Pravidla podle obce / kraje (třídění se v obcích liší)
- [ ] Mapa nejbližších kontejnerů a sběrných dvorů
- [ ] Nasazení serveru (https) a test na skutečných telefonech
- [ ] Gamifikace: statistiky, kolik toho uživatel správně vytřídil

## 👥 Tým

_Doplňte jména a role._

## ⚠️ Poznámka

Pravidla třídění se v různých obcích liší. Aplikace je pomocník, ne náhrada pokynů vaší obce.
