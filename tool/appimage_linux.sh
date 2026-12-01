#!/usr/bin/env bash
# Construit l'AppImage de Projet Univers (toutes distributions), en CI :
#
#   tool/appimage_linux.sh     (après « flutter build linux --release »)
#
# Puis, chez l'utilisateur :
#   chmod +x Projet_Univers-<version>-x86_64.AppImage
#   ./Projet_Univers-<version>-x86_64.AppImage
#
# appimagetool est téléchargé dans build/ s'il manque.
set -euo pipefail

racine="$(cd "$(dirname "$0")/.." && pwd)"
cd "$racine"

version="$(grep '^version:' pubspec.yaml | sed 's/version: *//; s/+.*//')"
bundle="build/linux/x64/release/bundle"
appdir="build/AppDir"
sortie="build/paquets"
outil="build/appimagetool-x86_64.AppImage"

[ -x "$bundle/projet_univers" ] || flutter build linux --release

rm -rf "$appdir"
mkdir -p "$appdir/usr/bin" "$sortie"
cp -r "$bundle/." "$appdir/usr/bin/"
cp linux/paquet/projet-univers-256.png "$appdir/projet-univers.png"
sed 's/^Exec=.*/Exec=projet_univers/' linux/paquet/projet-univers.desktop \
  > "$appdir/projet-univers.desktop"
cat > "$appdir/AppRun" <<'APPRUN'
#!/bin/sh
ici="$(dirname "$(readlink -f "$0")")"
exec "$ici/usr/bin/projet_univers" "$@"
APPRUN
chmod +x "$appdir/AppRun"

if [ ! -x "$outil" ]; then
  curl -fsSL -o "$outil" \
    https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
  chmod +x "$outil"
fi
fichier="$sortie/Projet_Univers-$version-x86_64.AppImage"
# Sans FUSE (CI, conteneurs) : l'outil s'extrait puis s'exécute.
APPIMAGE_EXTRACT_AND_RUN=1 ARCH=x86_64 "$outil" --no-appstream "$appdir" "$fichier"
echo "✓ $fichier ($(du -h "$fichier" | cut -f1))"
