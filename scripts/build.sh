#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild build \
  -project SuiviSante.xcodeproj \
  -scheme SuiviSante \
  -configuration "${CONFIGURATION:-Debug}" \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/SuiviSante-cli" \
  -quiet
echo "BUILD OK: $HOME/Library/Developer/Xcode/DerivedData/SuiviSante-cli/Build/Products/${CONFIGURATION:-Debug}/SuiviSante.app"
