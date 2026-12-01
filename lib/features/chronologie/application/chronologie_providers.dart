import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/chronologie/application/frise_service.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'chronologie_providers.g.dart';

/// Écritures de la frise ; `null` sans coffre ouvert.
@riverpod
FriseService? friseService(Ref ref) {
  final EntiteService? fiches = ref.watch(entiteServiceProvider);
  return fiches == null
      ? null
      : FriseService(
          fiches: fiches,
          calendriers: ref.watch(catalogueCalendriersProvider),
        );
}
