import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'corbeille_providers.g.dart';

/// Corbeille du coffre ouvert, `null` si aucun coffre n'est ouvert.
@riverpod
CorbeilleRepository? corbeille(Ref ref) {
  final String? racine = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.racine,
    ),
  );
  return racine == null ? null : CorbeilleRepository(racine);
}

/// Contenu de la corbeille, les éléments de plus de 30 jours effacés
/// d'abord.
@riverpod
Future<List<ElementCorbeille>> elementsCorbeille(Ref ref) async {
  final CorbeilleRepository? c = ref.watch(corbeilleProvider);
  if (c == null) return const <ElementCorbeille>[];
  await c.purger();
  return await c.lister();
}

/// Efface, une fois par ouverture du coffre, les éléments de plus de
/// 30 jours (écouté par l'espace de travail).
@Riverpod(keepAlive: true)
Future<int> purgeCorbeille(Ref ref) async {
  final CorbeilleRepository? c = ref.watch(corbeilleProvider);
  return c == null ? 0 : await c.purger();
}
