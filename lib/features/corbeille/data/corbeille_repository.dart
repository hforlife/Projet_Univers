import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';

/// Une fiche dans la corbeille.
class ElementCorbeille {
  const new({
    required this.id,
    required this.chemin,
    required this.titre,
    required this.supprimeLe,
  });

  /// Nom du dossier de l'élément dans `.univers/corbeille/`.
  final String id;

  /// Chemin d'origine, relatif au coffre (`Personnages/Awa.md`).
  final String chemin;

  final String titre;
  final DateTime supprimeLe;

  /// Date à laquelle l'élément sera effacé pour de bon.
  DateTime get expireLe => supprimeLe.add(CorbeilleRepository.duree);
}

/// Corbeille d'un coffre : `.univers/corbeille/<id>/`, avec le fichier
/// supprimé et un `element.json` (chemin d'origine, titre, date).
///
/// Le dossier est caché : ni l'appli, ni Obsidian, ni les sauvegardes ni
/// les archives ne le voient. Les éléments de plus de [duree] sont
/// effacés par [purger].
class CorbeilleRepository {
  const new(this.racine);

  /// Dossier du coffre.
  final String racine;

  /// Durée de conservation.
  static const Duration duree = Duration(days: 30);

  static const String fichierElement = 'element.json';

  String get dossier => p.join(
    racine,
    StructureCoffre.dossierTechnique,
    StructureCoffre.dossierCorbeille,
  );

  String _absolu(String relatif) =>
      p.joinAll(<String>[racine, ...relatif.split('/')]);

  /// Déplace le fichier [chemin] (relatif au coffre) dans la corbeille et
  /// renvoie l'élément créé.
  Future<Result<ElementCorbeille>> jeter(
    String chemin, {
    required String titre,
    DateTime? maintenant,
  }) => Result.capturer<ElementCorbeille>(
    () async {
      final DateTime date = maintenant ?? DateTime.now();
      final String id = _nouvelId(date);
      final Directory d = Directory(p.join(dossier, id));
      await d.create(recursive: true);
      final ElementCorbeille e = ElementCorbeille(
        id: id,
        chemin: chemin,
        titre: titre,
        supprimeLe: date,
      );
      await EcritureAtomique.ecrireTexte(
        p.join(d.path, fichierElement),
        jsonEncode(<String, Object?>{
          'chemin': chemin,
          'titre': titre,
          'supprimeLe': date.toUtc().toIso8601String(),
        }),
      );
      final String cible = p.join(d.path, p.posix.basename(chemin));
      // Un dossier (carte `.carte/`) ou un fichier (fiche).
      if (FileSystemEntity.isDirectorySync(_absolu(chemin))) {
        await Directory(_absolu(chemin)).rename(cible);
      } else {
        final File source = File(_absolu(chemin));
        try {
          await source.rename(cible);
        } on FileSystemException {
          // Autre volume : copie puis suppression.
          await source.copy(cible);
          await source.delete();
        }
      }
      return e;
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'Mise à la corbeille impossible.',
      chemin: chemin,
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Éléments de la corbeille, les plus récents d'abord. Un élément
  /// illisible (fichier modifié à la main) est ignoré.
  Future<List<ElementCorbeille>> lister() async {
    final Directory d = Directory(dossier);
    if (!d.existsSync()) return const <ElementCorbeille>[];
    final List<ElementCorbeille> elements =
        <ElementCorbeille>[
          for (final FileSystemEntity e in d.listSync())
            if (e is Directory) ?_lire(e),
        ]..sort(
          (ElementCorbeille a, ElementCorbeille b) =>
              b.supprimeLe.compareTo(a.supprimeLe),
        );
    return elements;
  }

  ElementCorbeille? _lire(Directory d) {
    try {
      final Object? json = jsonDecode(
        File(p.join(d.path, fichierElement)).readAsStringSync(),
      );
      if (json is! Map<String, Object?>) return null;
      final Object? chemin = json['chemin'];
      final Object? titre = json['titre'];
      final DateTime? date = DateTime.tryParse('${json['supprimeLe']}');
      if (chemin is! String || date == null) return null;
      return ElementCorbeille(
        id: p.basename(d.path),
        chemin: chemin,
        titre: titre is String
            ? titre
            : p.posix.basenameWithoutExtension(chemin),
        supprimeLe: date.toLocal(),
      );
    } on Object {
      return null;
    }
  }

  /// Remet l'élément [id] à sa place et renvoie son chemin. Si la place
  /// est prise, un suffixe « (2) »… est ajouté au nom.
  Future<Result<String>> restaurer(String id) async {
    final Directory d = Directory(p.join(dossier, id));
    final ElementCorbeille? e = d.existsSync() ? _lire(d) : null;
    if (e == null) {
      return Echec<String>(
        EchecFichier(
          message: 'Élément introuvable dans la corbeille.',
          chemin: id,
        ),
      );
    }
    return await Result.capturer<String>(
      () async {
        final String cible = _cheminLibre(e.chemin);
        final String source = p.join(d.path, p.posix.basename(e.chemin));
        final String destination = _absolu(cible);
        await Directory(p.dirname(destination)).create(recursive: true);
        if (FileSystemEntity.isDirectorySync(source)) {
          await Directory(source).rename(destination);
        } else {
          await File(source).rename(destination);
        }
        await d.delete(recursive: true);
        return cible;
      },
      versFailure: (Object erreur, StackTrace pile) => EchecFichier(
        message: 'Restauration impossible.',
        chemin: e.chemin,
        cause: erreur,
        pileAppels: pile,
      ),
    );
  }

  /// Efface pour de bon l'élément [id].
  Future<Result<void>> effacer(String id) => Result.capturer<void>(
    () async {
      final Directory d = Directory(p.join(dossier, id));
      if (d.existsSync()) await d.delete(recursive: true);
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'Effacement impossible.',
      chemin: id,
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Vide la corbeille.
  Future<Result<void>> vider() => Result.capturer<void>(
    () async {
      final Directory d = Directory(dossier);
      if (d.existsSync()) await d.delete(recursive: true);
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'La corbeille ne peut pas être vidée.',
      chemin: dossier,
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Efface les éléments de plus de [duree] ; renvoie leur nombre.
  Future<int> purger({DateTime? maintenant}) async {
    final DateTime limite = (maintenant ?? DateTime.now()).subtract(duree);
    int n = 0;
    for (final ElementCorbeille e in await lister()) {
      if (e.supprimeLe.isBefore(limite) &&
          await effacer(e.id) is Succes<void>) {
        n++;
      }
    }
    return n;
  }

  /// `Dossier/Nom.md`, ou `Dossier/Nom (2).md`… si déjà pris.
  String _cheminLibre(String chemin) {
    if (FileSystemEntity.typeSync(_absolu(chemin)) ==
        FileSystemEntityType.notFound) {
      return chemin;
    }
    final String dossier = p.posix.dirname(chemin);
    final String nom = p.posix.basenameWithoutExtension(chemin);
    final String ext = p.posix.extension(chemin);
    for (int n = 2; ; n++) {
      final String candidat = p.posix.join(dossier, '$nom ($n)$ext');
      if (FileSystemEntity.typeSync(_absolu(candidat)) ==
          FileSystemEntityType.notFound) {
        return candidat;
      }
    }
  }

  /// Identifiant triable et unique : date en millisecondes + compteur.
  static int _compteur = 0;
  static String _nouvelId(DateTime date) {
    final String n = (_compteur++).toRadixString(36);
    return '${date.toUtc().millisecondsSinceEpoch}-$n';
  }
}
