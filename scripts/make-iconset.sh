#!/bin/zsh
# Régénère AppIcon.appiconset à partir de scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
SET=SuiviSante/Resources/Assets.xcassets/AppIcon.appiconset
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
swift scripts/make-icon.swift "$TMP/icon-1024.png"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon-1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d "$TMP/icon-1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
echo "Icônes régénérées dans $SET"
