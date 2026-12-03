import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';

/// Front-matter d'une fiche avant et après une modification groupée.
typedef ChangementFiche = ({
  String chemin,
  Map<String, Object?> avant,
  Map<String, Object?> apres,
});

/// Modification de plusieurs fiches à la fois (tableau des fiches) :
/// statut, affiliation, tags…, en TOUT OU RIEN.
///
/// Toutes les fiches sont lues et transformées en mémoire d'abord ; puis
/// écrites une à une. Si une écriture échoue, les fiches déjà écrites
/// reprennent leur front-matter d'origine.
class EditionGroupee {
  const new(this.service);

  final EntiteService service;

  /// Applique [transformation] aux fiches [chemins]. Renvoie les fiches
  /// réellement modifiées (celles que la transformation laisse
  /// identiques ne sont pas réécrites).
  Future<Result<List<ChangementFiche>>> modifier(
    Iterable<String> chemins,
    Entite Function(Entite fiche) transformation,
  ) async {
    final List<(Entite, Entite)> paires = <(Entite, Entite)>[];
    for (final String c in chemins) {
      final Result<Entite> lue = await service.lire(c);
      switch (lue) {
        case Succes<Entite>(:final Entite valeur):
          final Entite apres = transformation(valeur);
          if (apres != valeur) paires.add((valeur, apres));
        case Echec<Entite>(:final Failure failure):
          return Echec<List<ChangementFiche>>(failure);
      }
    }
    return await appliquer(<ChangementFiche>[
      for (final (Entite avant, Entite apres) in paires)
        (chemin: avant.chemin!, avant: avant.donnees, apres: apres.donnees),
    ]);
  }

  /// Écrit le front-matter `apres` de chaque changement (en gardant le
  /// texte actuel de la fiche), en tout ou rien.
  Future<Result<List<ChangementFiche>>> appliquer(
    List<ChangementFiche> changements, {
    bool inverse = false,
  }) async {
    final List<ChangementFiche> faits = <ChangementFiche>[];
    for (final ChangementFiche ch in changements) {
      final Result<Entite> r = await _ecrire(
        ch.chemin,
        inverse ? ch.avant : ch.apres,
      );
      if (r case Echec<Entite>(:final Failure failure)) {
        // Retour en arrière des fiches déjà écrites.
        for (final ChangementFiche f in faits.reversed) {
          await _ecrire(f.chemin, inverse ? f.apres : f.avant);
        }
        return Echec<List<ChangementFiche>>(failure);
      }
      faits.add(ch);
    }
    return Succes<List<ChangementFiche>>(faits);
  }

  Future<Result<Entite>> _ecrire(
    String chemin,
    Map<String, Object?> donnees,
  ) async {
    final Result<Entite> lue = await service.lire(chemin);
    return await lue.flatMapAsync(
      (Entite e) => service.enregistrer(e.avecDonnees(donnees)),
    );
  }

  /// Valeur d'un champ « choix » ([valeur] `null` : champ vidé).
  static Entite Function(Entite) champ(String cle, Object? valeur) =>
      (Entite e) => e.avecValeur(cle, valeur);

  /// Ajoute [lien] (`[[Nom]]`) à une liste de liens, sans doublon.
  static Entite Function(Entite) ajouterALaListe(String cle, String lien) =>
      (Entite e) {
        final List<String> actuels = switch (e.valeur(cle)) {
          final List<Object?> l => <String>[for (final Object? x in l) '$x'],
          final String s when s.trim().isNotEmpty => <String>[s],
          _ => <String>[],
        };
        if (actuels.any((String x) => x.toLowerCase() == lien.toLowerCase())) {
          return e;
        }
        return e.avecValeur(cle, <String>[...actuels, lien]);
      };

  /// Ajoute (ou retire) un tag.
  static Entite Function(Entite) tag(String tag, {bool retirer = false}) =>
      (Entite e) {
        final String t = tag.trim().replaceFirst('#', '');
        final List<String> tags = <String>[...e.tags];
        if (retirer) {
          tags.removeWhere((String x) => x.toLowerCase() == t.toLowerCase());
        } else if (!tags.any(
          (String x) => x.toLowerCase() == t.toLowerCase(),
        )) {
          tags.add(t);
        }
        return e.avecTags(tags);
      };
}
