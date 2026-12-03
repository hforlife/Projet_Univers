import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:ulid/ulid.dart';

/// Import et export d'un coffre sous forme d'archive ZIP.
///
/// Sert à échanger des coffres sur Android (pas d'accès libre aux
/// dossiers) et de sauvegarde portable sur toutes les plateformes.
class ArchiveCoffre {
  const new();

  /// Fichiers jamais exportés : l'index (reconstructible, et peut-être
  /// en cours d'écriture), les sauvegardes (une archive ne contient pas
  /// les archives précédentes), la corbeille et les fichiers temporaires.
  static bool estExclu(String cheminRelatifPosix) {
    final String index = p.posix.join(
      StructureCoffre.dossierTechnique,
      StructureCoffre.fichierIndex,
    );
    const String sauvegardes =
        '${StructureCoffre.dossierTechnique}/'
        '${StructureCoffre.dossierSauvegardes}/';
    const String corbeille =
        '${StructureCoffre.dossierTechnique}/'
        '${StructureCoffre.dossierCorbeille}/';
    return cheminRelatifPosix.startsWith(index) ||
        cheminRelatifPosix.startsWith(sauvegardes) ||
        cheminRelatifPosix.startsWith(corbeille) ||
        p.posix
            .split(cheminRelatifPosix)
            .any(
              (String s) => s.startsWith(EcritureAtomique.prefixeTemporaire),
            );
  }

