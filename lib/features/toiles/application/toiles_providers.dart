import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/toiles/application/generateur_toiles.dart';
import 'package:projet_univers/features/toiles/application/relations_toile_service.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'toiles_providers.g.dart';

/// Service des toiles du coffre ouvert, `null` si aucun coffre.
@riverpod
ToilesService? toilesService(Ref ref) {
  final CoffreOuvert? ouvert = ref.watch(coffreOuvertControleurProvider);
  if (ouvert == null) return null;
  return ToilesService(
    depot: ToileRepository(ouvert.coffre.racine),
    indexeur: IndexeurToiles(ouvert.index),
  );
}

/// Toiles indexées du coffre ouvert, triées par titre, en direct.
@riverpod
Stream<List<ResumeToile>> toilesIndexees(Ref ref) =>
    ref.watch(toilesServiceProvider)?.indexeur.toiles() ??
    Stream<List<ResumeToile>>.value(const <ResumeToile>[]);

/// Toiles où figure la fiche [id] (rétroliens).
@riverpod
Stream<List<ResumeToile>> toilesDeFiche(Ref ref, String id) =>
    ref.watch(toilesServiceProvider)?.indexeur.toilesDeFiche(id) ??
    Stream<List<ResumeToile>>.value(const <ResumeToile>[]);

/// Données des fiches pour leurs cartes sur les toiles.
@riverpod
Stream<List<DonneesCarteFiche>> donneesCartesFiches(Ref ref) =>
    ref.watch(toilesServiceProvider)?.indexeur.donneesFiches() ??
    Stream<List<DonneesCarteFiche>>.value(const <DonneesCarteFiche>[]);

/// Service des relations créées par les flèches (coffre ouvert).
@riverpod
RelationsToileService? relationsToileService(Ref ref) {
  final EntiteService? fiches = ref.watch(entiteServiceProvider);
  return fiches == null ? null : RelationsToileService(fiches);
}

/// Génération de toiles (relations d'une fiche, modèles).
@riverpod
GenerateurToiles? generateurToiles(Ref ref) {
  final ToilesService? t = ref.watch(toilesServiceProvider);
  return t == null ? null : GenerateurToiles(t);
}
