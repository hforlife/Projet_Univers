import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/data/decoupage_tuiles.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';

/// Cartes d'un univers : `Cartes/<Titre>.carte/` (carte.json, tuiles,
/// apercu.png). Chemins relatifs à l'univers, avec des `/`.
class CarteRepository {
  const new(this.racine);

  final String racine;

  static const String extension = '.carte';
  static const String fichierCarte = 'carte.json';
  static const String fichierApercu = 'apercu.png';

  String absolu(String relatif) =>
      p.joinAll(<String>[racine, ...relatif.split('/')]);

  /// Fichier d'une tuile (ou de l'aperçu) de [carte].
  String fichier(Carte carte, String relatif) =>
      absolu('${carte.chemin}/$relatif');

  String apercu(Carte carte) => fichier(carte, fichierApercu);

  /// Toutes les cartes lisibles, triées par titre.
  Future<List<Carte>> lister() async {
    final Directory d = Directory(absolu(StructureCoffre.dossierCartes));
    if (!d.existsSync()) return const <Carte>[];
    final List<Carte> cartes = <Carte>[];
    for (final FileSystemEntity e in d.listSync()) {
      if (e is! Directory || !e.path.endsWith(extension)) continue;
      final String relatif =
          '${StructureCoffre.dossierCartes}/${p.basename(e.path)}';
      if ((await lire(relatif)).valeurOuNull case final Carte c) {
        cartes.add(c);
      }
    }
    return cartes..sort(
      (Carte a, Carte b) =>
          a.titre.toLowerCase().compareTo(b.titre.toLowerCase()),
    );
  }

  Future<Result<Carte>> lire(String chemin) async {
    final File f = File(p.join(absolu(chemin), fichierCarte));
    try {
      final Carte? c = Carte.depuisJson(await f.readAsString(), chemin: chemin);
      if (c == null) {
        return Echec<Carte>(
          EchecFormat(message: 'carte.json illisible.', source: chemin),
        );
      }
      return Succes<Carte>(c);
    } on FileSystemException catch (erreur, pile) {
      return Echec<Carte>(
        EchecFichier(
          message: 'Carte introuvable.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  Future<Result<Carte>> enregistrer(Carte carte) => Result.capturer<Carte>(
    () async {
      await EcritureAtomique.ecrireTexte(
        p.join(absolu(carte.chemin), fichierCarte),
        carte.versTexteJson(),
      );
      return carte;
    },
    versFailure: (Object erreur, StackTrace pile) => EchecFichier(
      message: 'Enregistrement de la carte impossible.',
      chemin: carte.chemin,
      cause: erreur,
      pileAppels: pile,
    ),
  );

  /// Chemin libre `Cartes/<Titre>.carte` (suffixe « (2) »… si pris).
  String cheminLibre(String titre) {
    final String base = CoffreRepository.nomDeDossier(titre).isEmpty
        ? 'Carte'
        : CoffreRepository.nomDeDossier(titre);
    String candidat = '${StructureCoffre.dossierCartes}/$base$extension';
    for (int n = 2; Directory(absolu(candidat)).existsSync(); n++) {
      candidat = '${StructureCoffre.dossierCartes}/$base ($n)$extension';
    }
    return candidat;
  }

  /// Crée une carte à partir de l'[image] : découpage en tuiles dans un
  /// isolat, miniature, carte.json. En cas d'échec, rien ne reste.
  Future<Result<Carte>> importer({
    required String image,
    required String titre,
    String? parent,
  }) async {
    final String chemin = cheminLibre(titre);
    final Directory d = Directory(absolu(chemin));
    try {
      await d.create(recursive: true);
      final InfosTuiles tuiles = await decouperEnTuiles(
        image: image,
        dossierCarte: d.path,
        apercu: p.join(d.path, fichierApercu),
      );
      return await enregistrer(
        Carte(
          titre: titre.trim(),
          chemin: chemin,
          tuiles: tuiles,
          parent: parent,
        ),
      );
    } on Object catch (erreur, pile) {
      if (d.existsSync()) d.deleteSync(recursive: true);
      return Echec<Carte>(
        erreur is FormatException
            ? EchecFormat(message: erreur.message, source: image)
            : EchecFichier(
                message: 'Import de l’image impossible.',
                chemin: image,
                cause: erreur,
                pileAppels: pile,
              ),
      );
    }
  }

  /// Ajoute à [carte] un autre fond, daté de [epoque].
  Future<Result<Carte>> ajouterVersion(
    Carte carte, {
    required String image,
    required Object? epoque,
    String libelle = '',
  }) async {
    final String id = '${DateTime.now().millisecondsSinceEpoch}';
    final String dossier = 'versions/$id';
    try {
      final InfosTuiles tuiles = await decouperEnTuiles(
        image: image,
        dossierCarte: absolu(carte.chemin),
        nomDossier: dossier,
      );
      return await enregistrer(
        carte.copier(
          versions: <VersionCarte>[
            ...carte.versions,
            VersionCarte(
              id: id,
              epoque: epoque,
              tuiles: tuiles,
              libelle: libelle,
            ),
          ],
        ),
      );
    } on Object catch (erreur, pile) {
      final Directory d = Directory(absolu('${carte.chemin}/$dossier'));
      if (d.existsSync()) d.deleteSync(recursive: true);
      return Echec<Carte>(
        EchecFichier(
          message: 'Import de l’image impossible.',
          chemin: image,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  /// Met la carte (tout son dossier) à la corbeille.
  Future<Result<ElementCorbeille>> supprimer(Carte carte) =>
      CorbeilleRepository(racine).jeter(carte.chemin, titre: carte.titre);
}