  /// Écrit le coffre [racine] dans le ZIP [destination].
  ///
  /// Les chemins du ZIP sont préfixés par le nom du dossier du coffre
  /// (`MonUnivers/Personnages/…`), comme le ferait un explorateur de
  /// fichiers. Le ZIP est d'abord écrit à côté, puis renommé.
  Future<Result<String>> exporter({
    required String racine,
    required String destination,
  }) => Result.capturer<String>(
    () async {
      final String nomRacine = p.basename(racine);
      final String temporaire = p.join(
        p.dirname(destination),
        '${EcritureAtomique.prefixeTemporaire}${Ulid()}.zip',
      );
      final ZipFileEncoder encodeur = ZipFileEncoder()..create(temporaire);
      try {
        final List<File> fichiers =
            Directory(racine)
                .listSync(recursive: true, followLinks: false)
                .whereType<File>()
                .toList()
              ..sort((File a, File b) => a.path.compareTo(b.path));
        for (final File fichier in fichiers) {
          final String relatif = p
              .split(p.relative(fichier.path, from: racine))
              .join('/');
          if (estExclu(relatif)) continue;
          await encodeur.addFile(fichier, '$nomRacine/$relatif');
        }
        await encodeur.close();
        await File(temporaire).rename(destination);
      } on Object {
        final File f = File(temporaire);
        if (f.existsSync()) f.deleteSync();
        rethrow;
      }
      return destination;
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'Export ZIP impossible.',
      chemin: destination,
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Extrait le ZIP [zip] dans un nouveau dossier de [dossierParent] et
  /// renvoie le chemin de ce dossier (le coffre importé).
  ///
  /// Accepte un ZIP dont le contenu est à la racine ou dans un unique
  /// dossier de premier niveau. Le nom du dossier final vient de
  /// `config.json` s'il existe, sinon du nom du ZIP ; « (2) », « (3) »…
  /// est ajouté s'il est déjà pris. Rien n'est écrit hors du dossier
  /// cible (protection « zip slip »).
  Future<Result<String>> importer({
    required String zip,
    required String dossierParent,
  }) async {
    final Directory extraction = Directory(
      p.join(dossierParent, '${EcritureAtomique.prefixeTemporaire}${Ulid()}'),
    );
    final Result<String> r = await extraire(zip: zip, dossier: extraction.path);
    if (r case Echec<String>(:final Failure failure)) {
      return Echec<String>(failure);
    }
    try {
      final String nom = _nomImporte(
        extraction.path,
        zip: zip,
        prefixe: r.valeurOuNull!,
      );
      final String destination = cheminLibre(dossierParent, nom);
      await extraction.rename(destination);
      return Succes<String>(destination);
    } on Object catch (erreur, pile) {
      _supprimer(extraction);
      return Echec<String>(
        EchecFichier(
          message: 'Import de l’archive impossible.',
          chemin: zip,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  /// Extrait le contenu du coffre archivé dans [zip] vers [dossier]
  /// (créé), sans le dossier de premier niveau éventuel, dont le nom est
  /// renvoyé (`MonUnivers/`, ou chaîne vide). Les fichiers exclus
  /// ([estExclu]) sont ignorés. En cas d'échec, [dossier] est supprimé.
  Future<Result<String>> extraire({
    required String zip,
    required String dossier,
  }) async {
    final Directory extraction = Directory(dossier);
    final InputFileStream flux;
    try {
      flux = InputFileStream(zip);
    } on Object catch (erreur, pile) {
      return Echec<String>(
        EchecFichier(
          message: 'Archive illisible.',
          chemin: zip,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    try {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeStream(flux);
      } on Object catch (erreur, pile) {
        return Echec<String>(
          EchecFormat(
            message: 'Ce fichier n’est pas une archive ZIP valide.',
            source: zip,
            cause: erreur,
            pileAppels: pile,
          ),
        );
      }

      final List<ArchiveFile> fichiers = <ArchiveFile>[
        for (final ArchiveFile f in archive)
          if (f.isFile && !_estBruit(f.name)) f,
      ];
      if (fichiers.isEmpty) {
        return Echec<String>(
          EchecFormat(message: 'L’archive est vide.', source: zip),
        );
      }
      final String prefixe = _prefixeCommun(fichiers);

      await extraction.create(recursive: true);
      for (final ArchiveFile f in fichiers) {
        final String relatif = f.name
            .replaceAll(r'\', '/')
            .substring(prefixe.length);
        if (relatif.isEmpty || estExclu(relatif)) continue;
        final String cible = p.normalize(
          p.joinAll(<String>[extraction.path, ...p.posix.split(relatif)]),
        );
        if (!p.isWithin(extraction.path, cible)) {
          throw _CheminDangereux(f.name);
        }
        await Directory(p.dirname(cible)).create(recursive: true);
        final OutputFileStream sortie = OutputFileStream(cible);
        try {
          f.writeContent(sortie);
        } finally {
          await sortie.close();
        }
      }
      return Succes<String>(prefixe);
    } on _CheminDangereux catch (erreur, pile) {
      _supprimer(extraction);
      return Echec<String>(
        EchecFormat(
          message: 'Chemin dangereux dans l’archive : ${erreur.nom}',
          source: zip,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    } on Object catch (erreur, pile) {
      _supprimer(extraction);
      return Echec<String>(
        EchecFichier(
          message: 'Extraction de l’archive impossible.',
          chemin: zip,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    } finally {
      await flux.close();
    }
  }

  /// Fichiers parasites ajoutés par certains systèmes.
  static bool _estBruit(String nom) =>
      nom.startsWith('__MACOSX/') || p.posix.basename(nom) == '.DS_Store';

  /// `MonUnivers/` si TOUS les fichiers sont dans ce même dossier de
  /// premier niveau, sinon chaîne vide.
  static String _prefixeCommun(List<ArchiveFile> fichiers) {
    String? premier;
    for (final ArchiveFile f in fichiers) {
      final List<String> parties = f.name.replaceAll(r'\', '/').split('/');
      if (parties.length < 2) return '';
      premier ??= parties.first;
      if (parties.first != premier) return '';
    }
    // Un coffre au contenu déjà à la racine n'a pas de préfixe, même si
    // tous ses fichiers sont dans `.univers/` (cas extrême).
    if (premier == null || premier == StructureCoffre.dossierTechnique) {
      return '';
    }
    return '$premier/';
  }

  static String _nomImporte(
    String dossierExtrait, {
    required String zip,
    required String prefixe,
  }) {
    final File config = File(StructureCoffre.cheminConfig(dossierExtrait));
    if (config.existsSync()) {
      final Result<ConfigCoffre> r = ConfigCoffre.depuisJson(
        config.readAsStringSync(),
      );
      if (r case Succes<ConfigCoffre>(:final ConfigCoffre valeur)) {
        final String nom = CoffreRepository.nomDeDossier(valeur.nom);
        if (nom.isNotEmpty) return nom;
      }
    }
    final String depuisPrefixe = CoffreRepository.nomDeDossier(
      prefixe.replaceAll('/', ''),
    );
    if (depuisPrefixe.isNotEmpty) return depuisPrefixe;
    final String depuisZip = CoffreRepository.nomDeDossier(
      p.basenameWithoutExtension(zip),
    );
    return depuisZip.isEmpty ? 'Coffre importé' : depuisZip;
  }

  /// `dossierParent/nom`, ou `nom (2)`, `nom (3)`… si déjà pris.
  static String cheminLibre(String dossierParent, String nom) {
    String candidat = p.join(dossierParent, nom);
    int numero = 2;
    while (FileSystemEntity.typeSync(candidat) !=
        FileSystemEntityType.notFound) {
      candidat = p.join(dossierParent, '$nom ($numero)');
      numero++;
    }
    return candidat;
  }

  static void _supprimer(Directory dossier) {
    try {
      if (dossier.existsSync()) dossier.deleteSync(recursive: true);
    } on FileSystemException {
      // Best effort : dossier caché, sans effet sur les coffres.
    }
  }
}

/// Entrée d'archive qui sortirait du dossier cible (`../`, chemin absolu).
class _CheminDangereux implements Exception {
  const new(this.nom);

  final String nom;

  @override
  String toString() => '_CheminDangereux($nom)';
}
