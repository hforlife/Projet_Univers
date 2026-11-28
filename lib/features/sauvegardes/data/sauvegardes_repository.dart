import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/sauvegardes/domain/sauvegarde.dart';
import 'package:ulid/ulid.dart';

/// Sauvegardes horodatées d'un coffre, dans `.univers/sauvegardes/`.
///
/// Chaque sauvegarde est un ZIP complet du coffre (mêmes règles que
/// l'export : sans l'index, reconstructible, ni les sauvegardes
/// précédentes). Seules les [conservees] plus récentes sont gardées.
class SauvegardesRepository {
  new(
    this.racine, {
    this.conservees = 10,
    DateTime Function()? horloge,
    this.dansIsolate = true,
  }) : _horloge = horloge ?? DateTime.now;

  final String racine;
  final int conservees;
  final DateTime Function() _horloge;

  /// Compresse dans un isolate (l'interface ne gèle pas).
  final bool dansIsolate;

  String get dossier => StructureCoffre.cheminSauvegardes(racine);

  /// Sauvegardes, de la plus récente à la plus ancienne.
  List<Sauvegarde> lister() {
    final Directory d = Directory(dossier);
    if (!d.existsSync()) return const <Sauvegarde>[];
    final List<Sauvegarde> liste = <Sauvegarde>[
      for (final File f in d.listSync().whereType<File>())
        if (Sauvegarde.analyser(p.basename(f.path)) case (
          final DateTime date,
          final MotifSauvegarde motif,
        ))
          Sauvegarde(
            chemin: f.path,
            date: date,
            motif: motif,
            taille: f.lengthSync(),
          ),
    ];
    return liste..sort((Sauvegarde a, Sauvegarde b) {
      final int c = b.date.compareTo(a.date);
      return c != 0 ? c : p.basename(b.chemin).compareTo(p.basename(a.chemin));
    });
  }

  /// Crée une sauvegarde maintenant, puis supprime les plus anciennes.
  Future<Result<Sauvegarde>> creer({
    MotifSauvegarde motif = MotifSauvegarde.manuelle,
  }) async {
    final DateTime date = _horloge();
    // Début réel de la sauvegarde, à la microseconde : un fichier modifié
    // après lui déclenchera la suivante (voir [modifieDepuis]).
    final DateTime debut = DateTime.now();
    await Directory(dossier).create(recursive: true);
    String nom = Sauvegarde.nomFichier(date, motif);
    for (int n = 2; File(p.join(dossier, nom)).existsSync(); n++) {
      nom = Sauvegarde.nomFichier(date, motif, numero: n);
    }
    final String destination = p.join(dossier, nom);
    final String r = racine;
    final Result<String> resultat = dansIsolate
        ? await Isolate.run(
            () => const ArchiveCoffre().exporter(
              racine: r,
              destination: destination,
            ),
          )
        : await const ArchiveCoffre().exporter(
            racine: r,
            destination: destination,
          );
    switch (resultat) {
      case Succes<String>():
        File(destination).setLastModifiedSync(debut);
        elaguer();
        return Succes<Sauvegarde>(
          Sauvegarde(
            chemin: destination,
            date: Sauvegarde.analyser(nom)!.$1,
            motif: motif,
            taille: File(destination).lengthSync(),
          ),
        );
      case Echec<String>(:final Failure failure):
        return Echec<Sauvegarde>(failure);
    }
  }

  /// Sauvegarde automatique : seulement si le coffre a changé depuis la
  /// dernière sauvegarde (ou s'il n'y en a aucune). `null` sinon.
  Future<Result<Sauvegarde?>> sauvegarderSiModifie() async {
    final List<Sauvegarde> liste = lister();
    if (liste.isNotEmpty &&
        !modifieDepuis(File(liste.first.chemin).lastModifiedSync())) {
      return const Succes<Sauvegarde?>(null);
    }
    return (await creer(motif: MotifSauvegarde.automatique))
        .map((Sauvegarde s) => s);
  }

