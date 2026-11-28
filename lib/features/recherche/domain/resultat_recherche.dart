import 'package:flutter/foundation.dart';

/// Marqueurs de surlignage insérés par SQLite dans les extraits.
abstract final class Surlignage {
  static const String debut = '\u0001';
  static const String fin = '\u0002';

  /// Découpe un texte marqué en morceaux (texte, surligné ?).
  static List<(String, bool)> morceaux(String texte) {
    final List<(String, bool)> resultat = <(String, bool)>[];
    final StringBuffer courant = StringBuffer();
    bool surligne = false;
    for (final int c in texte.runes) {
      final String ch = String.fromCharCode(c);
      if (ch == debut || ch == fin) {
        if (courant.isNotEmpty) resultat.add((courant.toString(), surligne));
        courant.clear();
        surligne = ch == debut;
      } else {
        courant.write(ch);
      }
    }
    if (courant.isNotEmpty) resultat.add((courant.toString(), surligne));
    return resultat;
  }

  /// Texte sans marqueurs.
  static String nettoyer(String texte) =>
      texte.replaceAll(debut, '').replaceAll(fin, '');
}

/// Une fiche trouvée par la recherche plein texte.
@immutable
class ResultatRecherche {
  const new({
    required this.id,
    required this.titre,
    required this.chemin,
    required this.type,
    required this.titreSurligne,
    required this.extrait,
    required this.score,
  });

  final String id;
  final String titre;
  final String chemin;
  final String type;

  /// Titre avec les termes trouvés entre [Surlignage.debut] et
  /// [Surlignage.fin].
  final String titreSurligne;

  /// Passage du texte (ou des champs) où les termes apparaissent, marqué
  /// de la même façon ; vide si seul le titre correspond.
  final String extrait;

  /// Score bm25 : plus il est PETIT, plus le résultat est pertinent.
  final double score;

  @override
  bool operator ==(Object other) =>
      other is ResultatRecherche &&
      other.id == id &&
      other.titreSurligne == titreSurligne &&
      other.extrait == extrait &&
      other.score == score;

  @override
  int get hashCode => Object.hash(id, titreSurligne, extrait, score);
}

/// Traduction d'une saisie libre en requête FTS5 sûre.
abstract final class RequeteFts {
  static final RegExp _mot = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  /// « Bataille kiri » → `"bataille"* "kiri"*` : chaque mot est un
  /// préfixe, tous doivent être présents. Les guillemets, astérisques et
  /// opérateurs saisis ne peuvent pas casser la requête : seuls les mots
  /// (lettres et chiffres) sont gardés. `null` si rien à chercher.
  static String? depuisSaisie(String saisie) {
    final List<String> mots = <String>[
      for (final RegExpMatch m in _mot.allMatches(saisie)) m.group(0)!,
    ];
    if (mots.isEmpty) return null;
    return mots.map((String m) => '"$m"*').join(' ');
  }
}
