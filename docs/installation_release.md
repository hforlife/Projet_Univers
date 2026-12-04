
## Installer

| Système | Fichier | Installation |
|---|---|---|
| Windows 10/11 | `Projet_Univers-…-windows-setup.exe` | Double-cliquer. Si SmartScreen avertit : « Informations complémentaires » puis « Exécuter quand même » (installateur non signé). |
| macOS 12+ | `Projet_Univers-…-macos.dmg` | Ouvrir, glisser « Projet Univers » dans Applications. Premier lancement : clic droit sur l'appli, « Ouvrir » (appli non signée). |
| Ubuntu, Debian, Mint | `projet-univers_…_amd64.deb` | `sudo apt install ./projet-univers_*_amd64.deb` puis lancer « Projet Univers » depuis le menu. |
| Autres Linux | `Projet_Univers-…-x86_64.AppImage` | `chmod +x Projet_Univers-*.AppImage && ./Projet_Univers-*.AppImage` |
| Android 7+ | `Projet_Univers-…-android-arm64-v8a.apk` | Ouvrir l'APK sur le téléphone, autoriser l'installation depuis cette source. (`armeabi-v7a` : téléphones anciens ; `x86_64` : émulateurs.) |
| Play Store (distributeurs) | `Projet_Univers-…-android.aab` | Paquet à téléverser dans la console Google Play ; pas pour une installation directe. |

Vérifier un fichier : `sha256sum -c SHA256SUMS.txt --ignore-missing`.
