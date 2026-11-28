import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/sauvegardes/data/sauvegardes_repository.dart';
import 'package:projet_univers/features/sauvegardes/domain/sauvegarde.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sauvegardes_providers.g.dart';

/// Nombre de sauvegardes conservées par coffre.
const int sauvegardesConservees = 10;

/// Sauvegardes du coffre ouvert, `null` si aucun coffre n'est ouvert.
@riverpod
SauvegardesRepository? sauvegardesRepository(Ref ref) {
  final String? racine = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.racine,
    ),
  );
  return racine == null ? null : SauvegardesRepository(racine);
}

/// Réglage de la sauvegarde automatique : premier passage peu après
/// l'ouverture du coffre, puis à intervalle régulier. `null` la
/// désactive (tests).
@Riverpod(keepAlive: true)
({Duration premiere, Duration intervalle})? reglageSauvegardeAuto(Ref ref) => (
  premiere: const Duration(seconds: 20),
  intervalle: const Duration(minutes: 10),
);

/// Liste des sauvegardes du coffre ouvert et actions associées.
@riverpod
class ListeSauvegardes extends _$ListeSauvegardes {
  @override
  List<Sauvegarde> build() =>
      ref.watch(sauvegardesRepositoryProvider)?.lister() ??
      const <Sauvegarde>[];

  SauvegardesRepository? get _depot => ref.read(sauvegardesRepositoryProvider);

  void actualiser() => state = _depot?.lister() ?? const <Sauvegarde>[];

  /// Sauvegarde manuelle.
  Future<Result<Sauvegarde>> creer() async {
    final SauvegardesRepository? depot = _depot;
    if (depot == null) return _aucunCoffre<Sauvegarde>();
    final Result<Sauvegarde> r = await depot.creer();
    if (r case Echec<Sauvegarde>(:final Failure failure)) {
      JournalErreurs.consigner(failure);
    }
    if (ref.mounted) actualiser();
    return r;
  }

  /// Restaure [sauvegarde] puis rouvre le coffre (configuration relue,
  /// index resynchronisé). Les onglets sont fermés avant, pour que leurs
  /// frappes en attente soient enregistrées puis sauvegardées.
  Future<Result<Sauvegarde>> restaurer(Sauvegarde sauvegarde) async {
    final SauvegardesRepository? depot = _depot;
    if (depot == null) return _aucunCoffre<Sauvegarde>();
    ref.read(ongletsProvider.notifier).toutFermer();
    // Laisser les fiches fermées écrire leurs dernières frappes.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final Result<Sauvegarde> r = await depot.restaurer(sauvegarde);
    switch (r) {
      case Succes<Sauvegarde>():
        final Result<CoffreOuvert> rouvert = await ref
            .read(coffreOuvertControleurProvider.notifier)
            .ouvrir(depot.racine);
        if (rouvert case Echec<CoffreOuvert>(:final Failure failure)) {
          return Echec<Sauvegarde>(failure);
        }
      case Echec<Sauvegarde>(:final Failure failure):
        JournalErreurs.consigner(failure);
    }
    if (ref.mounted) actualiser();
    return r;
  }

  static Echec<T> _aucunCoffre<T>() =>
      Echec<T>(const EchecValidation(message: 'Aucun coffre ouvert.'));
}

/// Sauvegarde automatique du coffre ouvert, tant que l'espace de travail
/// l'écoute : une archive horodatée si le coffre a changé depuis la
/// précédente. Renvoie vrai si elle est active.
@riverpod
bool sauvegardeAutomatique(Ref ref) {
  final SauvegardesRepository? depot = ref.watch(sauvegardesRepositoryProvider);
  final ({Duration premiere, Duration intervalle})? reglage = ref.watch(
    reglageSauvegardeAutoProvider,
  );
  if (depot == null || reglage == null) return false;

  bool enCours = false;
  Future<void> passer() async {
    if (enCours) return;
    enCours = true;
    try {
      final Result<Sauvegarde?> r = await depot.sauvegarderSiModifie();
      switch (r) {
        case Succes<Sauvegarde?>(valeur: final Sauvegarde _):
          if (ref.mounted) ref.invalidate(listeSauvegardesProvider);
        case Succes<Sauvegarde?>():
          break;
        case Echec<Sauvegarde?>(:final Failure failure):
          JournalErreurs.consigner(failure);
      }
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecFichier(
          message: 'Sauvegarde automatique impossible.',
          chemin: depot.dossier,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    } finally {
      enCours = false;
    }
  }

  Timer? periodique;
  final Timer premier = Timer(reglage.premiere, () {
    unawaited(passer());
    periodique = Timer.periodic(reglage.intervalle, (_) => unawaited(passer()));
  });
  ref.onDispose(() {
    premier.cancel();
    periodique?.cancel();
  });
  return true;
}
