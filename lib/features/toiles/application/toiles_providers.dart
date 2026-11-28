import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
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
