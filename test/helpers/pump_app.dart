import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/sauvegardes/application/sauvegardes_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watcher/watcher.dart';

import 'plateforme_factice.dart';

/// Monte l'application complète avec des préférences en mémoire.
///
/// Renvoie le conteneur Riverpod pour inspecter l'état dans les tests.
Future<ProviderContainer> monterApp(
  WidgetTester tester, {
  Map<String, Object> preferencesInitiales = const <String, Object>{},
  PlateformeCoffres? plateforme,
  List<Override> overrides = const <Override>[],
}) async {
  SharedPreferences.setMockInitialValues(preferencesInitiales);
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final ProviderContainer conteneur = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      // Jamais de vrai dialogue ni de path_provider dans les tests.
      plateformeCoffresProvider.overrideWithValue(
        plateforme ?? PlateformeFactice(dossierParDefaut: '/coffres-test'),
      ),
      // Pas de vraie surveillance de fichiers sous la fausse horloge.
      fabriqueSurveillanceProvider.overrideWithValue(
        (String _) => const Stream<WatchEvent>.empty(),
      ),
      // Ni sauvegarde automatique (minuteurs) ni compression en isolate.
      reglageSauvegardeAutoProvider.overrideWithValue(null),
      ...overrides,
    ],
  );
  addTearDown(conteneur.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: conteneur,
      child: const ProjetUniversApp(),
    ),
  );
  await tester.pumpAndSettle();
  return conteneur;
}

/// Raccourci : le [MaterialApp] monté.
MaterialApp materialApp(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp));
