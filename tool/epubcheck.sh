#!/usr/bin/env bash
# Télécharge EPUBCheck (W3C, licence BSD) dans build/outils/ pour les tests
# de l'export EPUB, puis vérifie un fichier si on en donne un :
#
#   tool/epubcheck.sh                  # installe seulement
#   tool/epubcheck.sh livre.epub       # installe si besoin, puis vérifie
#
# Il faut Java (11 ou plus). Le test test/features/manuscrit/
# export_epub_test.dart utilise ce jar s'il est présent.
set -euo pipefail

VERSION="5.4.0"
RACINE="$(cd "$(dirname "$0")/.." && pwd)"
DOSSIER="$RACINE/build/outils"
JAR="$DOSSIER/epubcheck-$VERSION/epubcheck.jar"

if [ ! -f "$JAR" ]; then
  mkdir -p "$DOSSIER"
  ARCHIVE="$DOSSIER/epubcheck-$VERSION.zip"
  curl -fsSL -o "$ARCHIVE" \
    "https://github.com/w3c/epubcheck/releases/download/v$VERSION/epubcheck-$VERSION.zip"
  unzip -q -o "$ARCHIVE" -d "$DOSSIER"
  rm -f "$ARCHIVE"
fi

if [ $# -gt 0 ]; then
  exec java -jar "$JAR" "$@"
fi
echo "$JAR"