  /// Vrai si un fichier ou un dossier du coffre a été modifié après
  /// [date] (un fichier supprimé modifie son dossier). L'index, les
  /// sauvegardes et le dossier technique lui-même ne comptent pas.
  ///
  /// Une sauvegarde porte comme date de modification l'instant où elle a
  /// COMMENCÉ : c'est la date à passer ici.
  bool modifieDepuis(DateTime date) {
    final DateTime seuil = date;
    bool parcourir(Directory d) {
      for (final FileSystemEntity e in d.listSync(followLinks: false)) {
        final String relatif = p
            .split(p.relative(e.path, from: racine))
            .join('/');
        if (ArchiveCoffre.estExclu(relatif) ||
            _estDossierSauvegardes(relatif)) {
          continue;
        }
        if (e is Directory) {
          final bool technique = relatif == StructureCoffre.dossierTechnique;
          if (!technique && e.statSync().modified.isAfter(seuil)) {
            return true;
          }
          if (parcourir(e)) return true;
        } else if (e is File && e.statSync().modified.isAfter(seuil)) {
          return true;
        }
      }
      return false;
    }

    final Directory r = Directory(racine);
    if (!r.existsSync()) return false;
    if (r.statSync().modified.isAfter(seuil)) return true;
    return parcourir(r);
  }

  /// Garde les [conservees] sauvegardes les plus récentes.
  void elaguer() {
    final List<Sauvegarde> liste = lister();
    for (final Sauvegarde s in liste.skip(conservees)) {
      try {
        File(s.chemin).deleteSync();
      } on FileSystemException {
        // Réessayé à la prochaine sauvegarde.
      }
    }
  }

  /// Remet le coffre dans l'état de [sauvegarde].
  ///
  /// 1. l'archive est extraite à part (rien n'est encore touché) ;
  /// 2. l'état actuel est sauvegardé (motif « avant restauration ») :
  ///    une restauration se défait en restaurant cette sauvegarde ;
  /// 3. les fichiers absents de l'archive sont supprimés, les autres
  ///    remplacés (renommages, sur le même disque).
  ///
  /// L'index n'est pas touché : il faut ensuite resynchroniser le coffre
  /// (rouvrir). Renvoie la sauvegarde « avant restauration ».
  Future<Result<Sauvegarde>> restaurer(Sauvegarde sauvegarde) async {
    final String extraction = p.join(
      StructureCoffre.cheminTechnique(racine),
      '${EcritureAtomique.prefixeTemporaire}${Ulid()}',
    );
    final Result<String> extrait = await const ArchiveCoffre().extraire(
      zip: sauvegarde.chemin,
      dossier: extraction,
    );
    if (extrait case Echec<String>(:final Failure failure)) {
      return Echec<Sauvegarde>(failure);
    }
    try {
      final Result<Sauvegarde> avant = await creer(
        motif: MotifSauvegarde.avantRestauration,
      );
      if (avant case Echec<Sauvegarde>()) return avant;

      final Set<String> restaures = _fichiers(extraction);
      for (final String rel in _fichiers(racine).difference(restaures)) {
        await File(_absolu(racine, rel)).delete();
      }
      for (final String rel in restaures) {
        final String cible = _absolu(racine, rel);
        await Directory(p.dirname(cible)).create(recursive: true);
        await File(_absolu(extraction, rel)).rename(cible);
      }
      return avant;
    } on Object catch (erreur, pile) {
      return Echec<Sauvegarde>(
        EchecFichier(
          message: 'Restauration de la sauvegarde impossible.',
          chemin: sauvegarde.chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    } finally {
      final Directory d = Directory(extraction);
      try {
        if (d.existsSync()) d.deleteSync(recursive: true);
      } on FileSystemException {
        // Dossier temporaire caché, ignoré partout.
      }
    }
  }

  static bool _estDossierSauvegardes(String relatif) =>
      relatif ==
      '${StructureCoffre.dossierTechnique}/${StructureCoffre.dossierSauvegardes}';

  static String _absolu(String base, String relatif) =>
      p.joinAll(<String>[base, ...relatif.split('/')]);

  /// Fichiers (relatifs, avec `/`) que contient une sauvegarde de [base].
  static Set<String> _fichiers(String base) => <String>{
    for (final FileSystemEntity e in Directory(
      base,
    ).listSync(recursive: true, followLinks: false))
      if (e is File)
        if (p.split(p.relative(e.path, from: base)).join('/')
            case final String rel when !ArchiveCoffre.estExclu(rel))
          rel,
  };
}
