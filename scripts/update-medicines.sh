#!/bin/zsh
# Télécharge la base officielle des médicaments belges (SAM v2, AFMPS / INAMI, données ouvertes)
# et régénère la liste intégrée à l'app : SuiviSante/Resources/medicaments-be.lzfse
set -euo pipefail
cd "$(dirname "$0")/.."
BASE=https://www.vas.ehealth.fgov.be/websamcivics/samcivics/download
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

VERSION=$(curl -fsS "$BASE/samv2-full-getLastVersion?xsd=6" | tr -d '"[:space:]')
echo "Base SAM version $VERSION : téléchargement (environ 120 Mo)…"
curl -fS --progress-bar -o "$WORK/sam.zip" "$BASE/samv2-download?type=FULL&xsd=6&version=$VERSION"

swiftc -O -o "$WORK/medicines" scripts/medicines/main.swift \
  SuiviSante/Logic/MedicineCatalog.swift SuiviSante/Logic/TextNormalizer.swift
"$WORK/medicines" "$WORK/sam.zip" "$VERSION" SuiviSante/Resources/medicaments-be.lzfse
