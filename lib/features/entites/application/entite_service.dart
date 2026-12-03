import 'package:path/path.dart' as p;
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/manuscrit/data/manuscrit_repository.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:ulid/ulid.dart';

/// Cas d'usage des fiches d'un coffre ouvert.
///
/// Règle d'or : le FICHIER est écrit d'abord (atomiquement), l'index
/// ensuite. Si l'indexation échoue, la fiche est bien enregistrée :
/// l'échec est consigné, et la synchronisation suivante réparera
/// l'index (l'empreinte du fichier ne correspondra plus).
class EntiteService {
  const new({required this.depot, required this.indexeur, this.toiles});

  final EntiteRepository depot;
  final IndexeurFiches indexeur;

  /// Toiles du coffre : mises à jour quand une fiche change de chemin.
  final ToilesService? toiles;

  /// Crée une fiche de [type] intitulée [titre] dans le dossier du type.
  ///
  /// [champs] : valeurs initiales du front-matter (une date d'événement
  /// créé depuis la frise…), écrites dès la création.
  Future<Result<Entite>> creer({
    required TypeFiche type,
    required String titre,
    Map<String, Object?> champs = const <String, Object?>{},
  }) async {
    final String t = titre.trim();
    if (t.isEmpty) {
      return const Echec<Entite>(
        EchecValidation(message: 'Titre vide.', champ: 'titre'),
      );
    }
    final Entite neuve = Entite(
      donnees: <String, Object?>{
        ClesFiche.id: Ulid().toBase32(),
        ClesFiche.type: type.code,
        ClesFiche.titre: t,
        ...champs,
      },
      chemin: depot.cheminLibre(type.dossier, t),
    );
    return await enregistrer(neuve);
  }

  /// Lit une fiche du coffre.
  /// Lecture synchrone d'une petite fiche, ou `null` : voir
  /// [EntiteRepository.lireImmediat].
  Entite? lireImmediat(String chemin) => depot.lireImmediat(chemin)?.$1;

  Future<Result<Entite>> lire(String chemin) async =>
      (await depot.lire(chemin)).map(((Entite, String) r) => r.$1);

  /// Enregistre une fiche (fichier puis index) et la renvoie relue.
  Future<Result<Entite>> enregistrer(Entite entite) async {
    final Result<(Entite, String)> r = await depot.enregistrer(entite);
    switch (r) {
      case Succes<(Entite, String)>(valeur: (final Entite e, final String t)):
        await _noterChapitre(entite, e);
        await _indexer(e, t);
        return Succes<Entite>(e);
      case Echec<(Entite, String)>(:final Failure failure):
        return Echec<Entite>(failure);
    }
  }

