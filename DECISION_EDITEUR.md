---
type: decision
statut: adoptée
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

## Mise en œuvre (lot 3)

| Point prévu | État |
|---|---|
| Coloration des wikilinks dans l'éditeur | ✅ `ColorationMarkdown` : mode `re_highlight` qui étend `langMarkdown` |
| Aperçu : `InlineSyntax` au lieu d'une expression régulière, liens cassés distincts | ✅ `SyntaxeWikilien` + `ConstructeurWikilien` (rouge, souligné en pointillés) ; les liens dans le code restent du texte |
| Sauvegarde automatique 2 s après la dernière frappe | ✅ dans l'écran de fiche (toute la fiche, pas seulement le texte) |
| Fins de ligne Windows conservées | ✅ `CodeLineOptions(lineBreak: crlf)` si la fiche en contient |
| **Vérification sur un vrai appareil Android** (clavier virtuel, sélection tactile, défilement) | ⏳ **à faire** : non vérifiable sans appareil. Repli prévu : `TextField` multiligne avec le même aperçu |

Points d'intégration à connaître :

- `re_editor` et `flutter_markdown_plus` utilisent encore l'ancien
  `package:flutter/material`. L'appli (passée à `package:material_ui` avec
  Flutter 3.47+) les accueille grâce à `MaterialUiCompatibilityBridge`
  (voir `ProjetUniversApp`), à retirer quand ces paquets auront migré.
- `re_editor` 0.10.0 ne libère pas un minuteur de 100 ms programmé au focus
  sur mobile : sans effet en version publiée (assertion de débogage
  seulement). L'écran de fiche déplace l'éditeur avec une `GlobalKey` au lieu
  de le recréer (concentration, changement de disposition), ce qui évite le
  cas et garde curseur et historique d'annulation.

## Reproduire les mesures

```bash
cd prototypes/editeur_re       && flutter test --reporter expanded | grep MESURE
cd prototypes/editeur_appflowy && flutter test --reporter expanded | grep MESURE
cd prototypes/editeur_super    && flutter test --reporter expanded | grep MESURE
```
