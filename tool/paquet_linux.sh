#!/usr/bin/env bash
# Construit le paquet Debian/Ubuntu/Mint de Projet Univers :
#
#   tool/paquet_linux.sh
#   sudo apt install ./build/paquets/projet-univers_<version>_amd64.deb
#
# L'appli est installée dans /opt/projet-univers, avec la commande
# « projet-univers », une entrée dans le menu des applications et son
# icône. Désinstaller : sudo apt remove projet-univers
set -euo pipefail

racine="$(cd "$(dirname "$0")/.." && pwd)"
cd "$racine"

version="$(grep '^version:' pubspec.yaml | sed 's/version: *//; s/+.*//')"
paquet="projet-univers"
sortie="build/paquets"
arbre="build/paquet-linux"

echo "▶ Build Linux (release) — version $version"
flutter build linux --release

echo "▶ Assemblage du paquet"
rm -rf "$arbre"
mkdir -p "$arbre/DEBIAN" "$arbre/opt/$paquet" "$arbre/usr/bin" \
  "$arbre/usr/share/applications"
cp -r build/linux/x64/release/bundle/. "$arbre/opt/$paquet/"
ln -s "/opt/$paquet/projet_univers" "$arbre/usr/bin/$paquet"
cp linux/paquet/projet-univers.desktop "$arbre/usr/share/applications/"
for t in 48 64 128 256 512; do
  d="$arbre/usr/share/icons/hicolor/${t}x${t}/apps"
  mkdir -p "$d"
  cp "linux/paquet/projet-univers-$t.png" "$d/$paquet.png"
done

taille="$(du -sk "$arbre" | cut -f1)"
cat > "$arbre/DEBIAN/control" <<CONTROLE
Package: $paquet
Version: $version
Section: editors
Priority: optional
Architecture: amd64
Installed-Size: $taille
Depends: libgtk-3-0 | libgtk-3-0t64, libc6
Maintainer: Projet Univers <contact@projet-univers.invalid>
Description: Atelier local pour construire des univers de fiction
 Fiches (personnages, lieux, factions…), liens entre fiches, graphe,
 toiles, calendriers et manuscrit. Tout est enregistré en Markdown
 dans un dossier de ton choix, compatible avec Obsidian.
CONTROLE

# Mise à jour du menu et des icônes après installation.
cat > "$arbre/DEBIAN/postinst" <<'POSTINST'
#!/bin/sh
set -e
command -v update-desktop-database >/dev/null && update-desktop-database -q /usr/share/applications || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t /usr/share/icons/hicolor || true
POSTINST
chmod 755 "$arbre/DEBIAN/postinst"

mkdir -p "$sortie"
fichier="$sortie/${paquet}_${version}_amd64.deb"
dpkg-deb --build --root-owner-group "$arbre" "$fichier" >/dev/null
echo "✔ $fichier"
