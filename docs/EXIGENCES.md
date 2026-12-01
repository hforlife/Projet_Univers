# Exigences non fonctionnelles — vérification (v2.0.0)

Mesures du 2026-12-01. Poste Linux : Ubuntu, 8 Go de RAM, x86_64.
Coffre de test : `dart run tool/generer_coffre.dart <dossier> 2000`
(2 000 fiches, ~6 000 liens).

| Exigence | Cible | Mesure | Comment | État |
|---|---|---|---|---|
| Démarrage à froid, ordinateur | < 2 s | 0,76 s jusqu'à la première image affichée | `flutter run --profile --trace-startup -d linux` (`build/start_up_info.json`) | ✅ |
| Démarrage, Android | < 3 s | non chronométré sur téléphone | l'appli démarre et parcourt tous les écrans sur émulateur Android 14 en CI (`lancement-android`) | ⚠️ à chronométrer sur appareil |
| Mémoire, 2 000 fiches | < 250 Mo | 140 à 160 Mo de mémoire propre ; 290 Mo de RSS total, dont ~112 Mo de bibliothèques système partagées (GTK, pilote graphique) | `integration_test/mesures_test.dart` en mode profile : ouverture, puis chaque section (fiches, graphe, toiles, chronologie, manuscrit) | ✅ (mémoire propre) |
| Ouverture d'un coffre de 2 000 fiches | — | 5,6 s la première fois (indexation) ; 1,2 s ensuite | même test | ℹ️ |
| Taille, ordinateur | < 40 Mo | Linux : 38 Mo (dossier installé) | `du -sh build/linux/x64/release/bundle` ; Windows et macOS : étape « Tailles » de la CI | ✅ Linux |
| Taille, APK | < 30 Mo | arm64-v8a : 29,0 Mo ; armeabi-v7a : 28,3 Mo ; x86_64 (émulateurs) : 30,4 Mo | `flutter build apk --release --split-per-abi` | ✅ téléphones |
| Contrastes | WCAG AA | texte ≥ 4,5:1, icônes de type ≥ 3:1, thèmes clair et sombre | `test/core/contrastes_test.dart` | ✅ |
| Taille du texte réglable | oui | 90, 100, 115, 130 %, en plus du réglage du système | Paramètres ; `test/features/parametres/taille_texte_test.dart` | ✅ |
| Clavier | utilisable sans souris | Ctrl+K, Ctrl+W, Échap, Tab ; raccourcis des toiles | voir GUIDE.md § 6 | ✅ |
| Coffre d'exemple original | ~15 fiches liées, inspiration ouest-africaine | « Les Terres de Kalaba » : 41 fiches, 2 toiles, calendrier des griots, 0 lien cassé | `test/features/coffres/coffre_exemple_test.dart`, étape du test de démarrage | ✅ |
| Installateurs en CI | EXE/MSIX, AppImage, DMG, APK | `.exe` (Inno Setup), `.dmg`, `.deb`, AppImage, APK par architecture | `.github/workflows/ci.yml`, jobs `build` et `publication` | ✅ |
| Documentation en français | README, GUIDE | README.md, GUIDE.md, CHANGELOG.md, ce tableau | — | ✅ |
| Graphe, 2 000 nœuds | ≥ 30 images/s | ~129 images/s (médiane 7,7 ms) | `test/features/graphe/graphe_benchmark_test.dart` | ✅ |
| Chronologie | fluide | ≤ 4,1 ms par image | `test/features/chronologie/frise_benchmark_test.dart` | ✅ |

## Refaire les mesures

```bash
# Démarrage
flutter run --profile --trace-startup -d linux && cat build/start_up_info.json

# Mémoire et ouverture (coffre de 2 000 fiches)
dart run tool/generer_coffre.dart /tmp/c2000 2000
flutter drive --profile --driver=test_driver/integration_test.dart \
  --target=integration_test/mesures_test.dart \
  --dart-define=COFFRE=/tmp/c2000 -d linux | grep MESURE

# Tailles
flutter build linux --release && du -sh build/linux/x64/release/bundle
flutter build apk --release --split-per-abi
```
