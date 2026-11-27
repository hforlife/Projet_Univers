---
type: decision
statut: proposée
date: 2026-11-27
lot: 0
---
# Décision : éditeur Markdown

## Contexte

Les fichiers `.md` (en-tête YAML + corps Markdown) sont la **source de vérité**
du coffre, et ils doivent rester compatibles avec Obsidian. L'éditeur doit donc :

1. **ne jamais altérer** un fichier qu'on ouvre puis enregistre sans le modifier ;
2. gérer les wikilinks `[[Nom]]`, `[[Nom|alias]]` et `[[Nom#Section]]`, avec
   l'autocomplétion dès `[[` (lot 3) ;
3. rester fluide sur un PC de 4 Go et sur un Android d'entrée de gamme ;
4. avoir une licence compatible avec un logiciel libre et gratuit.

Trois candidats ont été prototypés dans `prototypes/`. Chacun a une démo
(`lib/main.dart`) et des tests de mesure (`test/mesures_test.dart`) qui portent
sur la même fiche d'exemple et sur un document de 2 000 paragraphes.

## Résultats mesurés

Les mesures viennent de `flutter test` (macOS, mode JIT de débogage, sans
affichage réel). Les valeurs absolues ne représentent donc pas la production ;
seuls les **écarts relatifs** comptent.

| Critère | appflowy_editor 6.2.0 | super_editor 0.3.0-dev.39 | re_editor 0.10.0 + flutter_markdown_plus |
|---|---|---|---|
| Licence | **AGPL-3.0 ou MPL-2.0** (double licence) | MIT | MIT (+ BSD-3 pour l'aperçu) |
| Fiche complète (avec en-tête) inchangée après aller-retour | ❌ en-tête YAML détruit | ❌ en-tête YAML détruit | ✅ octet pour octet |
| Corps seul inchangé après aller-retour | ❌ lignes vides supprimées, `-`→`*`, `*x*`→`_x_`, tableaux compactés | ❌ listes réindentées (`  * `) | ✅ |
| Wikilinks conservés (texte) | 3/3, mais comme texte brut, sans notion de lien | 3/3, comme texte brut | 4/4 (en-tête compris) |
| Lecture de 2 000 paragraphes | 666 ms | 1 255 ms | **42 ms** |
| Écriture de 2 000 paragraphes | 29 ms | 42 ms | **5 ms** |
| Premier affichage de 2 000 paragraphes | 1 215 ms | 5 073 ms | **892 ms** |
| Autocomplétion `[[` | à développer (raccourcis de caractères + menu) | à développer (`PatternTagPlugin` limité à un caractère déclencheur, sans espaces) | ✅ **fonctionne dans le prototype** (`CodeAutocomplete`) |
| Compatibilité avec Flutter stable 3.38 | ⚠️ conflit de dépendance (`image`/`archive`) à forcer avec `dependency_overrides` | ⚠️ la dernière version (dev.52) **ne compile pas** (API de la branche master) ; dev.39 oblige à utiliser `super_editor_markdown`, **discontinué** | ✅ sans aucun ajustement |
| Maturité | stable, très utilisé (AppFlowy) | pré-version (`0.3.0-dev`) depuis longtemps | 0.x, maintenu par Reqable |
| Expérience d'écriture | WYSIWYG | WYSIWYG | texte brut coloré + aperçu en direct |

## Analyse

- **appflowy_editor** et **super_editor** convertissent le Markdown en arbre de
  blocs, puis le reconvertissent à l'écriture. Cette conversion **réécrit le
  fichier** (style des listes, emphase, lignes vides, tableaux). Elle casse donc
  la règle d'or : un coffre ouvert dans Obsidian puis dans Projet Univers
  changerait sans que l'auteur ait rien touché. On pourrait isoler l'en-tête,
  mais le corps resterait reformaté. Il faudrait des sérialiseurs sur mesure pour
  chaque type de bloc, et cela reviendrait à maintenir notre propre convertisseur.
- La licence **AGPL** d'appflowy_editor imposerait l'AGPL à toute l'appli. La
  branche MPL-2.0 est acceptable, mais la double licence demande de la vigilance.
- **super_editor** a la plus mauvaise performance mesurée, et sa version
  utilisable dépend d'un paquet discontinué.
- **re_editor** édite le texte du fichier tel quel : **aucune perte par
  construction**. C'est aussi, de loin, le plus rapide (lecture 15 à 30 fois
  plus rapide), et l'autocomplétion des wikilinks y est native. Il manque le
  WYSIWYG, compensé par l'aperçu en direct.

## Décision proposée

**Retenir `re_editor` + un aperçu en direct rendu par `flutter_markdown_plus`.**

- Ordinateur : éditeur et aperçu côte à côte (comme dans le prototype).
- Android : bascule édition / aperçu (un seul panneau).
- Dans l'aperçu, les wikilinks sont convertis en liens cliquables (voir
  `prototypes/editeur_re/lib/wikilinks.dart`) ; le fichier, lui, n'est jamais
  modifié.

## Travail restant pour le lot 3

1. Mode de coloration dédié aux wikilinks (un `Mode` re_highlight qui étend
   `langMarkdown`), avec un style distinct pour les liens cassés.
2. Remplacer la conversion par expression régulière de l'aperçu par une
   `InlineSyntax` du paquet `markdown` (liens cassés, `#Section`).
3. **À vérifier sur un vrai appareil Android** : saisie au clavier virtuel
   (IME, correction automatique), sélection tactile et défilement de re_editor.
   Si cette vérification échoue, la solution de repli est un `TextField`
   multiligne avec le même aperçu : il est aussi sans perte, mais moins rapide
   sur les longs textes.
4. Sauvegarde automatique 2 s après la dernière frappe (debounce sur le
   `CodeLineEditingController`).

## Reproduire les mesures

```bash
cd prototypes/editeur_re       && flutter test --reporter expanded | grep MESURE
cd prototypes/editeur_appflowy && flutter test --reporter expanded | grep MESURE
cd prototypes/editeur_super    && flutter test --reporter expanded | grep MESURE
```
