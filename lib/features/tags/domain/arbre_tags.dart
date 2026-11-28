import 'package:flutter/foundation.dart';

/// Un nœud de l'arbre des tags hiérarchiques (`arc/guerre/kirina`).
@immutable
class NoeudTag {
  const new({
    required this.nom,
    required this.chemin,
    required this.direct,
    required this.total,
    required this.enfants,
  });

  /// Dernier segment (`kirina`).
  final String nom;

  /// Chemin complet (`arc/guerre/kirina`).
  final String chemin;

  /// Fiches qui portent EXACTEMENT ce tag.
  final int direct;

  /// Fiches qui portent ce tag ou un de ses sous-tags (sans doublon).
  final int total;

  final List<NoeudTag> enfants;
}

/// Construction de l'arbre des tags.
abstract final class ArbreTags {
  /// [ficheParTag] : pour chaque tag, l'ensemble des fiches qui le
  /// portent. Un tag intermédiaire absent (`arc` quand seul `arc/guerre`
  /// existe) est créé, avec `direct = 0`. Tri alphabétique à chaque niveau.
  static List<NoeudTag> construire(Map<String, Set<String>> ficheParTag) {
    final Map<String, Set<String>> directes = <String, Set<String>>{};
    final Map<String, Set<String>> totales = <String, Set<String>>{};
    for (final MapEntry<String, Set<String>> e in ficheParTag.entries) {
      final List<String> segments = e.key
          .split('/')
          .where((String s) => s.isNotEmpty)
          .toList();
      if (segments.isEmpty) continue;
      final String complet = segments.join('/');
      (directes[complet] ??= <String>{}).addAll(e.value);
      for (int i = 1; i <= segments.length; i++) {
        (totales[segments.take(i).join('/')] ??= <String>{}).addAll(e.value);
      }
    }

    List<NoeudTag> niveau(String parent) {
      final int profondeur = parent.isEmpty ? 1 : parent.split('/').length + 1;
      final List<String> cles =
          totales.keys
              .where(
                (String c) =>
                    c.split('/').length == profondeur &&
                    (parent.isEmpty || c.startsWith('$parent/')),
              )
              .toList()
            ..sort(
              (String a, String b) =>
                  a.toLowerCase().compareTo(b.toLowerCase()),
            );
      return <NoeudTag>[
        for (final String c in cles)
          NoeudTag(
            nom: c.split('/').last,
            chemin: c,
            direct: directes[c]?.length ?? 0,
            total: totales[c]!.length,
            enfants: niveau(c),
          ),
      ];
    }

    return niveau('');
  }

  /// Vrai si [tag] est [filtre] ou un de ses sous-tags.
  static bool correspond(String tag, String filtre) =>
      tag == filtre || tag.startsWith('$filtre/');
}
