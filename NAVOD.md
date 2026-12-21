# Návod: jak spustit Recycle AI

Máš dvě možnosti:

| Možnost | Pro koho | Co musíš umět |
|---|---|---|
| [**A. Dvojklik na počítači**](#možnost-a-dvojklik-na-počítači) | kdokoliv | stáhnout a rozbalit soubor |
| [**B. Pro vývojáře**](#možnost-b-pro-vývojáře-terminál) | kdo chce měnit kód nebo appku nahrát do telefonu | pracovat s terminálem |

---

## Možnost A: Dvojklik na počítači

Appka poběží přímo na tvém počítači. **Poprvé to trvá 10–20 minut** (stahuje se asi 1 GB), příště se spustí hned.

### 1. Stáhni appku

1. Otevři https://github.com/Paprikon34/Recycle_AI_APP
2. Klikni na zelené tlačítko **„<> Code“** (vpravo nahoře nad seznamem souborů).
3. Klikni na **„Download ZIP“**. Stáhne se soubor `Recycle_AI_APP-main.zip`.
4. Otevři složku **Stažené soubory** (Downloads) a soubor rozbal:
   - **Mac:** dvakrát klikni na soubor `.zip`. Vedle se objeví složka `Recycle_AI_APP-main`.
   - **Windows:** klikni na soubor pravým tlačítkem → **Extrahovat vše…** → **Extrahovat**.

### 2. Spusť appku

**Mac:**
1. Otevři složku `Recycle_AI_APP-main`.
2. Klikni **pravým tlačítkem** (nebo se zmáčknutou klávesou Control) na **„Spustit na Macu“** a vyber **Otevřít**.
3. Mac se zeptá, jestli to opravdu chceš otevřít (soubor je stažený z internetu). Klikni **Otevřít**.
   - Pokud tam tlačítko **Otevřít** není: otevři **Nastavení systému → Soukromí a zabezpečení**, sjeď dolů
     a u hlášky o „Spustit na Macu“ klikni **Přesto otevřít**.
4. Otevře se okno s textem. **Poprvé:** pokud Mac nabídne instalaci „vývojářských nástrojů“, klikni
   **Instalovat**, počkej na konec a soubor spusť znovu (krok 2).
5. Počkej. Poprvé se instaluje 10–20 minut. Pak se **sama otevře appka v prohlížeči**.

**Windows:**
1. Otevři rozbalenou složku `Recycle_AI_APP-main` (uvnitř může být ještě jedna se stejným jménem, otevři i tu).
2. Dvakrát klikni na **„Spustit na Windows“**.
3. Pokud Windows ukáže modré okno **„Systém Windows ochránil váš počítač“**: klikni na **Další informace**
   a pak **Přesto spustit**.
4. Pokud na počítači chybí Python, soubor ho zkusí nainstalovat sám. Když se zeptá na povolení, klikni **Ano**.
   Po instalaci okno zavři a **spusť soubor znovu**.
5. Pokud se objeví okno **Brány firewall**, klikni **Povolit přístup**.
6. Počkej. Poprvé se instaluje 10–20 minut. Pak se **sama otevře appka v prohlížeči**.

### 3. Používání

- **Černé (nebo bílé) okno s textem nech otevřené**, dokud appku používáš. Zavřením okna se appka vypne.
- Příště stačí znovu dvojklik na „Spustit na …“. Appka naběhne za pár vteřin.
- Kdyby se prohlížeč neotevřel sám, otevři **http://localhost:8000**.

---

## Možnost B: Pro vývojáře (terminál)

Tahle část je pro ty, kdo chtějí měnit kód nebo spustit appku v telefonu.
U každého kroku je napsáno, **co udělat**, **co přesně napsat** a **co máš vidět**, když se to povedlo.
Kde se postup pro **Mac** a **Windows** liší, jsou to dvě samostatné části.

### Obsah

- [Co tě čeká](#co-tě-čeká)
- [Krok 1: Otevři terminál](#krok-1-otevři-terminál)
- [Krok 2: Nainstaluj Git a Python](#krok-2-nainstaluj-git-a-python)
- [Krok 3: Nainstaluj Flutter](#krok-3-nainstaluj-flutter)
- [Krok 4: Stáhni projekt](#krok-4-stáhni-projekt)
- [Krok 5: Připrav server (jen poprvé)](#krok-5-připrav-server-jen-poprvé)
- [Krok 6: Spusť server](#krok-6-spusť-server)
- [Krok 7: Spusť appku v prohlížeči](#krok-7-spusť-appku-v-prohlížeči)
- [Krok 8 (volitelné): Appka v telefonu](#krok-8-volitelné-appka-v-telefonu)
- [Příště: rychlé spuštění](#příště-rychlé-spuštění)
- [Když něco nefunguje](#když-něco-nefunguje)

---

### Co tě čeká

| | |
|---|---|
| **Čas** | poprvé 30–60 minut (hlavně stahování), příště 1 minuta |
| **Místo na disku** | zhruba 3 GB (Flutter a knihovny pro AI) |
| **Internet** | ano, hodně se stahuje |
| **Výsledek** | appka běží v prohlížeči na tvém počítači. Volitelně i v telefonu (krok 8). |

Appka má dvě části a obě musí běžet:
1. **Server** (složka `server/`): AI, která pozná odpad na fotce, a databáze míst na mapě.
2. **Appka** (složka `app/`): to, co uživatel vidí a ovládá.

---

### Krok 1: Otevři terminál

Terminál je okno, do kterého se píšou příkazy. Všechno v tomhle návodu se dělá v něm.

#### Mac
1. Zmáčkni **Cmd + mezerník** (otevře se hledání Spotlight).
2. Napiš `Terminál` (nebo `Terminal`) a zmáčkni **Enter**.
3. Otevře se okno s textem končícím znakem `%`. Sem budeš psát příkazy.

#### Windows
1. Klikni na **Start** (logo Windows vlevo dole).
2. Napiš `PowerShell` a klikni na **Windows PowerShell**.
3. Otevře se modré nebo černé okno s textem končícím `>`. Sem budeš psát příkazy.

> **Jak psát příkazy:** příkaz zkopíruj z návodu, vlož do terminálu (Mac: **Cmd+V**,
> Windows: **pravé tlačítko myši** nebo **Ctrl+V**) a zmáčkni **Enter**. Počkej, až příkaz doběhne,
> tedy až se znovu objeví `%` nebo `>`. Teprve pak piš další.

---

### Krok 2: Nainstaluj Git a Python

**Git** stáhne projekt z GitHubu. **Python** spouští server s AI.

#### Mac

**Git:**
1. Do terminálu napiš:
   ```
   xcode-select --install
   ```
2. Objeví se okno s dotazem na instalaci vývojářských nástrojů. Klikni **Instalovat** a pak **Souhlasím**.
   Instalace trvá 5–15 minut.
   - Pokud terminál napíše `command line tools are already installed`, už je máš a můžeš pokračovat.

**Python 3.12:**
1. Otevři https://www.python.org/downloads/macos/ a stáhni **Python 3.12** (verze 3.12 je ověřená volba; systémový Python 3.9 na Macu už je zastaralý).
2. Spusť stažený `.pkg` instalátor a projdi instalaci až do konce.
3. Zavři Terminál, otevři ho znovu a ověř instalaci:
   ```
   git --version
   python3 --version
   ```
   **Máš vidět** něco jako `git version 2.39.5` a `Python 3.12.8` (čísla se můžou lišit, potřeba je Python 3.11+).

#### Windows

**Git:**
1. Otevři https://git-scm.com/download/win a stáhni **64-bit Git for Windows Setup**.
2. Spusť stažený soubor a v instalaci jen klikej **Next** (výchozí nastavení jsou v pořádku), na konci **Install** a **Finish**.

**Python:**
1. Otevři https://www.python.org/downloads/windows/ a stáhni **Python 3.12** (odkaz „Windows installer (64-bit)“ u nejnovější verze 3.12.x).
   Verze 3.12 je ověřená volba, se kterou knihovny pro AI fungují.
2. Spusť stažený soubor.
3. ⚠️ **Úplně dole zaškrtni „Add python.exe to PATH“.** Bez toho nebude nic dalšího fungovat.
4. Klikni na **Install Now** a počkej na konec.

**Ověření:**
1. **Zavři PowerShell a otevři ho znovu** (jinak nové programy nenajde).
2. Napiš:
   ```
   git --version
   python --version
   ```
   **Máš vidět** něco jako `git version 2.47.0.windows.1` a `Python 3.12.8`.
   - Pokud se místo toho otevře **Microsoft Store**, Python se nenainstaloval správně. Spusť instalaci znovu a zaškrtni „Add python.exe to PATH“.

---

### Krok 3: Nainstaluj Flutter

**Flutter** je nástroj, ve kterém je napsaná appka.

#### Mac

1. Stáhni Flutter (trvá pár minut):
   ```
   git clone https://github.com/flutter/flutter.git -b stable ~/development/flutter
   ```
2. Řekni počítači, kde Flutter je (příkaz zkopíruj celý):
   ```
   echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
   ```
3. **Zavři terminál a otevři ho znovu.**
4. Ověř instalaci (poprvé se ještě něco dostahuje, trvá to 1–3 minuty):
   ```
   flutter --version
   ```
   **Máš vidět** něco jako `Flutter 3.50.1 • channel stable`.

#### Windows

1. Stáhni Flutter (trvá pár minut):
   ```
   git clone https://github.com/flutter/flutter.git -b stable C:\src\flutter
   ```
2. Řekni počítači, kde Flutter je:
   1. Klikni na **Start**, napiš `proměnné prostředí` a vyber **Upravit proměnné prostředí pro váš účet**
      (anglicky „Edit environment variables for your account“).
   2. V horní části okna klikni na řádek **Path** a pak na **Upravit…**
   3. Klikni na **Nový** a napiš `C:\src\flutter\bin`
   4. Klikni na **OK** a v dalším okně znovu **OK**.
3. **Zavři PowerShell a otevři ho znovu.**
4. Ověř instalaci (poprvé se ještě něco dostahuje, trvá to 1–3 minuty):
   ```
   flutter --version
   ```
   **Máš vidět** něco jako `Flutter 3.50.1 • channel stable`.

---

### Krok 4: Stáhni projekt

1. Přejdi do složky Dokumenty.

   **Mac:**
   ```
   cd ~/Documents
   ```
   **Windows:**
   ```
   cd $HOME\Documents
   ```
2. Stáhni projekt:
   ```
   git clone https://github.com/Paprikon34/Recycle_AI_APP.git
   ```
   **Máš vidět** na konci `done.` Ve složce Dokumenty teď je složka **Recycle_AI_APP**.

---

### Krok 5: Připrav server (jen poprvé)

Tady se stáhnou knihovny pro AI. **Trvá to 5–15 minut** a stahuje se asi 1 GB, tak buď trpělivý.

#### Mac

1. Přejdi do složky serveru:
   ```
   cd ~/Documents/Recycle_AI_APP/server
   ```
2. Vytvoř pro server oddělené prostředí (aby se knihovny nepletly s jinými programy):
   ```
   python3 -m venv .venv
   ```
   Nic se nevypíše, to je v pořádku.
3. Nainstaluj knihovny:
   ```
   .venv/bin/pip install -r requirements.txt
   ```
   Bude běžet hodně textu. **Máš vidět** na konci řádek začínající `Successfully installed …`.
   Žlutá upozornění (`WARNING`) nevadí.

#### Windows

1. Přejdi do složky serveru:
   ```
   cd $HOME\Documents\Recycle_AI_APP\server
   ```
2. Vytvoř pro server oddělené prostředí:
   ```
   python -m venv .venv
   ```
   Nic se nevypíše, to je v pořádku.
3. Nainstaluj knihovny:
   ```
   .venv\Scripts\pip install -r requirements.txt
   ```
   **Máš vidět** na konci řádek začínající `Successfully installed …`. Žlutá upozornění (`WARNING`) nevadí.

---

### Krok 6: Spusť server

#### Mac
```
cd ~/Documents/Recycle_AI_APP/server
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
```

#### Windows
```
cd $HOME\Documents\Recycle_AI_APP\server
.venv\Scripts\uvicorn app.main:app --host 0.0.0.0 --port 8000
```

**Co se stane:**
- Poprvé se automaticky stáhne výchozí AI model **ViT (`ViT-B-16-SigLIP2-384`, ~1,5 GB)** – pár desítek sekund to potrvá a pak zůstane uložený v cache. *(Pokud chceš lehčí start jen s lokálním YOLO modelem z repozitáře, spusť server s proměnnou `MODEL_BACKEND=yolo`.)*
- Na Macu se může objevit varování `NotOpenSSLWarning`. **Nevadí**, ignoruj ho.
- **Máš vidět** řádek `Uvicorn running on http://0.0.0.0:8000` a pod ním `Application startup complete.`
- Pokud se objeví okno **„Přijímat příchozí připojení?“** (Mac) nebo **„Brána Windows Defender Firewall…“** (Windows),
  klikni na **Povolit**. Je to potřeba, aby se k serveru připojil telefon.

⚠️ **Toto okno terminálu nech otevřené.** Server běží jen, dokud je okno otevřené.
Vypnutí serveru: klikni do okna a zmáčkni **Ctrl+C**.

**Kontrola:** v prohlížeči otevři http://localhost:8000/api/v1/health
**Máš vidět** text začínající `{"status":"ok"`.

---

### Krok 7: Spusť appku v prohlížeči

Server z kroku 6 musí pořád běžet. Proto si otevři **nové, druhé okno terminálu**:
- **Mac:** v terminálu zmáčkni **Cmd+N**.
- **Windows:** otevři PowerShell znovu přes Start (stejně jako v kroku 1).

#### Mac
```
cd ~/Documents/Recycle_AI_APP/app
flutter build web --base-href /app/
```

#### Windows
```
cd $HOME\Documents\Recycle_AI_APP\app
flutter build web --base-href /app/
```

Sestavení trvá 1–3 minuty. **Máš vidět** na konci `✓ Built build/web`.

**Otevři appku:** v prohlížeči (Chrome, Safari, Edge…) otevři **http://localhost:8000/app/**

#### Jak appku vyzkoušet
1. Dole je menu: **Třídit**, **Mapa**, **Přehled**, **SWAP**, **Nastavení**.
2. V **Třídit** klikni na **Vyfotit** a vyber fotku z počítače (v prohlížeči se místo fotoaparátu vybírá soubor).
3. Ukáže se, co na fotce je, do jakého kontejneru to patří, použitý AI model (`Model: ViT` nebo `Model: YOLO`) a mapa s nejbližšími místy.
   Když se prohlížeč zeptá na **polohu**, klikni **Povolit**. Když ji nepovolíš, místa se hledají od středu Ostravy.
4. V **Nastavení** uvidíš, jestli je appka připojená k serveru (zelená tečka = Připojeno), a můžeš přepínat **Model pro rozpoznávání (ViT / YOLO)**. Přihlášený administrátor může navíc v **Přehledu** (i na `/prehled`) kliknutím na **🎓 Doučit ViT** okamžitě doučovat model na konkrétních českých obalech.

> **Rozpoznávání:** Výchozí model **ViT (SigLIP 2)** rozpoznává všech 14 kategorií odpadu (plast, papír, sklo, kovy, nápojové kartony, bio, textil, elektro, baterie, zářivky, olej, léky, sběrný dvůr, směsný). Více viz [SROVNANI_MODELU.md](SROVNANI_MODELU.md) a [DOUCOVANI_AI.md](DOUCOVANI_AI.md).

> **Změnil jsi něco v kódu appky?** Zopakuj `flutter build web --base-href /app/` a obnov stránku v prohlížeči.

---

### Krok 8 (volitelné): Appka v telefonu

Tohle je složitější a potřebuješ k tomu kabel k telefonu. Pro vyzkoušení appky stačí krok 7.

#### Nejdřív zjisti IP adresu počítače

Telefon se k serveru připojuje přes Wi-Fi, takže potřebuje adresu počítače.

- **Mac:** v terminálu napiš `ipconfig getifaddr en0`. Vypíše něco jako `192.168.1.50`.
- **Windows:** v PowerShellu napiš `ipconfig` a najdi řádek **IPv4 Address** u Wi-Fi, třeba `192.168.1.50`.

⚠️ **Telefon i počítač musí být ve stejné Wi-Fi.** Školní Wi-Fi (např. eduroam) často zakazuje
spojení mezi zařízeními. Pak zapni na telefonu **hotspot** a připoj k němu počítač.

#### Android (jde na Macu i Windows)

**1. Nainstaluj Android Studio**
1. Stáhni z https://developer.android.com/studio a nainstaluj (výchozí nastavení).
2. Spusť Android Studio a projdi úvodního průvodce (**Next** → **Standard** → **Next** → **Finish**). Stáhne Android SDK.
3. Na úvodní obrazovce klikni na **More Actions → SDK Manager**, otevři záložku **SDK Tools**,
   zaškrtni **Android SDK Command-line Tools** a klikni **OK**.
4. V terminálu potvrď licence (na každou otázku napiš `y` a Enter):
   ```
   flutter doctor --android-licenses
   ```

**2. Připrav telefon**
1. V telefonu otevři **Nastavení → O telefonu** a **7× klepni na „Číslo sestavení“** (Build number).
   Objeví se „Nyní jste vývojář“.
2. V **Nastavení → Systém → Možnosti pro vývojáře** zapni **Ladění USB** (USB debugging).
   (Na některých telefonech jsou Možnosti pro vývojáře přímo v Nastavení.)
3. Připoj telefon kabelem k počítači. Na telefonu se objeví dotaz **„Povolit ladění USB?“**: klikni **Povolit**.

**3. Spusť appku**
1. Ověř, že počítač telefon vidí:
   ```
   flutter devices
   ```
   **Máš vidět** v seznamu svůj telefon.
2. Přejdi do složky appky (Mac: `cd ~/Documents/Recycle_AI_APP/app`, Windows: `cd $HOME\Documents\Recycle_AI_APP\app`).
3. Spusť appku. Místo `192.168.1.50` napiš **svoji IP adresu**:
   ```
   flutter run --dart-define=API_URL=http://192.168.1.50:8000
   ```
   Poprvé to trvá **5–10 minut** (stahuje se spousta věcí). Pak se appka sama otevře v telefonu.

#### iPhone (jen na Macu)

**1. Nainstaluj Xcode**
1. Otevři **App Store**, najdi **Xcode** a nainstaluj ho (je velký, trvá to dlouho).
2. Spusť Xcode jednou, odsouhlas licenci a nech ho doinstalovat součásti (včetně **iOS**).
3. V terminálu napiš:
   ```
   flutter doctor
   ```
   Pokud u Xcode vidíš ✗ nebo !, udělej přesně to, co je pod tím napsané (vypíše přesné příkazy), a pusť `flutter doctor` znovu.

**2. Připrav projekt (jen poprvé)**
1. V terminálu:
   ```
   cd ~/Documents/Recycle_AI_APP/app
   ./setup.sh
   open ios/Runner.xcworkspace
   ```
2. Otevře se Xcode. Vlevo klikni na **Runner** (modrá ikona úplně nahoře), uprostřed vyber **Signing & Capabilities**.
3. U **Team** klikni na **Add an Account…** a přihlas se svým Apple ID. Pak vyber svůj tým („Personal Team“).
4. Pokud Xcode hlásí chybu u **Bundle Identifier**, přepiš `cz.recycleai.recycleAi` na něco unikátního,
   třeba `cz.recycleai.tvojejmeno`.

**3. Připrav iPhone**
1. Připoj iPhone kabelem a na telefonu potvrď **Důvěřovat tomuto počítači**.
2. Na iPhonu zapni **Nastavení → Soukromí a zabezpečení → Režim pro vývojáře** (telefon se restartuje).

**4. Spusť appku** (místo `192.168.1.50` napiš svoji IP adresu):
```
flutter run --dart-define=API_URL=http://192.168.1.50:8000
```
- Pokud iPhone hlásí **„Nedůvěryhodný vývojář“**: na iPhonu otevři **Nastavení → Obecné → Správa VPN a zařízení**,
  klepni na svůj Apple ID a **Důvěřovat**. Pak příkaz spusť znovu.
- S bezplatným Apple ID appka v telefonu funguje **7 dní**, pak ji stačí nahrát znovu stejným příkazem.

#### V telefonu
- Appka se při focení zeptá na **fotoaparát** a při hledání míst na **polohu**. Povol obojí.
- Pokud v **Nastavení** appky vidíš **Nedostupný**: zkontroluj, že server běží (krok 6),
  telefon je ve stejné Wi-Fi a adresa v **Nastavení → Adresa serveru** je správná (např. `http://192.168.1.50:8000`).

---

### Příště: rychlé spuštění

Kroky 1–5 se dělají jen jednou. Příště stačí:

1. **Terminál 1: server**
   - Mac: `cd ~/Documents/Recycle_AI_APP/server && .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000`
   - Windows: `cd $HOME\Documents\Recycle_AI_APP\server; .venv\Scripts\uvicorn app.main:app --host 0.0.0.0 --port 8000`
2. Otevři **http://localhost:8000/app/**. Appka je už sestavená z minula.

**Stáhnout nejnovější verzi od týmu** (před spuštěním serveru):
```
cd ~/Documents/Recycle_AI_APP
git pull
```
(Windows: `cd $HOME\Documents\Recycle_AI_APP` a pak `git pull`.) Potom zopakuj v `app/` příkaz `flutter build web --base-href /app/`.

---

### Když něco nefunguje

| Co vidíš | Co s tím |
|---|---|
| `command not found: flutter` / `flutter: The term 'flutter' is not recognized` | Zavři a znovu otevři terminál. Když to nepomůže, zopakuj krok 3, bod 2. |
| Windows: `Cannot find path '…\Documents'` | Dokumenty máš v OneDrivu. Místo `$HOME\Documents` piš všude `$HOME\OneDrive\Documents` (nebo `$HOME\OneDrive\Dokumenty`). |
| `python: command not found` (Mac) | Na Macu se píše `python3`, ne `python`. |
| Na Windows se po napsání `python` otevře Microsoft Store | Přeinstaluj Python a zaškrtni **Add python.exe to PATH** (krok 2). |
| Chyba při `pip install` u `torch` | Máš nejspíš moc novou verzi Pythonu. Na Windows nainstaluj Python **3.12** a krok 5 zopakuj (předtím smaž složku `server\.venv`). |
| `address already in use` / `Errno 48` / `10048` | Server už běží v jiném okně. Použij to okno, nebo ho zavři (**Ctrl+C**) a spusť znovu. |
| `No such file or directory: .venv/bin/uvicorn` | Nejsi ve složce `server`, nebo jsi nedokončil krok 5. |
| Stránka http://localhost:8000 se nenačte | Server neběží: podívej se do okna s ním (krok 6). |
| Na http://localhost:8000/app/ je „Appka ještě není sestavená“ | Udělej krok 7 a obnov stránku. |
| AI věc na fotce nepozná nebo pozná špatně | Je to normální, AI zatím není natrénovaná na odpad. Zkus lahev, hrnek, telefon nebo ovoce. |
| Mapa je šedá, bez ulic | Chybí internet, mapové podklady se stahují online. |
| Telefon se nepřipojí k serveru | Stejná Wi-Fi? Správná IP adresa? Povolil jsi firewall (krok 6)? Na školní Wi-Fi použij hotspot. |
| `flutter devices` telefon nevidí | Android: zapnuté Ladění USB a potvrzený dotaz na telefonu? Zkus jiný kabel (některé umí jen nabíjet). |

Pořád nic? Zkopíruj **celý text chyby** z terminálu a pošli ho do týmové skupiny.
