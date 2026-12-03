import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/notes_depart.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/genre_univers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';

/// Demande de création d'un coffre (données de l'assistant).
typedef DemandeCreationCoffre = ({
  String dossierParent,
  String nom,
  String description,
  ModeleDepart modele,
  String? imageCouverture,
  GenreUnivers? genre,
});

/// Accès aux fichiers d'un coffre : arborescence et `config.json`.
///
/// Ne touche jamais à l'index SQLite (voir `CoffreService`).
class CoffreRepository {
  const new();

  /// Nom de fichier de la couverture, dans `Medias/` (extension ajoutée).
  static const String nomCouverture = 'couverture';

  static const int _longueurMaxNomDossier = 80;

  /// Transforme un nom de coffre en nom de dossier valide partout
  /// (Windows est le plus strict) : caractères interdits remplacés,
  /// espaces et points retirés aux extrémités. Vide si rien ne reste.
  static String nomDeDossier(String nom) {
    String resultat = nom
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    resultat = resultat.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    if (resultat.length > _longueurMaxNomDossier) {
      resultat = resultat.substring(0, _longueurMaxNomDossier).trim();
    }
    // Noms réservés de Windows (CON, PRN, AUX, NUL, COM1…).
    if (RegExp(
      r'^(con|prn|aux|nul|com\d|lpt\d)$',
      caseSensitive: false,
    ).hasMatch(resultat)) {
      resultat = '$resultat-';
    }
    return resultat;
  }

  /// Vrai si [racine] contient déjà un `.univers/config.json`.
  bool estCoffre(String racine) =>
      File(StructureCoffre.cheminConfig(racine)).existsSync();

