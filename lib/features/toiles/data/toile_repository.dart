import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Fichiers `.canvas` d'un coffre.
///
/// Les chemins manipulés sont RELATIFS à la racine du coffre, avec des
/// `/`. Les toiles créées par l'appli vont dans `Toiles/`, mais celles
/// d'Obsidian peuvent être n'importe où : toutes sont listées.
class ToileRepository {
  const new(this.racine);

  final String racine;

  String absolu(String relatif) =>
      p.joinAll(<String>[racine, ...p.posix.split(relatif)]);

  String relatif(String absolu) =>
      p.split(p.relative(absolu, from: racine)).join('/');

  /// Tous les `.canvas` du coffre, hors dossiers cachés, triés.
  List<String> lister() {
    final List<String> resultat = <String>[];
    void parcourir(Directory dossier) {
      for (final FileSystemEntity e in dossier.listSync(followLinks: false)) {
        final String nom = p.basename(e.path);
        if (nom.startsWith('.')) continue;
        if (e is Directory) {
          parcourir(e);
        } else if (e is File && nom.toLowerCase().endsWith(Toile.extension)) {
          resultat.add(relatif(e.path));
        }
      }
    }

    final Directory r = Directory(racine);
    if (r.existsSync()) parcourir(r);
    return resultat..sort();
  }

  /// Lit une toile et le texte exact du fichier.
  Future<Result<(Toile, String)>> lire(String chemin) async {
    final String texte;
    try {
      texte = await File(absolu(chemin)).readAsString();
    } on FileSystemException catch (erreur, pile) {
      return Echec<(Toile, String)>(
        EchecFichier(
          message: 'Lecture de la toile impossible.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    } on FormatException catch (erreur, pile) {
      return Echec<(Toile, String)>(
        EchecFormat(
          message: 'Toile illisible (pas en UTF-8).',
          source: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    return SerialiseurToile.lire(
      texte,
      chemin: chemin,
    ).map((Toile t) => (t, texte));
  }

  /// Écrit la toile (atomiquement) et la renvoie relue, avec le texte
  /// écrit comme nouvelle version de référence.
  Future<Result<(Toile, String)>> enregistrer(
    String chemin,
    Toile toile,
  ) async {
    final String texte = SerialiseurToile.ecrire(toile);
    try {
      final File f = File(absolu(chemin));
      await f.parent.create(recursive: true);
      await EcritureAtomique.ecrireTexte(f.path, texte);
    } on FileSystemException catch (erreur, pile) {
      return Echec<(Toile, String)>(
        EchecFichier(
          message: 'Enregistrement de la toile impossible.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    return SerialiseurToile.lire(
      texte,
      chemin: chemin,
    ).map((Toile t) => (t, texte));
  }

  /// Chemin libre `dossier/Titre.canvas` (« (2) »… si déjà pris).
  String cheminLibre(String dossier, String titre) {
    final String nom = CoffreRepository.nomDeDossier(titre);
    final String base = nom.isEmpty ? 'Toile sans titre' : nom;
    String candidat = p.posix.join(dossier, '$base${Toile.extension}');
    for (int n = 2; _existe(candidat); n++) {
      candidat = p.posix.join(dossier, '$base ($n)${Toile.extension}');
    }
    return candidat;
  }

  bool _existe(String relatif) =>
      FileSystemEntity.typeSync(absolu(relatif)) !=
      FileSystemEntityType.notFound;

  /// Crée une toile intitulée [titre] dans `Toiles/` (ou [dossier]),
  /// vide ou avec [contenu].
  Future<Result<(String, Toile, String)>> creer(
    String titre, {
    String dossier = StructureCoffre.dossierToiles,
    Toile contenu = Toile.vide,
  }) async {
    final String chemin = cheminLibre(dossier, titre);
    final Result<(Toile, String)> r = await enregistrer(chemin, contenu);
    return r.map(((Toile, String) v) => (chemin, v.$1, v.$2));
  }

  /// Renomme la toile (même dossier) et renvoie son nouveau chemin.
  Future<Result<String>> renommer(String chemin, String nouveauTitre) {
    final String nom = CoffreRepository.nomDeDossier(nouveauTitre);
    if (nom.isEmpty) {
      return Future<Result<String>>.value(
        const Echec<String>(
          EchecValidation(message: 'Titre vide.', champ: 'titre'),
        ),
      );
    }
    final String cible = p.posix.join(
      p.posix.dirname(chemin),
      '$nom${Toile.extension}',
    );
    if (cible != chemin &&
        cible.toLowerCase() != chemin.toLowerCase() &&
        _existe(cible)) {
      return Future<Result<String>>.value(
        Echec<String>(
          EchecValidation(
            message: 'Une toile « $cible » existe déjà.',
            champ: 'titre',
          ),
        ),
      );
    }
    return _deplacerVers(chemin, cible);
  }

  /// Déplace la toile dans [dossier] (nom gardé si possible).
  Future<Result<String>> deplacer(String chemin, String dossier) {
    if (p.posix.dirname(chemin) == dossier) {
      return Future<Result<String>>.value(Succes<String>(chemin));
    }
    return _deplacerVers(chemin, cheminLibre(dossier, Toile.titreDe(chemin)));
  }

  Future<Result<String>> _deplacerVers(String chemin, String cible) =>
      Result.capturer<String>(
        () async {
          if (cible == chemin) return chemin;
          await Directory(p.dirname(absolu(cible))).create(recursive: true);
          await File(absolu(chemin)).rename(absolu(cible));
          return cible;
        },
        versFailure: (Object erreur, StackTrace pile) => EchecFichier(
          message: 'Déplacement de la toile impossible.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );

  Future<Result<void>> supprimer(String chemin) => Result.capturer<void>(
    () async {
      final File f = File(absolu(chemin));
      if (f.existsSync()) await f.delete();
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'Suppression de la toile impossible.',
      chemin: chemin,
      cause: erreur,
      pileAppels: pile,
    ),
  );
}
