#!/usr/bin/env bash
# Construit le coffre d'exemple livré avec l'appli (« Les Terres de
# Kalaba », univers original d'inspiration ouest-africaine) :
#   assets/exemples/terres-de-kalaba.zip
# à partir de tool/coffres_demo/kalaba.txt, avec deux cartes dessinées
# (le monde et le pays de Djéliba, tool/cartes_exemple_test.dart).
#
#   bash tool/coffre_exemple.sh
set -euo pipefail
cd "$(dirname "$0")/.."

nom="Les Terres de Kalaba"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

dart run tool/generer_coffres_demo.dart "$tmp/demo" >/dev/null
mv "$tmp/demo/Démo - $nom" "$tmp/$nom"
sed -i "s/\"nom\": \"Démo - $nom\"/\"nom\": \"$nom\"/" "$tmp/$nom/.univers/config.json"
rm -rf "$tmp/$nom/.univers/sauvegardes"
flutter test tool/cartes_exemple_test.dart --dart-define=COFFRE="$tmp/$nom" >/dev/null

mkdir -p assets/exemples
sortie="$PWD/assets/exemples/terres-de-kalaba.zip"
rm -f "$sortie"
# Dates fixes : archive reproductible.
find "$tmp/$nom" -exec touch -d '2026-11-28 12:00:00' {} +
(cd "$tmp" && TZ=UTC zip -qrX "$sortie" "$nom")
echo "$sortie ($(du -h "$sortie" | cut -f1))"
