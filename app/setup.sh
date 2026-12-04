#!/usr/bin/env bash
# Jednorázová příprava nativních projektů (android/ a ios/) pro Flutter appku.
# Spusť ze složky app/:  ./setup.sh
# Potřebuješ nainstalovaný Flutter (flutter doctor). Pro iOS navíc Xcode na Macu.
set -euo pipefail
cd "$(dirname "$0")"

# 1) Vygeneruje android/ a ios/ (náš kód v lib/ ani pubspec.yaml nepřepíše)
flutter create --org cz.recycleai --project-name recycle_ai --platforms=android,ios .
rm -f test/widget_test.dart   # ukázkový test z šablony (testuje počítadlo, které nemáme)

# 2) Android: internet + poloha, a povolit http:// (bez TLS) kvůli serveru v lokální síti
MANIFEST=android/app/src/main/AndroidManifest.xml
for PERM in INTERNET ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION; do
  if ! grep -q "android.permission.$PERM\"" "$MANIFEST"; then
    perl -0pi -e "s|(<manifest[^>]*>)|\$1\n    <uses-permission android:name=\"android.permission.$PERM\"/>|" "$MANIFEST"
  fi
done
if ! grep -q usesCleartextTraffic "$MANIFEST"; then
  perl -0pi -e 's|<application|<application android:usesCleartextTraffic="true"|' "$MANIFEST"
fi

# 3) iOS: texty k oprávněním (bez nich appka při otevření kamery spadne) + http v lokální síti
PLIST=ios/Runner/Info.plist
if [ -f "$PLIST" ] && command -v plutil >/dev/null; then
  plutil -replace NSCameraUsageDescription -string "Fotoaparát potřebujeme k vyfocení odpadu, který chceš roztřídit." "$PLIST"
  plutil -replace NSPhotoLibraryUsageDescription -string "Přístup ke galerii potřebujeme, abys mohl vybrat fotku odpadu." "$PLIST"
  plutil -replace NSAppTransportSecurity -json '{"NSAllowsArbitraryLoads":true,"NSAllowsLocalNetworking":true}' "$PLIST"
  plutil -replace NSLocationWhenInUseUsageDescription -string "Poloha slouží k nalezení nejbližšího kontejneru nebo sběrného dvora." "$PLIST"
  plutil -replace NSLocalNetworkUsageDescription -string "Appka se připojuje k AI serveru v tvé síti." "$PLIST"
else
  echo "UPOZORNĚNÍ: Info.plist neupraven (chybí plutil – nejsi na Macu?). Doplň ručně podle README." >&2
fi

flutter pub get
echo "Hotovo. Spusť appku:  flutter run --dart-define=API_URL=http://<IP-pocitace>:8000"