  /// Crée un coffre complet : arborescence standard, couverture, notes du
  /// modèle, puis `config.json` EN DERNIER (un dossier sans config n'est
  /// pas un coffre fini). En cas d'échec, le dossier créé est supprimé.
  Future<Result<Coffre>> creer(
    DemandeCreationCoffre demande, {
    DateTime? maintenant,
  }) async {
    final String nom = demande.nom.trim();
    final String nomDossier = nomDeDossier(nom);
    if (nom.isEmpty || nomDossier.isEmpty) {
      return const Echec<Coffre>(
        EchecValidation(message: 'Le nom du coffre est vide.', champ: 'nom'),
      );
    }
    final String racine = p.join(demande.dossierParent, nomDossier);
    final Directory dossier = Directory(racine);
    if (dossier.existsSync() && dossier.listSync().isNotEmpty) {
      return Echec<Coffre>(
        EchecValidation(
          message: 'Le dossier « $racine » existe déjà et n’est pas vide.',
          champ: 'nom',
        ),
      );
    }
    final String? image = demande.imageCouverture;
    if (image != null && !File(image).existsSync()) {
      return Echec<Coffre>(
        EchecFichier(
          message: 'Image de couverture introuvable.',
          chemin: image,
        ),
      );
    }

    final bool existaitDeja = dossier.existsSync();
    try {
      for (final String sousDossier in StructureCoffre.dossiersStandard) {
        await Directory(p.join(racine, sousDossier)).create(recursive: true);
      }
      await Directory(StructureCoffre.cheminSauvegardes(racine))
          .create(recursive: true);

      final String? couverture = image == null
          ? null
          : await _copierCouverture(racine, image);

      for (final NoteDepart note in NotesDepart.pour(
        demande.modele,
        nom: nom,
      )) {
        await EcritureAtomique.ecrireTexte(
          p.join(racine, 'Notes', note.fichier),
          note.contenu,
        );
      }

      final ConfigCoffre config = ConfigCoffre(
        nom: nom,
        description: demande.description.trim(),
        couverture: couverture,
        modeleDepart: demande.modele,
        genre: demande.genre,
        creeLe: (maintenant ?? DateTime.now()).toUtc(),
      );
      await EcritureAtomique.ecrireTexte(
        StructureCoffre.cheminConfig(racine),
        config.versTexteJson(),
      );
      return Succes<Coffre>(Coffre(racine: racine, config: config));
    } on FileSystemException catch (erreur, pile) {
      _annulerCreation(dossier, existaitDeja: existaitDeja);
      return Echec<Coffre>(
        EchecFichier(
          message: 'Création du coffre impossible.',
          chemin: erreur.path ?? racine,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  /// Ouvre le dossier [racine].
  ///
  /// Un dossier sans `.univers/` (coffre Obsidian, dossier de notes) est
  /// initialisé : seul `.univers/` est ajouté, aucun fichier existant
  /// n'est modifié ni déplacé.
  Future<Result<Coffre>> ouvrir(String racine) async {
    final String racineNormalisee = p.normalize(p.absolute(racine));
    if (!Directory(racineNormalisee).existsSync()) {
      return Echec<Coffre>(
        EchecFichier(
          message: 'Le dossier du coffre est introuvable.',
          chemin: racineNormalisee,
        ),
      );
    }
    final File fichierConfig = File(
      StructureCoffre.cheminConfig(racineNormalisee),
    );
    try {
      if (!fichierConfig.existsSync()) {
        return Succes<Coffre>(await _initialiser(racineNormalisee));
      }
      await Directory(StructureCoffre.cheminSauvegardes(racineNormalisee))
          .create(recursive: true);
      final String texte = await fichierConfig.readAsString();
      return ConfigCoffre.depuisJson(
        texte,
        source: fichierConfig.path,
      ).map((ConfigCoffre c) => Coffre(racine: racineNormalisee, config: c));
    } on FileSystemException catch (erreur, pile) {
      return Echec<Coffre>(
        EchecFichier(
          message: 'Lecture du coffre impossible.',
          chemin: erreur.path ?? racineNormalisee,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  /// Réécrit `config.json` (atomiquement).
  Future<Result<Coffre>> enregistrerConfig(Coffre coffre) =>
      Result.capturer<Coffre>(
        () async {
          await EcritureAtomique.ecrireTexte(
            StructureCoffre.cheminConfig(coffre.racine),
            coffre.config.versTexteJson(),
          );
          return coffre;
        },
        versFailure: (Object erreur, StackTrace pile) => EchecFichier(
          message: 'Enregistrement de config.json impossible.',
          chemin: StructureCoffre.cheminConfig(coffre.racine),
          cause: erreur,
          pileAppels: pile,
        ),
      );

  /// Coffres présents directement dans [dossierParent] (Android : dossier
  /// de l'application). Triés par nom de dossier.
  List<String> listerCoffres(String dossierParent) {
    final Directory parent = Directory(dossierParent);
    if (!parent.existsSync()) return const <String>[];
    final List<String> racines = <String>[
      for (final FileSystemEntity e in parent.listSync())
        if (e is Directory && estCoffre(e.path)) e.path,
    ]..sort((String a, String b) => p.basename(a).compareTo(p.basename(b)));
    return racines;
  }

  Future<Coffre> _initialiser(String racine) async {
    await Directory(StructureCoffre.cheminSauvegardes(racine))
        .create(recursive: true);
    final ConfigCoffre config = ConfigCoffre(
      nom: p.basename(racine),
      creeLe: DateTime.now().toUtc(),
    );
    await EcritureAtomique.ecrireTexte(
      StructureCoffre.cheminConfig(racine),
      config.versTexteJson(),
    );
    return Coffre(racine: racine, config: config);
  }

  /// Copie l'image dans `Medias/` et renvoie son chemin relatif (posix).
  Future<String> _copierCouverture(String racine, String image) async {
    final String nomFichier =
        '$nomCouverture${p.extension(image).toLowerCase()}';
    await File(image)
        .copy(p.join(racine, StructureCoffre.dossierMedias, nomFichier));
    return p.posix.join(StructureCoffre.dossierMedias, nomFichier);
  }

  void _annulerCreation(Directory dossier, {required bool existaitDeja}) {
    try {
      if (existaitDeja) {
        // Le dossier était vide avant nous : on le vide à nouveau.
        for (final FileSystemEntity e in dossier.listSync()) {
          e.deleteSync(recursive: true);
        }
      } else if (dossier.existsSync()) {
        dossier.deleteSync(recursive: true);
      }
    } on FileSystemException {
      // Nettoyage best effort ; l'échec d'origine est déjà renvoyé.
    }
  }
}