  /// Un chapitre enregistré alimente le journal d'écriture (mots du
  /// jour) et les instantanés automatiques. Un échec ici n'empêche jamais
  /// l'enregistrement : il est seulement consigné.
  Future<void> _noterChapitre(Entite avant, Entite apres) async {
    final String? chemin = apres.chemin;
    if (chemin == null ||
        p.posix.split(chemin).first != StructureCoffre.dossierChapitres) {
      return;
    }
    try {
      await ManuscritRepository(depot.racine).chapitreEnregistre(
        chapitre: apres,
        avant: avant.source?.corps,
        ancienChemin: avant.chemin != null && avant.chemin != chemin
            ? avant.chemin
            : null,
      );
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecFichier(
          message: 'Journal d’écriture non mis à jour.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  /// Corbeille du coffre (`.univers/corbeille/`).
  CorbeilleRepository get corbeille => CorbeilleRepository(depot.racine);

  /// Met la fiche à la corbeille (30 jours) puis la retire de l'index.
  /// Renvoie l'élément de corbeille créé, `null` pour une fiche jamais
  /// enregistrée.
  Future<Result<ElementCorbeille?>> supprimer(Entite entite) async {
    final String? chemin = entite.chemin;
    if (chemin == null) return const Succes<ElementCorbeille?>(null);
    final Result<ElementCorbeille> r = await corbeille.jeter(
      chemin,
      titre: entite.titre,
    );
    if (r case Succes<ElementCorbeille>()) {
      final String? id = entite.id;
      if (id != null) {
        await _proteger(() => indexeur.retirer(id));
      }
    }
    return r;
  }

  /// Remet à sa place la fiche [idCorbeille] et la réindexe.
  Future<Result<Entite>> restaurer(String idCorbeille) async {
    final Result<String> r = await corbeille.restaurer(idCorbeille);
    switch (r) {
      case Succes<String>(:final String valeur):
        final Result<(Entite, String)> relue = await depot.lire(valeur);
        switch (relue) {
          case Succes<(Entite, String)>(
            valeur: (final Entite e, final String t),
          ):
            await _indexer(e, t);
            return Succes<Entite>(e);
          case Echec<(Entite, String)>(:final Failure failure):
            return Echec<Entite>(failure);
        }
      case Echec<String>(:final Failure failure):
        return Echec<Entite>(failure);
    }
  }

  /// Déplace la fiche dans [dossier] et met l'index à jour.
  Future<Result<Entite>> deplacer(Entite entite, String dossier) async {
    final String? chemin = entite.chemin;
    if (chemin == null) {
      return const Echec<Entite>(
        EchecValidation(message: 'Fiche sans chemin.', champ: 'chemin'),
      );
    }
    final Result<String> r = await depot.deplacer(chemin, dossier);
    switch (r) {
      case Succes<String>(:final String valeur):
        final Result<(Entite, String)> relue = await depot.lire(valeur);
        if (relue case Succes<(Entite, String)>(
          valeur: (final Entite e, final String t),
        )) {
          await _indexer(e, t);
          // Les cartes des toiles suivent la fiche.
          await _proteger(() async {
            await toiles?.apresDeplacementFiche(chemin, valeur);
          });
          return Succes<Entite>(e);
        }
        return Echec<Entite>(relue.failureOuNull!);
      case Echec<String>(:final Failure failure):
        return Echec<Entite>(failure);
    }
  }

  /// Copie une image dans `Medias/`.
  Future<Result<String>> importerMedia(String fichier) =>
      depot.importerMedia(fichier);

  /// Met l'index en accord avec les fichiers (ouverture du coffre).
  Future<Result<BilanSynchronisation>> synchroniser() =>
      Result.capturer<BilanSynchronisation>(
        () => indexeur.synchroniser(depot),
        versFailure: (Object erreur, StackTrace pile) => EchecIndex(
          message: 'Synchronisation de l’index impossible.',
          cause: erreur,
          pileAppels: pile,
        ),
      );

  /// Réindexe seulement les notes [chemins] (modifications externes).
  Future<Result<BilanSynchronisation>> synchroniserChemins(
    Iterable<String> chemins,
  ) => Result.capturer<BilanSynchronisation>(
    () => indexeur.synchroniserChemins(depot, chemins),
    versFailure: (Object erreur, StackTrace pile) => EchecIndex(
      message: 'Réindexation des fichiers modifiés impossible.',
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Vide l'index des fiches et le reconstruit à partir des fichiers.
  Future<Result<BilanSynchronisation>> reconstruireIndex() =>
      Result.capturer<BilanSynchronisation>(
        () async {
          final BilanSynchronisation b = await indexeur.reconstruire(depot);
          await toiles?.reconstruire();
          return b;
        },
        versFailure: (Object erreur, StackTrace pile) => EchecIndex(
          message: 'Reconstruction de l’index impossible.',
          cause: erreur,
          pileAppels: pile,
        ),
      );

  Future<void> _indexer(Entite e, String texte) =>
      _proteger(() => indexeur.indexer(e, texte: texte));

  Future<void> _proteger(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecIndex(
          message: 'Indexation impossible (fichier enregistré).',
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}
