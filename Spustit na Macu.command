#!/bin/bash
# Recycle AI – spuštění na Macu dvojklikem.
# Poprvé vše potřebné nainstaluje (10–20 minut), příště startuje hned.
# Okno nech otevřené, dokud appku používáš. Zavřením okna se appka vypne.

cd "$(dirname "$0")/server" || exit 1
PORT=8000
URL="http://localhost:$PORT/"

clear
echo "♻️  Recycle AI"
echo "=============="
echo

fail() {
  echo
  echo "❌ $1"
  echo
  echo "Zkopíruj text výše a pošli ho týmu. Okno můžeš zavřít."
  read -r -p "Stiskni Enter pro zavření…"
  exit 1
}

# Už běží? Jen otevři prohlížeč.
if curl -s -o /dev/null "http://localhost:$PORT/api/v1/health"; then
  echo "Appka už běží, otevírám prohlížeč."
  open "$URL"
  exit 0
fi

# 1) Python (na Macu je součástí „vývojářských nástrojů“ od Applu)
if ! python3 --version >/dev/null 2>&1; then
  echo "Chybí Python. Otevře se okno s instalací vývojářských nástrojů od Applu:"
  echo "  klikni na „Instalovat“, počkej na dokončení a pak tento soubor spusť znovu."
  xcode-select --install >/dev/null 2>&1
  read -r -p "Stiskni Enter pro zavření…"
  exit 0
fi

# 2) Knihovny pro AI (jen poprvé)
if [ ! -f .venv/.nainstalovano ]; then
  echo "První spuštění: instaluji knihovny pro AI."
  echo "Trvá to 10–20 minut a stahuje se asi 1 GB. Okno nezavírej."
  echo
  python3 -m venv .venv || fail "Nepodařilo se vytvořit prostředí pro Python."
  .venv/bin/python -m pip install --upgrade pip || fail "Nepodařilo se aktualizovat pip. Jsi připojený k internetu?"
  .venv/bin/python -m pip install -r requirements.txt || fail "Instalace knihoven selhala. Jsi připojený k internetu?"
  touch .venv/.nainstalovano
  echo
  echo "✅ Instalace hotová."
fi

# 3) Až server naběhne, otevři prohlížeč
(
  for _ in $(seq 1 180); do
    if curl -s -o /dev/null "http://localhost:$PORT/api/v1/health"; then
      open "$URL"
      exit 0
    fi
    sleep 1
  done
) &

echo
echo "Spouštím appku… za chvíli se otevře v prohlížeči ($URL)."
echo "Toto okno nech otevřené. Appku vypneš zavřením okna."
echo
PYTHONWARNINGS=ignore .venv/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT" --log-level warning \
  || fail "Appka se nespustila."
