# Projet Univers (nom provisoire)

Atelier **gratuit, léger et 100 % local** pour construire des univers de
fiction : fiches guidées, rédaction, liens, graphe, toiles, calendriers
inventés et chronologie. Windows, Linux, macOS et Android.

- **Installer** : page [Releases](../../releases) (`.exe`, `.dmg`, `.deb`,
  AppImage, APK), voir [docs/installation_release.md](docs/installation_release.md).
- **Utiliser** : [GUIDE.md](GUIDE.md). Pour découvrir, « Découvrir
  l'univers d'exemple » à l'accueil.
- **Nouveautés** : [CHANGELOG.md](CHANGELOG.md).
- **Exigences vérifiées** (démarrage, mémoire, tailles, accessibilité) :
  [docs/EXIGENCES.md](docs/EXIGENCES.md).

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

# Coffres de démonstration (One Piece, Marvel, DC, univers Ankama,
# Naruto : ~380 fiches liées, relations, chapitres) dans
# ~/Documents/Projet Univers/ (« Démo - … », remplacés à chaque fois)
dart run tool/generer_coffres_demo.dart

# Mesures (recherche < 100 ms, graphe 2 000 nœuds ≥ 30 images/s…)
flutter test --tags mesure -j 1 -r expanded | grep MESURE

# Images par seconde RÉELLES de l'éditeur de toile (1 000 éléments) :
flutter drive -d linux --profile --driver=test_driver/integration_test.dart \
  --target=integration_test/toile_images_test.dart

# Images par seconde RÉELLES du graphe (2 000 nœuds, GPU compris) :
# appli de bureau en mode profile, écran déverrouillé, autres applis calmes.
flutter drive -d linux --profile \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/graphe_images_test.dart
```

## Installateurs

```bash
tool/paquet_linux.sh                       # .deb  (build/paquets/)
tool/appimage_linux.sh                     # AppImage (télécharge appimagetool)
flutter build apk --release --split-per-abi
iscc /DVersion=2.0.0 windows\installateur.iss   # Windows, Inno Setup 6
tool/coffre_exemple.sh                     # régénère le coffre d'exemple livré
```

En CI, chaque poussée construit tous les installateurs ; une étiquette
`v*` publie la version (job `publication`, notes tirées du CHANGELOG).

## Raccourcis

| Raccourci | Action |
|---|---|
| Ctrl+K (Cmd+K) | Palette de commandes : ouvrir, créer « X », actions |
| Ctrl+W | Fermer l'onglet de fiche actif |
| Échap | Quitter le mode concentration |
| `[[` dans l'éditeur | Autocomplétion des liens |

**Toiles (tableau blanc)**

| Geste ou raccourci | Action |
|---|---|
| Glisser une carte | La déplacer (avec la sélection ; un groupe emmène son contenu) |
| Glisser le fond (souris) | Sélection au lasso (Maj : ajouter) |
| Glisser le fond (doigt), bouton du milieu, Espace + glisser | Déplacer la vue |
| Molette / Ctrl + molette, pincer | Déplacer / zoomer (10 % à 400 %) |
| Coin bas-droit d'une carte sélectionnée | Redimensionner |
| Double-clic sur le fond / sur une carte de fiche | Nouvelle carte texte / ouvrir la fiche |
| Clic droit, appui long | Menu (coller, copier, dupliquer, supprimer…) |
| Suppr, Ctrl+Z, Ctrl+Y, Ctrl+C/X/V/D/A, flèches | Supprimer, annuler, rétablir, presse-papiers, dupliquer, tout sélectionner, décaler |
| Ctrl+0, Ctrl+=, Ctrl+- | Tout voir, zoomer, dézoomer |

Le presse-papiers contient un fragment JSON Canvas : on peut coller d'une
toile à l'autre. Enregistrement automatique 2 s après la dernière
modification.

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
    coffres/              création, ouverture, index Drift, récents, ZIP,
                          surveillance des fichiers
    entites/              fiches, types, éditeur, liens, renommage
    espace/ recherche/ tags/ graphe/
    import/               import et adoption des notes Obsidian
    export/               export PDF d'une fiche
    sauvegardes/          sauvegardes horodatées et restauration
prototypes/               démos d'éditeur (voir DECISION_EDITEUR.md)
test/fixtures/coffre_obsidian/   coffre Obsidian de démonstration (lot 6)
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

## Obsidian, export et sauvegardes

- **Importer un coffre Obsidian** (accueil, ordinateur) : le dossier est
  COPIÉ dans le dossier des coffres, l'original n'est jamais modifié
  (`.trash/` et `.git/` exceptés, `.obsidian/` gardé). Chaque note reçoit un
  `id:` (ULID) et, s'il manque, un `type:` déduit du dossier (même en anglais
  ou en profondeur : `Characters/`, `Monde/Lieux/`), des tags, sinon
  « note ». Rien d'autre ne change : corps, liens, commentaires YAML, BOM,
  fins de ligne. Les liens se résolvent comme dans Obsidian : nom de
  fichier, chemin (`[[Lieux/Niani]]`), `.md` facultatif, casse ignorée ;
  les pièces jointes (`![[carte.png]]`) ne sont pas des liens entre fiches.
  Sur Android, un coffre Obsidian zippé est adopté de la même façon.
- **Ouvrir un vault Obsidian tel quel** : ses notes sans `id:` sont
  signalées dans l'explorateur, avec un bouton « Intégrer ».
- **Modifications hors de l'appli** (Obsidian, éditeur, synchronisation) :
  surveillées tant que le coffre est ouvert ; les notes touchées sont
  réindexées (empreinte `hash_contenu`). Une fiche ouverte se recharge, ou
  un bandeau propose de choisir si elle avait des frappes en attente.
  Palette : « Reconstruire l'index » pour une réindexation complète.
- **Export** : ZIP du coffre (sans index ni sauvegardes) ; PDF d'une fiche
  (menu de la fiche) avec champs, relations, tags, images et Markdown, en
  Noto Sans (lettres ouest-africaines comprises, licence OFL dans
  `assets/polices/`).
- **Sauvegardes** : ZIP horodatés dans `.univers/sauvegardes/`, faits
  automatiquement toutes les 10 minutes si le coffre a changé ; les 10
  dernières sont gardées. L'écran « Sauvegardes » (icône horloge) permet
  d'en faire une tout de suite ou de restaurer : l'état actuel est d'abord
  sauvegardé, la restauration se défait donc en restaurant cette
  sauvegarde.
