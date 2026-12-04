#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild test \
  -project SuiviSante.xcodeproj \
  -scheme SuiviSante \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/SuiviSante-cli" \
  -quiet "$@"
echo "TESTS OK"
