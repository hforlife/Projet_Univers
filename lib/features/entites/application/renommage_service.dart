import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:ulid/ulid.dart';

/// Opérations sur le disque utilisées par le renommage (remplaçables dans
/// les tests pour simuler une panne).
abstract interface class EcrivainFichiers {
  Future<void> ecrire(String chemin, String texte);
  Future<void> renommer(String source, String cible);
  Future<void> supprimer(String chemin);
}

class EcrivainFichiersSysteme implements EcrivainFichiers {
  const new();

  @override
  Future<void> ecrire(String chemin, String texte) =>
      File(chemin).writeAsString(texte, flush: true);

  @override
  Future<void> renommer(String source, String cible) async {
    await File(source).rename(cible);
  }

  @override
  Future<void> supprimer(String chemin) async {
    final File f = File(chemin);
    if (f.existsSync()) await f.delete();
  }
}

/// Bilan d'un renommage réussi.
@immutable
class ResultatRenommage {
  const new({
    required this.fiche,
    required this.fichiersModifies,
    required this.liensReecrits,
  });

  /// La fiche renommée, relue à son nouveau chemin.
  final Entite fiche;

  /// Fichiers réécrits (la fiche comprise).
  final int fichiersModifies;
  final int liensReecrits;
}

/// Renommage SÛR d'une fiche : le fichier change de nom et TOUS les liens
/// qui la visaient par son ancien nom sont réécrits, dans tout le coffre.
///
/// Déroulé, en tout ou rien :
/// 1. préparation en mémoire du nouveau texte de chaque fichier concerné
///    (rien n'est encore écrit) ;
/// 2. écriture de chaque nouveau texte dans un fichier temporaire, à côté
///    de sa cible ;
/// 3. remplacement des fichiers par les temporaires, puis renommage de la
///    fiche.
///
/// Si une étape échoue, tout ce qui a été fait est défait : temporaires
/// supprimés, fichiers déjà remplacés restaurés dans leur état d'origine.
class RenommageService {
  const new({
    required this.depot,
    required this.indexeur,
    this.ecrivain = const EcrivainFichiersSysteme(),
    this.toiles,
  });

  final EntiteRepository depot;
  final IndexeurFiches indexeur;
  final EcrivainFichiers ecrivain;

  /// Toiles du coffre : leurs cartes vers la fiche et les `[[liens]]` de
  /// leurs cartes texte sont réécrits DANS LE MÊME tout-ou-rien.
  final ToilesService? toiles;

  Future<Result<ResultatRenommage>> renommer(
    Entite fiche,
    String nouveauTitre,
  ) async {
    final String? chemin = fiche.chemin;
    final String titre = nouveauTitre.trim();
    if (chemin == null) {
      return const Echec<ResultatRenommage>(
        EchecValidation(message: 'Fiche sans chemin.', champ: 'chemin'),
      );
    }
    final String nomFichier = CoffreRepository.nomDeDossier(titre);
    if (titre.isEmpty || nomFichier.isEmpty) {
      return const Echec<ResultatRenommage>(
        EchecValidation(message: 'Titre vide.', champ: 'titre'),
      );
    }
    final String nouveauChemin = p.posix.join(
      p.posix.dirname(chemin),
      '$nomFichier${EntiteRepository.extension}',
    );
    final bool changeDeFichier = nouveauChemin != chemin;
    // Un autre fichier porte déjà ce nom (un simple changement de casse
    // du même fichier est accepté).
    if (changeDeFichier &&
        nouveauChemin.toLowerCase() != chemin.toLowerCase() &&
        File(depot.absolu(nouveauChemin)).existsSync()) {
      return Echec<ResultatRenommage>(
        EchecValidation(
          message: 'Une fiche « $nouveauChemin » existe déjà.',
          champ: 'titre',
        ),
      );
    }

    // 1. Préparation.
    final Result<_Plan> plan = await _preparer(
      fiche: fiche,
      chemin: chemin,
      nouveauTitre: titre,
      nouveauNom: nomFichier,
      nouveauChemin: nouveauChemin,
    );
    if (plan case Echec<_Plan>(:final Failure failure)) {
      return Echec<ResultatRenommage>(failure);
    }
    final _Plan pl = plan.valeurOuNull!;

    // 2 et 3. Écriture en tout ou rien.
    final Failure? echec = await _appliquer(
      pl.ecritures,
      deplacement: changeDeFichier ? (chemin, nouveauChemin) : null,
    );
    if (echec != null) return Echec<ResultatRenommage>(echec);

    // 4. Index (reconstructible : un échec ici est seulement consigné).
    final Result<(Entite, String)> relue = await depot.lire(nouveauChemin);
    await _reindexer(pl.ecritures, chemin, nouveauChemin);
    return relue.map(
      ((Entite, String) r) => ResultatRenommage(
        fiche: r.$1,
        fichiersModifies: pl.ecritures.length,
        liensReecrits: pl.liens,
      ),
    );
  }

