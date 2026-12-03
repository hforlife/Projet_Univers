import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/compteur_mots.dart';
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/manuscrit/domain/journal_ecriture.dart';
import 'package:projet_univers/features/manuscrit/domain/version_chapitre.dart';

/// Réglages et journal d'écriture lus ensemble.
typedef EtatManuscrit = ({ReglagesManuscrit reglages, JournalEcriture journal});

/// Données du manuscrit rangées dans le dossier technique du coffre :
///
/// ```text
/// .univers/manuscrit.json              réglages (titre, auteur,
///                                      objectifs) et journal d'écriture
/// .univers/versions/<chapitre>/        instantanés d'un chapitre
///   versions.json                      liste (date, mots, nom)
///   <horodatage>.md                    texte de l'instantané
/// ```
///
/// Ce sont des fichiers (et non des tables de l'index) : l'index se
/// reconstruit à partir des fiches, pas l'historique. Ils font partie
/// des archives et des sauvegardes du coffre.
class ManuscritRepository {
  const new(this.racine);

  final String racine;

  static const String fichierManuscrit = 'manuscrit.json';
  static const String dossierVersions = 'versions';
  static const String fichierVersions = 'versions.json';

  /// Écart minimal entre deux instantanés automatiques d'un chapitre.
  static const Duration intervalleAuto = Duration(minutes: 15);

  /// Instantanés automatiques gardés par chapitre (les plus anciens
  /// partent ; les instantanés nommés restent).
  static const int autosGardes = 40;

  String get _technique => p.join(racine, StructureCoffre.dossierTechnique);
  String get cheminManuscrit => p.join(_technique, fichierManuscrit);

  /// Une seule écriture à la fois par fichier (enregistrements rapprochés
  /// d'un chapitre).
  static final Map<String, Future<void>> _verrous = <String, Future<void>>{};

  static Future<T> _exclusif<T>(String cle, Future<T> Function() action) {
    final Future<void> avant = _verrous[cle] ?? Future<void>.value();
    final Completer<void> fini = Completer<void>();
    _verrous[cle] = fini.future;
    return avant.then((_) => action()).whenComplete(() {
      fini.complete();
      if (identical(_verrous[cle], fini.future)) _verrous.remove(cle)?.ignore();
    });
  }

  Failure _echec(Object e, StackTrace pile, String chemin, String message) =>
      EchecFichier(
        message: message,
        chemin: chemin,
        cause: e,
        pileAppels: pile,
      );

  // --- Réglages et journal ------------------------------------------------

  Future<Result<EtatManuscrit>> lire() => Result.capturer<EtatManuscrit>(
    _lireBrut,
    versFailure: (Object e, StackTrace s) =>
        _echec(e, s, cheminManuscrit, 'Lecture du manuscrit impossible.'),
  );

  Future<EtatManuscrit> _lireBrut() async {
    final File f = File(cheminManuscrit);
    if (!f.existsSync()) {
      return (
        reglages: const ReglagesManuscrit(),
        journal: const JournalEcriture(),
      );
    }
    final Object? j = jsonDecode(await f.readAsString());
    if (j is! Map<String, Object?>) {
      throw const FormatException('manuscrit.json : objet attendu.');
    }
    return (
      reglages: ReglagesManuscrit.depuisJson(
        (j['reglages'] as Map<String, Object?>?) ?? const <String, Object?>{},
      ),
      journal: JournalEcriture.depuisJson(
        (j['journal'] as Map<String, Object?>?) ?? const <String, Object?>{},
      ),
    );
  }

  /// Lit, transforme puis réécrit `manuscrit.json` (sans écriture si rien
  /// ne change).
  Future<Result<EtatManuscrit>> modifier(
    EtatManuscrit Function(EtatManuscrit etat) transformation,
  ) => Result.capturer<EtatManuscrit>(
    () => _exclusif(cheminManuscrit, () async {
      final EtatManuscrit avant = await _lireBrut();
      final EtatManuscrit apres = transformation(avant);
      if (apres.reglages != avant.reglages || apres.journal != avant.journal) {
        await Directory(_technique).create(recursive: true);
        await EcritureAtomique.ecrireTexte(
          cheminManuscrit,
          const JsonEncoder.withIndent('  ').convert(<String, Object?>{
            'format': 1,
            'reglages': apres.reglages.versJson(),
            'journal': apres.journal.versJson(),
          }),
        );
      }
      return apres;
    }),
    versFailure: (Object e, StackTrace s) =>
        _echec(e, s, cheminManuscrit, 'Écriture du manuscrit impossible.'),
  );

