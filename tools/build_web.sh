#!/usr/bin/env bash
# Sestaví appku pro prohlížeč a uloží hotovou verzi do server/web/ (ta je v gitu).
# Díky tomu ji kdokoliv spustí jen s Pythonem, bez Flutteru.
# Spusť po každé změně appky, kterou chceš poslat ostatním:  ./tools/build_web.sh
set -euo pipefail
cd "$(dirname "$0")/.."

(cd app && flutter build web --base-href /app/ --release)

rm -rf server/web
mkdir -p server/web
# canvaskit/ (36 MB) nepotřebujeme: prohlížeč ho stahuje z Google CDN. Mapy (.map) jsou jen pro ladění.
rsync -a --exclude 'canvaskit/' --exclude '*.map' --exclude '.last_build_id' app/build/web/ server/web/
echo "Hotovo: server/web/ ($(du -sh server/web | cut -f1)). Nezapomeň ji commitnout."