  Future<Result<_Plan>> _preparer({
    required Entite fiche,
    required String chemin,
    required String nouveauTitre,
    required String nouveauNom,
    required String nouveauChemin,
  }) async {
    // Lecture de tout le coffre : les liens sont cherchés dans les
    // FICHIERS (source de vérité), pas seulement dans l'index.
    final Map<String, String> textes = <String, String>{};
    final Map<String, Entite?> fiches = <String, Entite?>{};
    try {
      for (final String c in depot.listerFiches()) {
        final String t = await File(depot.absolu(c)).readAsString();
        textes[c] = t;
        fiches[c] = SerialiseurFiche.lire(t, chemin: c).valeurOuNull;
      }
    } on FileSystemException catch (erreur, pile) {
      return Echec<_Plan>(
        EchecFichier(
          message: 'Lecture du coffre impossible : renommage annulé.',
          chemin: erreur.path ?? depot.racine,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }

    // Résolution des noms, comme Obsidian : nom de fichier, puis titre,
    // puis alias, puis chemin (`[[Lieux/Niani]]`).
    final Map<String, String> noms = <String, String>{};
    final List<String> parProfondeur = <String>[...fiches.keys]
      ..sort(
        (String a, String b) =>
            '/'.allMatches(b).length.compareTo('/'.allMatches(a).length),
      );
    for (final String c in parProfondeur) {
      for (final String cle in Wikilien.clesChemin(c)) {
        noms[cle] = c;
      }
    }
    fiches.forEach((String c, Entite? e) {
      for (final String a in e?.alias ?? const <String>[]) {
        noms[Wikilien.normaliser(a)] = c;
      }
    });
    for (final MapEntry<String, Entite?> f in fiches.entries) {
      final Entite? e = f.value;
      if (e != null) noms[Wikilien.normaliser(e.titre)] = f.key;
    }
    for (final String c in fiches.keys) {
      noms[Wikilien.normaliser(p.posix.basenameWithoutExtension(c))] = c;
    }

    // Les liens réécrits sont ceux qui visent CETTE fiche par son ancien
    // titre ou son ancien nom de fichier (un lien via un alias reste
    // valide : l'alias ne change pas).
    final Set<String> anciensNoms = <String>{
      Wikilien.normaliser(fiche.titre),
      Wikilien.normaliser(p.posix.basenameWithoutExtension(chemin)),
    };
    final Set<String> anciensChemins = Wikilien.clesChemin(chemin).toSet();
    final List<String> nouveauxSegments =
        (nouveauChemin.endsWith('.md')
                ? nouveauChemin.substring(0, nouveauChemin.length - 3)
                : nouveauChemin)
            .split('/');
    String? cibleDe(LienTrouve l) {
      final String n = Wikilien.cleCible(l.cible);
      if (noms[n] != chemin) return null;
      if (anciensNoms.contains(n)) return nouveauNom;
      if (anciensChemins.contains(n)) {
        // Lien par chemin : même nombre de dossiers, nouveau nom.
        final int k = n.split('/').length;
        return nouveauxSegments.sublist(nouveauxSegments.length - k).join('/');
      }
      return null;
    }

    final List<_Ecriture> ecritures = <_Ecriture>[];
    int liens = 0;
    for (final MapEntry<String, String> f in textes.entries) {
      final Entite? e = fiches[f.key];
      final bool estLaFiche = f.key == chemin;
      String nouveau;
      int n = 0;
      if (e == null) {
        // Fichier illisible (YAML invalide) : réécriture du texte seul.
        (nouveau, n) = Wikilien.reecrire(f.value, cibleDe);
      } else {
        final (Map<String, Object?> donnees, int nDonnees) = _reecrireValeurs(
          e.donnees,
          cibleDe,
        );
        final (String corps, int nCorps) = Wikilien.reecrire(e.corps, cibleDe);
        n = nDonnees + nCorps;
        Entite modifiee = Entite(
          donnees: donnees,
          corps: corps,
          chemin: estLaFiche ? nouveauChemin : f.key,
          source: e.source,
        );
        if (estLaFiche) modifiee = modifiee.avecTitre(nouveauTitre);
        nouveau = SerialiseurFiche.ecrire(modifiee);
      }
      liens += n;
      if (nouveau != f.value) {
        ecritures.add(
          _Ecriture(chemin: f.key, ancien: f.value, nouveau: nouveau),
        );
      }
    }
    // Toiles : cartes vers la fiche, liens des cartes texte.
    final ToilesService? t = toiles;
    if (t != null) {
      for (final ReecritureToile r in await t.preparerDeplacement(
        chemin,
        nouveauChemin,
        cibleDe: cibleDe,
      )) {
        ecritures.add(
          _Ecriture(
            chemin: r.chemin,
            ancien: r.ancien,
            nouveau: r.nouveau,
            toile: true,
          ),
        );
      }
    }
    return Succes<_Plan>(_Plan(ecritures: ecritures, liens: liens));
  }

  /// Réécrit les liens contenus dans les chaînes du front-matter (champs
  /// `"[[Nom]]"`, relations…), à toute profondeur.
  static (Map<String, Object?>, int) _reecrireValeurs(
    Map<String, Object?> donnees,
    String? Function(LienTrouve) cibleDe,
  ) {
    int total = 0;
    Object? visiter(Object? v) {
      switch (v) {
        case final String s:
          final (String r, int n) = Wikilien.reecrire(s, cibleDe);
          total += n;
          return r;
        case final List<Object?> l:
          return <Object?>[for (final Object? e in l) visiter(e)];
        case final Map<String, Object?> m:
          return <String, Object?>{
            for (final MapEntry<String, Object?> e in m.entries)
              e.key: visiter(e.value),
          };
        default:
          return v;
      }
    }

    final Map<String, Object?> resultat = <String, Object?>{
      for (final MapEntry<String, Object?> e in donnees.entries)
        e.key: visiter(e.value),
    };
    return (resultat, total);
  }

  /// Écrit le plan en tout ou rien ; renvoie l'échec éventuel.
  Future<Failure?> _appliquer(
    List<_Ecriture> ecritures, {
    required (String, String)? deplacement,
  }) async {
    final Map<_Ecriture, String> temporaires = <_Ecriture, String>{};
    final List<_Ecriture> remplaces = <_Ecriture>[];

    Future<void> nettoyerTemporaires() async {
      for (final String t in temporaires.values) {
        try {
          await ecrivain.supprimer(t);
        } on Object {
          // Fichier caché, sans effet sur le coffre.
        }
      }
    }

    Future<void> restaurer() async {
      for (final _Ecriture e in remplaces.reversed) {
        try {
          await EcritureAtomique.ecrireTexte(depot.absolu(e.chemin), e.ancien);
        } on Object catch (erreur, pile) {
          JournalErreurs.consigner(
            EchecFichier(
              message: 'Restauration impossible après un renommage échoué.',
              chemin: e.chemin,
              cause: erreur,
              pileAppels: pile,
            ),
          );
        }
      }
    }

    Failure echec(Object erreur, StackTrace pile, String chemin) =>
        EchecFichier(
          message: 'Renommage annulé : aucun fichier n’a été modifié.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        );

    // Étape 2 : temporaires.
    for (final _Ecriture e in ecritures) {
      final String cible = depot.absolu(e.chemin);
      final String temporaire = p.join(
        p.dirname(cible),
        '${EcritureAtomique.prefixeTemporaire}${Ulid()}.tmp',
      );
      try {
        temporaires[e] = temporaire;
        await ecrivain.ecrire(temporaire, e.nouveau);
      } on Object catch (erreur, pile) {
        await nettoyerTemporaires();
        return echec(erreur, pile, e.chemin);
      }
    }

    // Étape 3 : remplacements, puis renommage de la fiche.
    for (final _Ecriture e in ecritures) {
      try {
        await ecrivain.renommer(temporaires[e]!, depot.absolu(e.chemin));
        remplaces.add(e);
      } on Object catch (erreur, pile) {
        await restaurer();
        await nettoyerTemporaires();
        return echec(erreur, pile, e.chemin);
      }
    }
    if (deplacement case (final String de, final String vers)) {
      try {
        await ecrivain.renommer(depot.absolu(de), depot.absolu(vers));
      } on Object catch (erreur, pile) {
        await restaurer();
        return echec(erreur, pile, de);
      }
    }
    return null;
  }

  Future<void> _reindexer(
    List<_Ecriture> ecritures,
    String ancienChemin,
    String nouveauChemin,
  ) async {
    try {
      final Set<String> chemins = <String>{
        for (final _Ecriture e in ecritures)
          if (e.chemin != ancienChemin && !e.toile) e.chemin,
        nouveauChemin,
      };
      await toiles?.synchroniserChemins(<String>[
        for (final _Ecriture e in ecritures)
          if (e.toile) e.chemin,
      ]);
      final List<FicheAIndexer> lot = <FicheAIndexer>[];
      for (final String c in chemins) {
        final Result<(Entite, String)> r = await depot.lire(c);
        if (r case Succes<(Entite, String)>(
          valeur: (final Entite e, final String t),
        )) {
          lot.add((entite: e, texte: t, modifieLe: null));
        }
      }
      await indexeur.indexerLot(lot);
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecIndex(
          message: 'Réindexation après renommage impossible.',
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}

class _Ecriture {
  new({
    required this.chemin,
    required this.ancien,
    required this.nouveau,
    this.toile = false,
  });

  /// Chemin relatif ACTUEL du fichier.
  final String chemin;
  final String ancien;
  final String nouveau;

  /// Fichier `.canvas` (réindexé comme une toile).
  final bool toile;
}

class _Plan {
  new({required this.ecritures, required this.liens});

  final List<_Ecriture> ecritures;
  final int liens;
}
