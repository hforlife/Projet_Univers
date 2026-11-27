import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Monte l'application complète avec des préférences en mémoire.
///
/// Renvoie le conteneur Riverpod pour inspecter l'état dans les tests.
Future<ProviderContainer> monterApp(
  WidgetTester tester, {
  Map<String, Object> preferencesInitiales = const <String, Object>{},
}) async {
  SharedPreferences.setMockInitialValues(preferencesInitiales);
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final ProviderContainer conteneur = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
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
