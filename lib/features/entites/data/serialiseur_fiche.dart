import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

/// Fichier `.md` ↔ [Entite], SANS PERTE.
///
/// ## Lecture
/// Le front-matter (entre deux lignes `---`) est lu en valeurs Dart
/// simples ; tout le reste est le corps, gardé octet pour octet.
///
/// ## Écriture
/// - fiche inchangée → le texte d'origine est renvoyé tel quel ;
/// - fiche modifiée → le front-matter d'origine est ÉDITÉ (yaml_edit) :
///   seules les clés modifiées sont réécrites, les commentaires, l'ordre
///   et le style des autres clés sont conservés ;
/// - fiche neuve → front-matter généré, clés dans un ordre stable.
///
/// Le BOM et les fins de ligne Windows (`\r\n`) sont respectés.
abstract final class SerialiseurFiche {
  static const String _bom = '﻿';

  /// Début du front-matter, puis contenu jusqu'à la ligne de fermeture
  /// (`---`, ou `...` autorisé par YAML).
  static final RegExp _frontMatter = RegExp(
    r'^---[ \t]*\r?\n([\s\S]*?)^(?:---|\.\.\.)[ \t]*(?:\r?\n|$)',
    multiLine: true,
  );

  /// Lit le texte d'un fichier. [chemin] (relatif au coffre) sert au
  /// titre par défaut et aux messages d'erreur.
  static Result<Entite> lire(String texte, {required String chemin}) {
    final String sansBom = texte.startsWith(_bom) ? texte.substring(1) : texte;
    final Match? m = _frontMatter.matchAsPrefix(sansBom);
    if (m == null) {
      // Pas de front-matter : simple note Markdown (Obsidian).
      return Succes<Entite>(
        Entite(
          donnees: const <String, Object?>{},
          corps: sansBom,
          chemin: chemin,
          source: SourceFiche(
            texte: texte,
            donnees: const <String, Object?>{},
            corps: sansBom,
          ),
        ),
      );
    }

    final String yamlBrut = m.group(1)!;
    final Object? lu;
    try {
      lu = loadYaml(yamlBrut, sourceUrl: Uri.file(chemin));
    } on YamlException catch (erreur, pile) {
      return Echec<Entite>(
        EchecFormat(
          message: 'En-tête YAML invalide : ${erreur.message}',
          source: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    if (lu != null && lu is! YamlMap) {
      return Echec<Entite>(
        EchecFormat(
          message: 'L’en-tête YAML doit être une table de clés.',
          source: chemin,
        ),
      );
    }

    final Map<String, Object?> donnees = lu == null
        ? const <String, Object?>{}
        : _versDart(lu)! as Map<String, Object?>;
    final String corps = sansBom.substring(m.end);
    return Succes<Entite>(
      Entite(
        donnees: donnees,
        corps: corps,
        chemin: chemin,
        source: SourceFiche(
          texte: texte,
          frontMatter: yamlBrut,
          donnees: donnees,
          corps: corps,
        ),
      ),
    );
  }

  /// Texte du fichier pour [entite].
  static String ecrire(Entite entite) {
    final SourceFiche? source = entite.source;
    if (source != null && !entite.estModifiee) return source.texte;

    final bool bom = source?.texte.startsWith(_bom) ?? false;
    final bool windows = source?.texte.contains('\r\n') ?? false;
    final String fin = windows ? '\r\n' : '\n';

    final String? yaml = _frontMatterPour(entite, source);
    final String corps = entite.corps;
    final StringBuffer sortie = StringBuffer();
    if (bom) sortie.write(_bom);
    if (yaml != null) {
      sortie
        ..write('---$fin')
        ..write(_finsDeLigne(yaml.trimRight(), fin))
        ..write('$fin---$fin');
    }
    sortie.write(corps);
    return sortie.toString();
  }

  /// Front-matter à écrire, ou `null` s'il n'y en a pas.
  static String? _frontMatterPour(Entite entite, SourceFiche? source) {
    final Map<String, Object?> donnees = entite.donnees;
    final String? brut = source?.frontMatter;
    final Map<String, Object?> origine =
        source?.donnees ?? const <String, Object?>{};

    // Rien à éditer : on garde le front-matter d'origine (même vide ou
    // fait de commentaires), ou on n'en met pas.
    if (Entite.valeursEgales(origine, donnees)) {
      return brut;
    }
    if (donnees.isEmpty) return null;

    // Édition du front-matter existant : modifications minimales.
    if (brut != null && origine.isNotEmpty) {
      final YamlEditor editeur = YamlEditor(brut);
      for (final MapEntry<String, Object?> e in donnees.entries) {
        if (!origine.containsKey(e.key)) {
          editeur.update(<Object?>[e.key], e.value);
        } else {
          _editer(editeur, <Object?>[e.key], origine[e.key], e.value);
        }
      }
      for (final String cle in origine.keys) {
        if (!donnees.containsKey(cle)) editeur.remove(<Object?>[cle]);
      }
      return editeur.toString();
    }

    // Front-matter neuf (ou vide à l'origine) : ordre stable.
    final YamlEditor editeur = YamlEditor('')
      ..update(<Object?>[], source == null ? _ordonner(donnees) : donnees);
    return editeur.toString();
  }

  /// Édite au plus près : dans une table ou une liste de même longueur,
  /// seules les feuilles modifiées sont réécrites. Une relation écrite
  /// `{ type: allie_de, cible: "[[A]]" }` garde ainsi sa forme sur une
  /// ligne quand seule sa cible change.
  static void _editer(
    YamlEditor editeur,
    List<Object?> chemin,
    Object? ancien,
    Object? nouveau,
  ) {
    if (Entite.valeursEgales(ancien, nouveau)) return;
    switch ((ancien, nouveau)) {
      case (final Map<String, Object?> a, final Map<String, Object?> n)
          when a.keys.every(n.containsKey):
        for (final MapEntry<String, Object?> e in n.entries) {
          if (a.containsKey(e.key)) {
            _editer(editeur, <Object?>[...chemin, e.key], a[e.key], e.value);
          } else {
            editeur.update(<Object?>[...chemin, e.key], e.value);
          }
        }
      case (final List<Object?> a, final List<Object?> n)
          when a.length == n.length:
        for (int i = 0; i < n.length; i++) {
          _editer(editeur, <Object?>[...chemin, i], a[i], n[i]);
        }
      default:
        editeur.update(chemin, nouveau);
    }
  }

  /// Ordre d'une fiche neuve : id, type, titre, alias, champs, puis
  /// image, galerie, tags.
  static Map<String, Object?> _ordonner(Map<String, Object?> donnees) =>
      <String, Object?>{
        for (final String c in ClesFiche.premieres)
          if (donnees.containsKey(c)) c: donnees[c],
        for (final MapEntry<String, Object?> e in donnees.entries)
          if (!ClesFiche.premieres.contains(e.key) &&
              !ClesFiche.finales.contains(e.key))
            e.key: e.value,
        for (final String c in ClesFiche.finales)
          if (donnees.containsKey(c)) c: donnees[c],
      };

  static String _finsDeLigne(String texte, String fin) => fin == '\n'
      ? texte
      : texte.replaceAll('\r\n', '\n').replaceAll('\n', fin);

  /// YamlMap / YamlList → Map / List Dart (clés en texte).
  static Object? _versDart(Object? valeur) => switch (valeur) {
    final YamlMap m => <String, Object?>{
      for (final MapEntry<Object?, Object?> e in m.entries)
        '${e.key}': _versDart(e.value),
    },
    final YamlList l => <Object?>[for (final Object? e in l) _versDart(e)],
    _ => valeur,
  };
}
