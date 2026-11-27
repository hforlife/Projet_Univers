# Prototypes d'éditeur Markdown (lot 0)

Trois mini-applis indépendantes, hors de l'appli principale (leurs dépendances
ne la polluent pas, et l'analyse de l'appli les ignore).

| Dossier | Éditeur | Lancer |
|---|---|---|
| `editeur_appflowy/` | appflowy_editor (WYSIWYG à blocs) | `cd editeur_appflowy && flutter run -d macos` |
| `editeur_super/` | super_editor (WYSIWYG à nœuds) | `cd editeur_super && flutter run -d macos` |
| `editeur_re/` | re_editor + aperçu flutter_markdown_plus | `cd editeur_re && flutter run -d macos` |

Remplacer `macos` par `linux` ou `windows` selon la machine.

Chaque démo affiche la même fiche (`lib/exemple.dart`). Le bouton `</>` des
démos WYSIWYG montre le Markdown réellement produit. Dans `editeur_re`, tapez
`[[` pour voir l'autocomplétion ; cliquer un lien dans l'aperçu affiche sa cible.

Les mesures (`flutter test --reporter expanded | grep MESURE`) alimentent
[`../DECISION_EDITEUR.md`](../DECISION_EDITEUR.md).

Ajustements nécessaires avec Flutter 3.38 :
- `editeur_appflowy` : `dependency_overrides: image: 4.5.4` (conflit avec `archive`) ;
- `editeur_super` : épinglé sur `0.3.0-dev.39` + `super_editor_markdown`, car
  `0.3.0-dev.52` exige une version de Flutter plus récente que la stable.
