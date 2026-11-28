# Projet Univers (nom provisoire)

Atelier **gratuit, léger et 100 % local** pour construire des univers de
fiction : fiches guidées, rédaction, liens et graphe. Windows, Linux, macOS
et Android.

> Règle d'or : les fichiers `.md` (avec en-tête YAML) sont la source de vérité ;
> SQLite n'est qu'un index reconstructible.

## Prérequis

- Flutter **3.50** (stable), Dart 3.14
- Linux : `ninja-build libgtk-3-dev clang cmake pkg-config`
- macOS : Xcode ; Windows : Visual Studio 2022 (charge « Desktop C++ »)
- Android : SDK Android + Java 17

## Démarrer

```bash
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs --force-jit
flutter run -d macos        # ou linux, windows, ou un appareil Android
```

L'interface utilise `package:material_ui` (Material séparé du SDK depuis
Flutter 3.47) : ne pas importer `package:flutter/material.dart`.

`--force-jit` est nécessaire : le paquet `sqlite3` (utilisé par Drift) déclare
des *build hooks*, que la compilation AOT du script de build ne gère pas.

Pendant le développement, `dart run build_runner watch -d --force-jit`
régénère le code à chaque modification.

## Vérifier

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --exclude-tags mesure     # tests ordinaires
flutter test --tags mesure -j 1        # mesures de performance, seules
```

## Coffre de test et mesures

```bash
# Coffre de 2 000 fiches (reproductible) à ouvrir dans l'appli
dart run tool/generer_coffre.dart ~/CoffreTest 2000

# Mesures (recherche < 100 ms, graphe 2 000 nœuds ≥ 30 images/s…)
flutter test --tags mesure -j 1 -r expanded | grep MESURE

# Images par seconde RÉELLES du graphe (2 000 nœuds, GPU compris) :
# appli de bureau en mode profile, écran déverrouillé, autres applis calmes.
flutter drive -d linux --profile \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/graphe_images_test.dart
```

## Raccourcis

| Raccourci | Action |
|---|---|
| Ctrl+K (Cmd+K) | Palette de commandes : ouvrir, créer « X », actions |
| Ctrl+W | Fermer l'onglet de fiche actif |
| Échap | Quitter le mode concentration |
| `[[` dans l'éditeur | Autocomplétion des liens |

## Organisation

```
lib/
  app/                    widget racine (thème, langue, routeur)
  core/
    domain/               types partagés (TypeEntite)
    erreurs/              journal local des erreurs
    fichiers/             écriture atomique (temporaire puis renommage)
    l10n/                 fichiers ARB (fr = référence, en = à traduire)
    preferences/          accès aux préférences locales
    result/               Failure (scellée) et Result<T>
    routing/              routes go_router
    theme/                tokens de design, thèmes M3, couleurs par type
    widgets/              widgets génériques
  features/<feature>/{data,domain,application,presentation}
    coffres/              création, ouverture, index Drift, récents, ZIP
prototypes/               démos d'éditeur (voir DECISION_EDITEUR.md)
```

Le code généré (`*.g.dart`, `lib/core/l10n/generated/`) n'est pas versionné.

## Un coffre

Un coffre est un dossier ordinaire, lisible par Obsidian :

```
MonUnivers/
  .univers/config.json      nom, description, couverture, version du schéma
  .univers/index.sqlite     index Drift (reconstructible, jamais exporté)
  .univers/sauvegardes/
  Personnages/ Lieux/ Factions/ Evenements/ Pouvoirs/ Objets/ Especes/
  Notes/ Chapitres/ Medias/
```

- **Ordinateur** : le coffre est créé où l'on veut (par défaut
  `Documents/Projet Univers/`) ; « Ouvrir » accepte aussi un vault Obsidian,
  auquel seul `.univers/` est ajouté.
- **Android** : les coffres vivent dans le dossier de l'appli ; on les échange
  par ZIP (import depuis l'accueil, export depuis l'espace de travail, déposé
  dans `Android/data/<appli>/files/Exports/`).
- Un index illisible ou créé par une version plus récente est supprimé et
  recréé : les fichiers `.md` restent la source de vérité.
