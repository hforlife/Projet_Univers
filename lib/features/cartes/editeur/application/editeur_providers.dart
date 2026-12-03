import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'editeur_providers.g.dart';

/// Packs de tampons : celui de départ et ceux de `Cartes/Packs/`.
@Riverpod(keepAlive: true)
Future<List<PackTampons>> packsTampons(Ref ref) {
  final String? racine = ref.watch(
    carteRepositoryProvider.select((CarteRepository? d) => d?.racine),
  );
  return chargerPacks(bundle: rootBundle, racine: racine);
}
