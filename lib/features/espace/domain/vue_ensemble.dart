import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Une fiche avec ce qu'il faut pour sa carte : ses champs, son nombre
/// de liens (dans les deux sens) et la taille de son texte.
@immutable
class FicheDetaillee {
  const new({
    required this.resume,
    this.champs = const <String, Object?>{},
    this.liens = 0,
    this.taille = 0,
  });

  final ResumeFiche resume;

  /// Front-matter sans `id`, `type`, `titre`.
  final Map<String, Object?> champs;

  /// Liens et relations, sortants (résolus) et entrants.
  final int liens;

  /// Nombre de caractères du texte.
  final int taille;

  String get id => resume.id;
  String get titre => resume.titre;
  String get chemin => resume.chemin;
}

/// Ce qui mérite l'attention de l'auteur.
typedef SanteUnivers = ({
  List<FicheDetaillee> orphelines,
  int liensCasses,
  List<FicheDetaillee> sansObjectif,
  List<FicheDetaillee> aCompleter,
});

/// Calculs de la vue d'ensemble des fiches (sans interface).
abstract final class VueEnsemble {
  /// Texte assez long pour compter comme écrit.
  static const int texteMinimal = 40;

  /// Une fiche est « à compléter » sous ce taux.
  static const double seuilACompleter = 0.25;

  /// Champ dont l'absence est signalée pour un personnage.
  static const String champObjectif = 'objectif';

  static bool _rempli(Object? v) => switch (v) {
    null => false,
    final String s => s.trim().isNotEmpty,
    final List<Object?> l => l.isNotEmpty,
    final Map<Object?, Object?> m => m.isNotEmpty,
    _ => true,
  };

  /// Part des champs du type remplis, le texte comptant pour deux
  /// champs (entre 0 et 1).
  static double completude(FicheDetaillee f, TypeFiche t) {
    final List<DefinitionChamp> champs = t.champs;
    final int remplis = champs
        .where((DefinitionChamp c) => _rempli(f.champs[c.cle]))
        .length;
    final int texte = f.taille >= texteMinimal ? 2 : 0;
    return (remplis + texte) / (champs.length + 2);
  }

  /// Les [n] premiers champs remplis du type, dans l'ordre du schéma (ce
  /// que la carte montre).
  static List<DefinitionChamp> champsAffiches(
    FicheDetaillee f,
    TypeFiche t, {
    int n = 2,
    Set<String> exclus = const <String>{},
  }) => <DefinitionChamp>[
    for (final DefinitionChamp c in t.champs)
      if (c.type != TypeChamp.texteLong &&
          !exclus.contains(c.cle) &&
          _rempli(f.champs[c.cle]))
        c,
  ].take(n).toList();

  static SanteUnivers sante(
    List<FicheDetaillee> fiches,
    TypeFiche Function(FicheDetaillee f) typeDe, {
    int liensCasses = 0,
  }) => (
    orphelines: <FicheDetaillee>[
      for (final FicheDetaillee f in fiches)
        if (f.liens == 0) f,
    ],
    liensCasses: liensCasses,
    sansObjectif: <FicheDetaillee>[
      for (final FicheDetaillee f in fiches)
        if (typeDe(f).champ(champObjectif) != null &&
            !_rempli(f.champs[champObjectif]))
          f,
    ],
    aCompleter: <FicheDetaillee>[
      for (final FicheDetaillee f in fiches)
        if (completude(f, typeDe(f)) < seuilACompleter) f,
    ],
  );
}
