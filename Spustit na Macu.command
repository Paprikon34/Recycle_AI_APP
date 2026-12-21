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

# 1) Python 3.11+ (doporučeno 3.12)
PY=""
for cand in python3.12 python3.11 python3.13 /opt/homebrew/bin/python3.12 /usr/local/bin/python3.12 python3; do
  if command -v "$cand" >/dev/null 2>&1; then
    if "$cand" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' 2>/dev/null; then
      PY="$cand"
      break
    fi
  fi
done

if [ -z "$PY" ]; then
  echo "Chybí Python 3.11 nebo novější (systémový Python na Macu je příliš starý)."
  echo "  1. Stáhni a nainstaluj Python 3.12 z: https://www.python.org/downloads/macos/"
  echo "  2. Pak tento soubor spusť znovu."
  read -r -p "Stiskni Enter pro zavření…"
  exit 1
fi

# 2) Knihovny pro AI (jen poprvé)
if [ ! -f .venv/.nainstalovano ]; then
  echo "První spuštění: instaluji knihovny pro AI."
  echo "Trvá to 10–20 minut a stahuje se asi 1 GB. Okno nezavírej."
  echo
  "$PY" -m venv .venv || fail "Nepodařilo se vytvořit prostředí pro Python."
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
