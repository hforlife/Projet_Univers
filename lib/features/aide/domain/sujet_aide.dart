import 'package:projet_univers/core/l10n/generated/app_localizations.dart';

/// Sujets du centre d'aide. Ceux qui ont une [bulle] l'affichent au
/// premier usage de l'outil correspondant.
enum SujetAide {
  fiches,
  fiche,
  liens,
  recherche,
  tags,
  graphe,
  toiles,
  cartes,
  editeurCarte,
  chronologie,
  manuscrit,
  annuler,
  modes,
  raccourcis;

  /// Titre du sujet.
  String titre(AppLocalizations l10n) => switch (this) {
    fiches => l10n.aideFichesTitre,
    fiche => l10n.aideFicheTitre,
    liens => l10n.aideLiensTitre,
    recherche => l10n.aideRechercheTitre,
    tags => l10n.aideTagsTitre,
    graphe => l10n.aideGrapheTitre,
    toiles => l10n.aideToilesTitre,
    cartes => l10n.aideCartesTitre,
    editeurCarte => l10n.aideEditeurCarteTitre,
    chronologie => l10n.aideChronologieTitre,
    manuscrit => l10n.aideManuscritTitre,
    annuler => l10n.aideAnnulerTitre,
    modes => l10n.aideModesTitre,
    raccourcis => l10n.aideRaccourcisTitre,
  };

  /// Explication complète.
  String texte(AppLocalizations l10n) => switch (this) {
    fiches => l10n.aideFichesTexte,
    fiche => l10n.aideFicheTexte,
    liens => l10n.aideLiensTexte,
    recherche => l10n.aideRechercheTexte,
    tags => l10n.aideTagsTexte,
    graphe => l10n.aideGrapheTexte,
    toiles => l10n.aideToilesTexte,
    cartes => l10n.aideCartesTexte,
    editeurCarte => l10n.aideEditeurCarteTexte,
    chronologie => l10n.aideChronologieTexte,
    manuscrit => l10n.aideManuscritTexte,
    annuler => l10n.aideAnnulerTexte,
    modes => l10n.aideModesTexte,
    raccourcis => l10n.aideRaccourcisTexte,
  };

  /// Phrase courte de la bulle de premier usage ; `null` : pas de bulle.
  String? bulle(AppLocalizations l10n) => switch (this) {
    fiches => l10n.aideFichesBulle,
    fiche => l10n.aideFicheBulle,
    recherche => l10n.aideRechercheBulle,
    tags => l10n.aideTagsBulle,
    graphe => l10n.aideGrapheBulle,
    toiles => l10n.aideToilesBulle,
    cartes => l10n.aideCartesBulle,
    editeurCarte => l10n.aideEditeurCarteBulle,
    chronologie => l10n.aideChronologieBulle,
    manuscrit => l10n.aideManuscritBulle,
    liens || annuler || modes || raccourcis => null,
  };

  /// Le sujet correspond-il à [requete] ? Sans casse ni accents ; chaque
  /// mot de la requête doit apparaître dans le titre ou le texte.
  bool correspond(AppLocalizations l10n, String requete) {
    final String cible = sansAccents('${titre(l10n)} ${texte(l10n)}');
    return sansAccents(requete)
        .split(RegExp(r'\s+'))
        .where((String m) => m.isNotEmpty)
        .every(cible.contains);
  }

  /// Minuscules sans accents (« Événement » → « evenement »).
  static String sansAccents(String s) {
    const String avec = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
    const String sans = 'aaaaaaceeeeiiiinooooouuuuyyoa';
    final StringBuffer b = StringBuffer();
    for (final int r in s.toLowerCase().runes) {
      final String c = String.fromCharCode(r);
      final int i = avec.indexOf(c);
      b.write(i < 0 ? c : sans[i]);
    }
    return b.toString();
  }
}
