import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';

/// Classement des suggestions de l'autocomplétion `[[`.
abstract final class SuggestionsLiens {
  static const int maximum = 8;

  /// Noms qui correspondent à [saisie], du plus pertinent au moins
  /// pertinent : nom exact, début du nom, début d'un mot, puis contenu ;
  /// à égalité, les titres avant les alias, puis le plus court.
  /// Un même nom n'apparaît qu'une fois.
  static List<NomFiche> classer(String saisie, List<NomFiche> noms) {
    final String s = Wikilien.normaliser(saisie);
    int? rang(NomFiche n) {
      final String nom = Wikilien.normaliser(n.nom);
      if (s.isEmpty) return 3;
      if (nom == s) return 0;
      if (nom.startsWith(s)) return 1;
      if (nom.split(RegExp(r'[\s\-_’]+')).any((String m) => m.startsWith(s))) {
        return 2;
      }
      if (nom.contains(s)) return 3;
      return null;
    }

    final List<(int, NomFiche)> retenus =
        <(int, NomFiche)>[
          for (final NomFiche n in noms)
            if (rang(n) case final int r) (r, n),
        ]..sort(((int, NomFiche) a, (int, NomFiche) b) {
          final int parRang = a.$1.compareTo(b.$1);
          if (parRang != 0) return parRang;
          if (a.$2.estAlias != b.$2.estAlias) return a.$2.estAlias ? 1 : -1;
          final int parLongueur = a.$2.nom.length.compareTo(b.$2.nom.length);
          if (parLongueur != 0) return parLongueur;
          return a.$2.nom.toLowerCase().compareTo(b.$2.nom.toLowerCase());
        });

    final Set<String> vus = <String>{};
    return <NomFiche>[
      for (final (int _, NomFiche n) in retenus)
        if (vus.add(Wikilien.normaliser(n.nom))) n,
    ].take(maximum).toList();
  }
}
