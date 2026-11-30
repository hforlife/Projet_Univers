import 'dart:isolate';

import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/modeles_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Toiles générées à partir des fiches (relations) ou d'un modèle.
///
/// Les données sont lues dans l'index, le calcul (sous-graphe et
/// disposition) se fait dans un isolate : l'interface ne gèle pas.
class GenerateurToiles {
  const new(this.toiles, {this.dansIsolate = true});

  final ToilesService toiles;
  final bool dansIsolate;

  /// Toile générée (ou rafraîchie depuis [existante]).
  Future<Result<Toile>> calculer(
    ParametresGeneration parametres, {
    Map<String, String> libelles = const <String, String>{},
    Toile? existante,
  }) => Result.capturer<Toile>(
    () async {
      final List<DonneesCarteFiche> liste = await toiles.indexeur
          .donneesFiches()
          .first;
      final Map<String, DonneesCarteFiche> fiches = <String, DonneesCarteFiche>{
        for (final DonneesCarteFiche f in liste) f.id: f,
      };
      final List<RelationEntreFiches> relations = await toiles.indexeur
          .relationsResolues();
      Toile calcul() => GenerationToile.generer(
        parametres: parametres,
        fiches: fiches,
        relations: relations,
        libelles: libelles,
        existante: existante,
      );
      return dansIsolate ? await Isolate.run(calcul) : calcul();
    },
    versFailure: (Object erreur, StackTrace pile) => EchecIndex(
      message: 'Génération de la toile impossible.',
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Crée une toile générée depuis une fiche ; renvoie son chemin.
  Future<Result<String>> creerDepuisFiche(
    String titre,
    ParametresGeneration parametres, {
    Map<String, String> libelles = const <String, String>{},
  }) async {
    final Result<Toile> r = await calculer(parametres, libelles: libelles);
    return switch (r) {
      Succes<Toile>(:final Toile valeur) => await toiles.creer(
        titre,
        contenu: valeur,
      ),
      Echec<Toile>(:final Failure failure) => Echec<String>(failure),
    };
  }

  /// Crée une toile d'après un modèle ; renvoie son chemin.
  Future<Result<String>> creerDepuisModele(String titre, ModeleToile modele) =>
      toiles.creer(titre, contenu: modele.construire());
}