  Future<Result<EtatManuscrit>> enregistrerReglages(ReglagesManuscrit r) =>
      modifier((EtatManuscrit e) => (reglages: r, journal: e.journal));

  /// Le manuscrit tel qu'il est (chemin → mots) : met le journal à jour.
  Future<Result<EtatManuscrit>> synchroniser(
    Map<String, int> mots, {
    DateTime? date,
  }) => modifier(
    (EtatManuscrit e) => (
      reglages: e.reglages,
      journal: e.journal.synchroniser(mots, date ?? DateTime.now()),
    ),
  );

  /// Un chapitre vient d'être enregistré : journal d'écriture, puis
  /// instantané automatique du texte d'avant s'il est temps.
  ///
  /// [avant] : corps lu sur le disque avant l'enregistrement (`null` pour
  /// un chapitre neuf).
  Future<void> chapitreEnregistre({
    required Entite chapitre,
    required String? avant,
    String? ancienChemin,
    DateTime? date,
  }) async {
    final DateTime maintenant = date ?? DateTime.now();
    final int motsAvant = avant == null ? 0 : CompteurMots.compter(avant);
    final int motsApres = CompteurMots.compter(chapitre.corps);
    await modifier(
      (EtatManuscrit e) => (
        reglages: e.reglages,
        journal: e.journal.chapitre(
          chapitre.chemin!,
          ancienChemin: ancienChemin,
          avant: motsAvant,
          apres: motsApres,
          date: maintenant,
        ),
      ),
    );
    if (avant != null && avant.trim().isNotEmpty && avant != chapitre.corps) {
      await versionAuto(cleChapitre(chapitre), avant, date: maintenant);
    }
  }

  // --- Versions -----------------------------------------------------------

  /// Dossier des instantanés d'un chapitre : son identifiant (stable même
  /// s'il est renommé), sinon son chemin.
  static String cleChapitre(Entite chapitre) {
    final String? id = chapitre.id;
    if (id != null && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) return id;
    final String base = (chapitre.chemin ?? chapitre.titre)
        .replaceAll(RegExp(r'\.md$'), '')
        .replaceAll(RegExp('[^A-Za-z0-9À-ÿ_-]+'), '_');
    return 'chemin_$base';
  }

  String _dossier(String cle) => p.join(_technique, dossierVersions, cle);

  Future<Result<List<VersionChapitre>>> versions(String cle) =>
      Result.capturer<List<VersionChapitre>>(
        () => _listeVersions(cle),
        versFailure: (Object e, StackTrace s) =>
            _echec(e, s, _dossier(cle), 'Lecture des versions impossible.'),
      );

  /// Du plus récent au plus ancien.
  Future<List<VersionChapitre>> _listeVersions(String cle) async {
    final File f = File(p.join(_dossier(cle), fichierVersions));
    if (!f.existsSync()) return const <VersionChapitre>[];
    final Object? j = jsonDecode(await f.readAsString());
    final List<VersionChapitre> l = <VersionChapitre>[
      if (j case final List<Object?> liste)
        for (final Object? e in liste)
          if (e case final Map<String, Object?> m)
            VersionChapitre.depuisJson(m),
    ];
    return l..sort(
      (VersionChapitre a, VersionChapitre b) => b.date.compareTo(a.date),
    );
  }

  Future<void> _ecrireListe(String cle, List<VersionChapitre> l) =>
      EcritureAtomique.ecrireTexte(
        p.join(_dossier(cle), fichierVersions),
        const JsonEncoder.withIndent(
          '  ',
        ).convert(<Object?>[for (final VersionChapitre v in l) v.versJson()]),
      );

  Future<Result<String>> lireVersion(String cle, String id) =>
      Result.capturer<String>(
        () => File(p.join(_dossier(cle), '$id.md')).readAsString(),
        versFailure: (Object e, StackTrace s) =>
            _echec(e, s, _dossier(cle), 'Lecture de la version impossible.'),
      );

