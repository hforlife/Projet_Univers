import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Une toile à réécrire après le déplacement d'un fichier qu'elle cite.
typedef ReecritureToile = ({String chemin, String ancien, String nouveau});

/// Cas d'usage des toiles d'un coffre ouvert.
///
/// Comme pour les fiches : le FICHIER d'abord (écriture atomique), l'index
/// ensuite ; un échec d'indexation est consigné et réparé à la
/// synchronisation suivante (empreinte différente).
class ToilesService {
  const new({required this.depot, required this.indexeur});

  final ToileRepository depot;
  final IndexeurToiles indexeur;

  /// Crée une toile dans `Toiles/` (vide ou avec [contenu]) ; renvoie
  /// son chemin.
  Future<Result<String>> creer(
    String titre, {
    Toile contenu = Toile.vide,
  }) async {
    final Result<(String, Toile, String)> r = await depot.creer(
      titre,
      contenu: contenu,
    );
    if (r case Succes<(String, Toile, String)>(
      valeur: (final String chemin, final Toile t, final String texte),
    )) {
      await _proteger(() => indexeur.indexer(chemin, t, texte: texte));
    }
    return r.map(((String, Toile, String) v) => v.$1);
  }

  Future<Result<Toile>> lire(String chemin) async =>
      (await depot.lire(chemin)).map(((Toile, String) r) => r.$1);

  /// Enregistre la toile (fichier puis index) et la renvoie relue.
  Future<Result<Toile>> enregistrer(String chemin, Toile toile) async {
    final Result<(Toile, String)> r = await depot.enregistrer(chemin, toile);
    if (r case Succes<(Toile, String)>(
      valeur: (final Toile t, final String texte),
    )) {
      await _proteger(() => indexeur.indexer(chemin, t, texte: texte));
    }
    return r.map(((Toile, String) v) => v.$1);
  }

  Future<Result<String>> renommer(String chemin, String titre) async =>
      await _apresChangementDeChemin(
        chemin,
        await depot.renommer(chemin, titre),
      );

  Future<Result<String>> deplacer(String chemin, String dossier) async =>
      await _apresChangementDeChemin(
        chemin,
        await depot.deplacer(chemin, dossier),
      );

  Future<Result<String>> _apresChangementDeChemin(
    String ancien,
    Result<String> r,
  ) async {
    if (r case Succes<String>(valeur: final String nouveau)
        when nouveau != ancien) {
      await _proteger(() async {
        await indexeur.retirer(ancien);
        await indexeur.synchroniserChemins(depot, <String>[nouveau]);
      });
    }
    return r;
  }

  Future<Result<void>> supprimer(String chemin) async {
    final Result<void> r = await depot.supprimer(chemin);
    if (r case Succes<void>()) {
      await _proteger(() => indexeur.retirer(chemin));
    }
    return r;
  }

  /// Toiles à réécrire si le fichier [ancien] devient [nouveau] (rien
  /// n'est écrit) ; [cibleDe] réécrit aussi les `[[liens]]` des cartes
  /// texte. Sert au renommage sûr des fiches, en tout ou rien.
  Future<List<ReecritureToile>> preparerDeplacement(
    String ancien,
    String nouveau, {
    String? Function(LienTrouve lien)? cibleDe,
  }) async {
    final List<ReecritureToile> resultat = <ReecritureToile>[];
    for (final String c in depot.lister()) {
      final Result<(Toile, String)> r = await depot.lire(c);
      if (r case Succes<(Toile, String)>(
        valeur: (final Toile t, final String texte),
      )) {
        final (Toile modifiee, int n) = t.apresDeplacement(
          ancien,
          nouveau,
          cibleDe: cibleDe,
        );
        if (n > 0) {
          resultat.add((
            chemin: c,
            ancien: texte,
            nouveau: SerialiseurToile.ecrire(modifiee),
          ));
        }
      }
    }
    return resultat;
  }

  /// Après le déplacement d'une fiche : chemins mis à jour dans les
  /// toiles (chaque toile écrite atomiquement). Renvoie le nombre de
  /// toiles réécrites.
  Future<int> apresDeplacementFiche(String ancien, String nouveau) async {
    int n = 0;
    for (final ReecritureToile r in await preparerDeplacement(
      ancien,
      nouveau,
    )) {
      final Result<Toile> lue = await lire(r.chemin);
      if (lue case Succes<Toile>(:final Toile valeur)) {
        final (Toile t, _) = valeur.apresDeplacement(ancien, nouveau);
        if (await enregistrer(r.chemin, t) case Succes<Toile>()) n++;
      }
    }
    return n;
  }

  Future<Result<BilanToiles>> synchroniser() => Result.capturer<BilanToiles>(
    () => indexeur.synchroniser(depot),
    versFailure: (Object erreur, StackTrace pile) => EchecIndex(
      message: 'Synchronisation des toiles impossible.',
      cause: erreur,
      pileAppels: pile,
    ),
  );

  Future<Result<BilanToiles>> synchroniserChemins(Iterable<String> chemins) =>
      Result.capturer<BilanToiles>(
        () => indexeur.synchroniserChemins(depot, chemins),
        versFailure: (Object erreur, StackTrace pile) => EchecIndex(
          message: 'Réindexation des toiles modifiées impossible.',
          cause: erreur,
          pileAppels: pile,
        ),
      );

  /// Réindexation complète des toiles.
  Future<Result<BilanToiles>> reconstruire() => Result.capturer<BilanToiles>(
    () async {
      await indexeur.vider();
      return await indexeur.synchroniser(depot);
    },
    versFailure: (Object erreur, StackTrace pile) => EchecIndex(
      message: 'Reconstruction de l’index des toiles impossible.',
      cause: erreur,
      pileAppels: pile,
    ),
  );

  Future<void> _proteger(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecIndex(
          message: 'Indexation de la toile impossible (fichier enregistré).',
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}
