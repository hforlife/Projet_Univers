import 'dart:io';

import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/import/application/adoption_notes.dart';

/// Ouvre l'index SQLite d'un fichier (remplaçable dans les tests).
typedef OuvreurIndex = IndexCoffre Function(File fichier);

/// Cas d'usage des coffres : créer, ouvrir (fichiers + index), importer
/// et exporter.
class CoffreService {
  const new({
    required this._depot,
    required this._archive,
    this._ouvreurIndex = IndexCoffre.fichier,
  });

  final CoffreRepository _depot;
  final ArchiveCoffre _archive;
  final OuvreurIndex _ouvreurIndex;

  /// Crée un coffre puis l'ouvre.
  Future<Result<CoffreOuvert>> creer(DemandeCreationCoffre demande) async =>
      await (await _depot.creer(demande)).flatMapAsync(_ouvrirIndex);

  /// Ouvre (et initialise si besoin) le coffre du dossier [racine].
  Future<Result<CoffreOuvert>> ouvrir(String racine) async =>
      await (await _depot.ouvrir(racine)).flatMapAsync(_ouvrirIndex);

  /// Extrait [zip] dans [dossierParent] puis ouvre le coffre obtenu.
  ///
  /// Le dossier extrait est une copie neuve : ses notes sans identifiant
  /// (coffre Obsidian zippé) sont adoptées avant l'ouverture.
  Future<Result<CoffreOuvert>> importerZip({
    required String zip,
    required String dossierParent,
  }) async =>
      await (await _archive.importer(
        zip: zip,
        dossierParent: dossierParent,
      )).flatMapAsync((String racine) async {
        try {
          await AdoptionNotes(RegistreTypes.natif())
              .adopter(EntiteRepository(racine));
        } on Object catch (erreur, pile) {
          // Le coffre reste utilisable : les notes non adoptées seront
          // signalées dans l'explorateur.
          JournalErreurs.consigner(
            EchecFichier(
              message: 'Adoption des notes importées incomplète.',
              chemin: racine,
              cause: erreur,
              pileAppels: pile,
            ),
          );
        }
        return await ouvrir(racine);
      });

  /// Exporte le coffre ouvert dans le fichier [destination].
  Future<Result<String>> exporterZip(
    CoffreOuvert ouvert, {
    required String destination,
  }) =>
      _archive.exporter(racine: ouvert.coffre.racine, destination: destination);

  /// Ouvre l'index du coffre.
  ///
  /// L'index étant reconstructible, un index illisible (corrompu, ou créé
  /// par une version plus récente de l'appli) est supprimé puis recréé.
  /// Le contenu sera reconstruit à partir des fichiers (lots 2 et 6).
  Future<Result<CoffreOuvert>> _ouvrirIndex(Coffre coffre) async {
    final File fichier = File(coffre.cheminIndex);
    final Result<IndexCoffre> premier = await _essayerOuvrir(fichier);
    final Result<IndexCoffre> resultat = switch (premier) {
      Succes<IndexCoffre>() => premier,
      Echec<IndexCoffre>() => await _recreer(fichier),
    };
    return resultat.map(
      (IndexCoffre index) => CoffreOuvert(coffre: coffre, index: index),
    );
  }

  Future<Result<IndexCoffre>> _essayerOuvrir(File fichier) async {
    final IndexCoffre index = _ouvreurIndex(fichier);
    try {
      await index.verifierOuverture();
      return Succes<IndexCoffre>(index);
    } on Object catch (erreur, pile) {
      await index.close();
      return Echec<IndexCoffre>(
        EchecIndex(
          message: 'Ouverture de l’index impossible : ${fichier.path}.',
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  Future<Result<IndexCoffre>> _recreer(File fichier) async {
    try {
      // SQLite en mode WAL : supprimer aussi les fichiers -wal et -shm.
      for (final String suffixe in <String>['', '-wal', '-shm']) {
        final File f = File('${fichier.path}$suffixe');
        if (f.existsSync()) await f.delete();
      }
    } on FileSystemException catch (erreur, pile) {
      return Echec<IndexCoffre>(
        EchecFichier(
          message: 'Suppression de l’index illisible impossible.',
          chemin: fichier.path,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    return await _essayerOuvrir(fichier);
  }
}
