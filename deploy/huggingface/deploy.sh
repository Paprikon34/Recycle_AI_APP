#!/usr/bin/env bash
# Nahraje appku na Hugging Face Spaces -> veřejný odkaz, který funguje bez instalace.
#
# Poprvé:
#   1. založ si účet na https://huggingface.co (zdarma)
#   2. vytvoř token s právem zápisu: https://huggingface.co/settings/tokens  (New token -> Write)
#   3. přihlas se:  server/.venv/bin/hf auth login   (vlož token)
# Pak (i při každé další aktualizaci):
#   ./deploy/huggingface/deploy.sh            # Space se bude jmenovat recycle-ai
#   ./deploy/huggingface/deploy.sh jine-jmeno
#
# Nahrává se appka z server/web/ – po změně appky nejdřív spusť ./tools/build_web.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
SPACE="${1:-recycle-ai}"
PY=server/.venv/bin/python
HF=server/.venv/bin/hf

[ -x "$HF" ] || "$PY" -m pip install -q huggingface_hub
HF_USER=$("$PY" -c "from huggingface_hub import whoami; print(whoami()['name'])" 2>/dev/null) || {
  echo "Nejsi přihlášený. Spusť:  $HF auth login   a vlož token z https://huggingface.co/settings/tokens"
  exit 1
}
[ -f server/web/index.html ] || { echo "Chybí server/web/ – spusť ./tools/build_web.sh"; exit 1; }

# Složit jen to, co server potřebuje (bez virtuálního prostředí, modelů a trénovacích dat)
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
rsync -a \
  --exclude '.venv/' --exclude '__pycache__/' --exclude '*.pt' --exclude 'models/' \
  --exclude 'training/' --exclude '.env' --exclude '*.log' \
  server/ "$STAGE/server/"
cp deploy/huggingface/Dockerfile deploy/huggingface/README.md "$STAGE/"

REPO="$HF_USER/$SPACE"
"$HF" repos create "$REPO" --repo-type space --space-sdk docker --exist-ok >/dev/null
"$HF" upload "$REPO" "$STAGE" . --repo-type space --delete '*' \
  --commit-message "Aktualizace z GitHubu ($(git rev-parse --short HEAD 2>/dev/null || echo local))"

HOST=$(echo "$HF_USER-$SPACE" | tr '[:upper:]_.' '[:lower:]--')
echo
echo "✅ Nahráno. Hugging Face teď sestavuje appku (poprvé 5–10 minut)."
echo "   Průběh:          https://huggingface.co/spaces/$REPO"
echo "   Odkaz pro lidi:  https://$HOST.hf.space"
