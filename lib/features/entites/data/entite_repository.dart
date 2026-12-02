import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';

/// Fichiers `.md` des fiches d'un coffre.
///
/// Les chemins manipulés sont RELATIFS à la racine du coffre, avec des
/// `/` (portables) ; la conversion vers le système se fait ici seulement.
class EntiteRepository {
  const new(this.racine);

  /// Racine absolue du coffre.
  final String racine;

  static const String extension = '.md';

  String absolu(String relatif) =>
      p.joinAll(<String>[racine, ...p.posix.split(relatif)]);

  String relatif(String absolu) =>
      p.split(p.relative(absolu, from: racine)).join('/');

  /// Lit et analyse une fiche.
  Future<Result<(Entite, String)>> lire(String chemin) async {
    final String texte;
    try {
      texte = await File(absolu(chemin)).readAsString();
    } on FileSystemException catch (erreur, pile) {
      return Echec<(Entite, String)>(
        EchecFichier(
          message: 'Lecture de la fiche impossible.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    return SerialiseurFiche.lire(
      texte,
      chemin: chemin,
    ).map((Entite e) => (e, texte));
  }

  /// Taille au-delà de laquelle [lireImmediat] laisse la main à [lire].
  static const int tailleLectureImmediate = 64 * 1024;

  /// Lecture synchrone d'une PETITE fiche (moins de
  /// [tailleLectureImmediate] octets, moins d'une milliseconde) : l'écran
  /// s'affiche dès sa première image, sans indicateur d'attente.
  ///
  /// `null` si le fichier est gros, absent ou illisible : [lire] (asynchrone)
  /// prend alors le relais et rapporte l'éventuelle erreur.
  (Entite, String)? lireImmediat(String chemin) {
    try {
      final File fichier = File(absolu(chemin));
      if (fichier.lengthSync() > tailleLectureImmediate) return null;
      final String texte = fichier.readAsStringSync();
      return switch (SerialiseurFiche.lire(texte, chemin: chemin)) {
        Succes<Entite>(valeur: final Entite e) => (e, texte),
        Echec<Entite>() => null,
      };
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Écrit la fiche (atomiquement) à son [Entite.chemin] et renvoie la
  /// fiche relue avec sa nouvelle version de référence, et le texte écrit.
  Future<Result<(Entite, String)>> enregistrer(Entite entite) async {
    final String? chemin = entite.chemin;
    if (chemin == null) {
      return const Echec<(Entite, String)>(
        EchecValidation(message: 'Fiche sans chemin.', champ: 'chemin'),
      );
    }
    final String texte = SerialiseurFiche.ecrire(entite);
    try {
      final File fichier = File(absolu(chemin));
      await fichier.parent.create(recursive: true);
      await EcritureAtomique.ecrireTexte(fichier.path, texte);
    } on FileSystemException catch (erreur, pile) {
      return Echec<(Entite, String)>(
        EchecFichier(
          message: 'Enregistrement de la fiche impossible.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    // Relire le texte écrit : la prochaine sauvegarde se comparera à lui.
    return SerialiseurFiche.lire(
      texte,
      chemin: chemin,
    ).map((Entite e) => (e, texte));
  }

  /// Chemin libre `Dossier/Titre.md` (suffixe « (2) »… si déjà pris).
  String cheminLibre(String dossier, String titre) {
    final String base = CoffreRepository.nomDeDossier(titre).isEmpty
        ? 'Sans titre'
        : CoffreRepository.nomDeDossier(titre);
    String candidat = p.posix.join(dossier, '$base$extension');
    int n = 2;
    while (FileSystemEntity.typeSync(absolu(candidat)) !=
        FileSystemEntityType.notFound) {
      candidat = p.posix.join(dossier, '$base ($n)$extension');
      n++;
    }
    return candidat;
  }

  /// Supprime le fichier de la fiche.
  Future<Result<void>> supprimer(String chemin) => Result.capturer<void>(
    () async {
      final File f = File(absolu(chemin));
      if (f.existsSync()) await f.delete();
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'Suppression de la fiche impossible.',
      chemin: chemin,
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Déplace la fiche dans [dossier] (renommage atomique) et renvoie son
  /// nouveau chemin. Le nom de fichier est conservé si possible.
  Future<Result<String>> deplacer(String chemin, String dossier) async {
    final String nom = p.posix.basenameWithoutExtension(chemin);
    if (p.posix.dirname(chemin) == dossier) return Succes<String>(chemin);
    final String cible = cheminLibre(dossier, nom);
    return await Result.capturer<String>(
      () async {
        await Directory(p.dirname(absolu(cible))).create(recursive: true);
        await File(absolu(chemin)).rename(absolu(cible));
        return cible;
      },
      versFailure: (Object erreur, StackTrace pile) => EchecFichier(
        message: 'Déplacement de la fiche impossible.',
        chemin: chemin,
        cause: erreur,
        pileAppels: pile,
      ),
    );
  }

  /// Copie une image dans `Medias/` (nom libre) et renvoie son chemin
  /// relatif au coffre.
  Future<Result<String>> importerMedia(String fichierSource) async {
    final String ext = p.extension(fichierSource).toLowerCase();
    final String nom = CoffreRepository.nomDeDossier(
      p.basenameWithoutExtension(fichierSource),
    );
    final String base = nom.isEmpty ? 'image' : nom;
    String cible = p.posix.join(StructureCoffre.dossierMedias, '$base$ext');
    int n = 2;
    while (File(absolu(cible)).existsSync()) {
      cible = p.posix.join(StructureCoffre.dossierMedias, '$base-$n$ext');
      n++;
    }
    return await Result.capturer<String>(
      () async {
        await Directory(p.dirname(absolu(cible))).create(recursive: true);
        await File(fichierSource).copy(absolu(cible));
        return cible;
      },
      versFailure: (Object erreur, StackTrace pile) => EchecFichier(
        message: 'Import de l’image impossible.',
        chemin: fichierSource,
        cause: erreur,
        pileAppels: pile,
      ),
    );
  }

  /// Tous les dossiers du coffre (relatifs, triés), hors dossiers cachés
  /// et `Medias/` : les destinations possibles d'un déplacement.
  List<String> listerDossiers() {
    final List<String> resultat = <String>[];
    void parcourir(Directory dossier) {
      for (final FileSystemEntity e in dossier.listSync(followLinks: false)) {
        final String nom = p.basename(e.path);
        if (e is! Directory || nom.startsWith('.')) continue;
        final String rel = relatif(e.path);
        if (rel == StructureCoffre.dossierMedias) continue;
        resultat.add(rel);
        parcourir(e);
      }
    }

    final Directory r = Directory(racine);
    if (r.existsSync()) parcourir(r);
    return resultat..sort();
  }

  /// Tous les `.md` du coffre, hors dossiers cachés (`.univers`,
  /// `.obsidian`, `.trash`…), en chemins relatifs triés.
  List<String> listerFiches() {
    final List<String> resultat = <String>[];
    void parcourir(Directory dossier) {
      for (final FileSystemEntity e in dossier.listSync(followLinks: false)) {
        final String nom = p.basename(e.path);
        if (nom.startsWith('.')) continue;
        if (e is Directory) {
          parcourir(e);
        } else if (e is File && nom.toLowerCase().endsWith(extension)) {
          resultat.add(relatif(e.path));
        }
      }
    }

    final Directory r = Directory(racine);
    if (r.existsSync()) parcourir(r);
    return resultat..sort();
  }
}
