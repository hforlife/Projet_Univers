import 'dart:async';

import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffre_service.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/coffres_recents_repository.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre_recent.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'coffres_providers.g.dart';

/// Dialogues et emplacements propres à la plateforme.
@Riverpod(keepAlive: true)
PlateformeCoffres plateformeCoffres(Ref ref) =>
    const PlateformeCoffresSysteme();

@Riverpod(keepAlive: true)
CoffreRepository coffreRepository(Ref ref) => const CoffreRepository();

@Riverpod(keepAlive: true)
CoffresRecentsRepository coffresRecentsRepository(Ref ref) =>
    CoffresRecentsRepository(ref.watch(sharedPreferencesProvider));

@Riverpod(keepAlive: true)
CoffreService coffreService(Ref ref) => CoffreService(
  depot: ref.watch(coffreRepositoryProvider),
  archive: const ArchiveCoffre(),
);

/// Coffres récents, du plus récent au plus ancien.
@Riverpod(keepAlive: true)
class CoffresRecents extends _$CoffresRecents {
  @override
  List<CoffreRecent> build() =>
      ref.watch(coffresRecentsRepositoryProvider).lire();

  /// Place un coffre en tête de liste. Un échec n'empêche pas d'utiliser
  /// le coffre : il est seulement consigné.
  Future<void> memoriser(CoffreRecent recent) async {
    final Result<List<CoffreRecent>> r = await ref
        .read(coffresRecentsRepositoryProvider)
        .memoriser(recent);
    _appliquer(r);
  }

  /// Retire un coffre de la liste (le dossier n'est pas supprimé).
  Future<void> oublier(String racine) async {
    final Result<List<CoffreRecent>> r = await ref
        .read(coffresRecentsRepositoryProvider)
        .oublier(racine);
    _appliquer(r);
  }

  void _appliquer(Result<List<CoffreRecent>> resultat) {
    switch (resultat) {
      case Succes<List<CoffreRecent>>(:final List<CoffreRecent> valeur):
        state = valeur;
      case Echec<List<CoffreRecent>>(:final Failure failure):
        JournalErreurs.consigner(failure);
    }
  }
}

/// Coffre ouvert (un seul à la fois), `null` si aucun.
@Riverpod(keepAlive: true)
class CoffreOuvertControleur extends _$CoffreOuvertControleur {
  /// Copie de l'état, lisible dans `onDispose` (Riverpod y interdit
  /// l'accès à `state`).
  CoffreOuvert? _courant;

  @override
  CoffreOuvert? build() {
    ref.onDispose(() {
      final CoffreOuvert? ouvert = _courant;
      if (ouvert != null) unawaited(ouvert.fermer());
    });
    return null;
  }

  void _definir(CoffreOuvert? ouvert) {
    _courant = ouvert;
    state = ouvert;
  }

  CoffreService get _service => ref.read(coffreServiceProvider);

  /// Crée un coffre et l'ouvre.
  Future<Result<CoffreOuvert>> creer(DemandeCreationCoffre demande) async =>
      await _remplacer(await _service.creer(demande));

  /// Ouvre le coffre du dossier [racine] (l'initialise si besoin).
  Future<Result<CoffreOuvert>> ouvrir(String racine) async =>
      await _remplacer(await _service.ouvrir(racine));

  /// Importe un ZIP dans [dossierParent] puis l'ouvre.
  Future<Result<CoffreOuvert>> importerZip({
    required String zip,
    required String dossierParent,
  }) async => await _remplacer(
    await _service.importerZip(zip: zip, dossierParent: dossierParent),
  );

  /// Exporte le coffre ouvert vers [destination].
  Future<Result<String>> exporterZip(String destination) async {
    final CoffreOuvert? ouvert = state;
    if (ouvert == null) {
      return const Echec<String>(
        EchecValidation(message: 'Aucun coffre ouvert à exporter.'),
      );
    }
    final Result<String> r = await _service.exporterZip(
      ouvert,
      destination: destination,
    );
    if (r case Echec<String>(:final Failure failure)) {
      JournalErreurs.consigner(failure);
    }
    return r;
  }

  /// Modifie `config.json` du coffre ouvert (types et champs
  /// personnalisés…). L'index reste ouvert.
  Future<Result<CoffreOuvert>> modifierConfig(
    ConfigCoffre Function(ConfigCoffre actuelle) modification,
  ) async {
    final CoffreOuvert? ouvert = state;
    if (ouvert == null) {
      return const Echec<CoffreOuvert>(
        EchecValidation(message: 'Aucun coffre ouvert.'),
      );
    }
    final Coffre modifie = Coffre(
      racine: ouvert.coffre.racine,
      config: modification(ouvert.coffre.config),
    );
    final Result<Coffre> r = await ref
        .read(coffreRepositoryProvider)
        .enregistrerConfig(modifie);
    switch (r) {
      case Succes<Coffre>(:final Coffre valeur):
        final CoffreOuvert nouveau = ouvert.avecCoffre(valeur);
        _definir(nouveau);
        return Succes<CoffreOuvert>(nouveau);
      case Echec<Coffre>(:final Failure failure):
        JournalErreurs.consigner(failure);
        return Echec<CoffreOuvert>(failure);
    }
  }

  /// Ferme le coffre ouvert (l'index est refermé proprement).
  Future<void> fermer() async {
    final CoffreOuvert? ouvert = state;
    _definir(null);
    await ouvert?.fermer();
  }

  Future<Result<CoffreOuvert>> _remplacer(Result<CoffreOuvert> resultat) async {
    switch (resultat) {
      case Succes<CoffreOuvert>(valeur: final CoffreOuvert nouveau):
        final CoffreOuvert? ancien = state;
        _definir(nouveau);
        await ancien?.fermer();
        await ref
            .read(coffresRecentsProvider.notifier)
            .memoriser(
              CoffreRecent(
                racine: nouveau.coffre.racine,
                nom: nouveau.coffre.nom,
                ouvertLe: DateTime.now(),
              ),
            );
      case Echec<CoffreOuvert>(:final Failure failure):
        JournalErreurs.consigner(failure);
    }
    return resultat;
  }
}
