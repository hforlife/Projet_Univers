import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Ce que la frise écrit dans les fiches : un événement créé à une date,
/// une date déplacée. Toujours le fichier `.md` d'abord (écriture
/// atomique), l'index ensuite (voir [EntiteService]).
class FriseService {
  const new({required this.fiches, required this.calendriers});

  final EntiteService fiches;
  final CatalogueCalendriers calendriers;

  /// Date du jour absolu [jour] dans [c], à la [precision] voulue (ère
  /// choisie selon la date).
  static DateUnivers dateAu(
    int jour,
    Calendrier c, {
    PrecisionDate precision = PrecisionDate.jour,
  }) {
    final JourCalendrier j = c.depuisJours(jour);
    return DateUnivers(
      calendrier: c.code,
      ere: j.ere.code,
      annee: j.annee,
      mois: precision == PrecisionDate.jour || precision == PrecisionDate.mois
          ? j.mois
          : null,
      jour: precision == PrecisionDate.jour ? j.jour : null,
      precision: precision,
    );
  }

  /// [d] décalée de [jours] dans son propre calendrier et son ère, à la
  /// même précision ; `null` si la date est invalide.
  DateUnivers? decaler(DateUnivers d, int jours) {
    final Calendrier? c = calendriers.calendrier(d.calendrier);
    final IntervalleJours? i = calendriers.intervalle(d);
    if (c == null || i == null) return null;
    final Ere ere = c.ere(d.ere) ?? c.ereParDefaut;
    JourCalendrier j = c.depuisJours(i.debut + jours, ere: ere);
    // Une ère décroissante ne compte pas d'an 0 ni d'années négatives.
    if (ere.decroissante && j.annee < 1) j = c.depuisJours(i.debut + jours);
    final PrecisionDate p = d.precision;
    return DateUnivers(
      calendrier: d.calendrier,
      // L'ère reste implicite si elle l'était et n'a pas changé.
      ere: d.ere == null && j.ere == c.ereParDefaut ? null : j.ere.code,
      annee: j.annee,
      mois: p == PrecisionDate.jour || p == PrecisionDate.mois ? j.mois : null,
      jour: p == PrecisionDate.jour ? j.jour : null,
      precision: p,
    );
  }

  /// Champs datés que déplace un élément de la frise.
  static List<String> champsDe(ElementFrise e) =>
      e.champ == CatalogueCalendriers.champPeriode
      ? const <String>[
          CatalogueCalendriers.champDebut,
          CatalogueCalendriers.champFin,
        ]
      : <String>[e.champ];

  /// Avant / après d'un déplacement (pour la confirmation), sans rien
  /// écrire ; `null` si la date n'est pas lisible.
  (DateUnivers, DateUnivers)? apercu(ElementFrise e, int jours) {
    final DateUnivers? avant = DateUnivers.depuisYaml(
      e.champs[champsDe(e).first],
    );
    if (avant == null) return null;
    final DateUnivers? apres = decaler(avant, jours);
    return apres == null ? null : (avant, apres);
  }

  /// Déplace les dates de [e] de [jours] et enregistre la fiche.
  Future<Result<Entite>> deplacer(ElementFrise e, int jours) async {
    final Result<Entite> lue = await fiches.lire(e.chemin);
    if (lue case Echec<Entite>(:final Failure failure)) {
      return Echec<Entite>(failure);
    }
    Entite f = lue.valeurOuNull!;
    for (final String champ in champsDe(e)) {
      final DateUnivers? d = DateUnivers.depuisYaml(f.valeur(champ));
      if (d == null) continue;
      final DateUnivers? n = decaler(d, jours);
      if (n != null) f = f.avecValeur(champ, n.versYaml());
    }
    return await fiches.enregistrer(f);
  }

  /// Crée un événement [titre] à la [date].
  Future<Result<Entite>> creer(
    TypeFiche evenement,
    String titre,
    DateUnivers date,
  ) => fiches.creer(
    type: evenement,
    titre: titre,
    champs: <String, Object?>{CatalogueCalendriers.champDebut: date.versYaml()},
  );
}