  /// Prend un instantané de [texte].
  Future<Result<VersionChapitre>> creerVersion(
    String cle,
    String texte, {
    bool auto = false,
    String? libelle,
    DateTime? date,
  }) => Result.capturer<VersionChapitre>(
    () => _exclusif(_dossier(cle), () async {
      final DateTime d = date ?? DateTime.now();
      final List<VersionChapitre> l = <VersionChapitre>[
        ...await _listeVersions(cle),
      ];
      final String base = _horodatage(d);
      String id = base;
      for (int n = 2; l.any((VersionChapitre v) => v.id == id); n++) {
        id = '${base}_$n';
      }
      final VersionChapitre v = VersionChapitre(
        id: id,
        date: d,
        mots: CompteurMots.compter(texte),
        auto: auto,
        libelle: libelle?.trim().isEmpty ?? true ? null : libelle!.trim(),
      );
      await Directory(_dossier(cle)).create(recursive: true);
      await EcritureAtomique.ecrireTexte(
        p.join(_dossier(cle), '$id.md'),
        texte,
      );
      l.insert(0, v);
      // Ne garde que les derniers instantanés automatiques.
      final List<VersionChapitre> autos = <VersionChapitre>[
        for (final VersionChapitre x in l)
          if (x.auto) x,
      ];
      for (final VersionChapitre x in autos.skip(autosGardes)) {
        l.remove(x);
        final File f = File(p.join(_dossier(cle), '${x.id}.md'));
        if (f.existsSync()) await f.delete();
      }
      await _ecrireListe(cle, l);
      return v;
    }),
    versFailure: (Object e, StackTrace s) =>
        _echec(e, s, _dossier(cle), 'Instantané impossible.'),
  );

  /// Instantané automatique de [texte] si le dernier date de plus de
  /// [intervalleAuto] et que le texte a changé depuis.
  Future<VersionChapitre?> versionAuto(
    String cle,
    String texte, {
    DateTime? date,
  }) async {
    final DateTime d = date ?? DateTime.now();
    final List<VersionChapitre> l = await _listeVersions(cle);
    if (l.isNotEmpty) {
      final VersionChapitre derniere = l.first;
      if (d.difference(derniere.date) < intervalleAuto) return null;
      final Result<String> r = await lireVersion(cle, derniere.id);
      if (r.valeurOuNull == texte) return null;
    }
    return (await creerVersion(cle, texte, auto: true, date: d)).valeurOuNull;
  }

  Future<Result<void>> supprimerVersion(String cle, String id) =>
      Result.capturer<void>(
        () => _exclusif(_dossier(cle), () async {
          final List<VersionChapitre> l = <VersionChapitre>[
            ...await _listeVersions(cle),
          ]..removeWhere((VersionChapitre v) => v.id == id);
          final File f = File(p.join(_dossier(cle), '$id.md'));
          if (f.existsSync()) await f.delete();
          await _ecrireListe(cle, l);
        }),
        versFailure: (Object e, StackTrace s) =>
            _echec(e, s, _dossier(cle), 'Suppression impossible.'),
      );

  Future<Result<void>> renommerVersion(String cle, String id, String? nom) =>
      Result.capturer<void>(
        () => _exclusif(_dossier(cle), () async {
          final List<VersionChapitre> l = <VersionChapitre>[
            for (final VersionChapitre v in await _listeVersions(cle))
              if (v.id == id)
                VersionChapitre(
                  id: v.id,
                  date: v.date,
                  mots: v.mots,
                  libelle: nom?.trim().isEmpty ?? true ? null : nom!.trim(),
                )
              else
                v,
          ];
          await _ecrireListe(cle, l);
        }),
        versFailure: (Object e, StackTrace s) =>
            _echec(e, s, _dossier(cle), 'Renommage impossible.'),
      );

  static String _horodatage(DateTime d) {
    String n(int v, [int l = 2]) => v.toString().padLeft(l, '0');
    return '${n(d.year, 4)}${n(d.month)}${n(d.day)}-'
        '${n(d.hour)}${n(d.minute)}${n(d.second)}';
  }
}
