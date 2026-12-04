#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
osascript -e 'quit app "SuiviSante"' 2>/dev/null || true
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/SuiviSante-cli/Build/Products/Release/SuiviSante.app"
rm -rf "/Applications/SuiviSante.app"
cp -R "$APP" "/Applications/"
touch "/Applications/SuiviSante.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/SuiviSante.app" || true
echo "Installé : /Applications/SuiviSante.app"
