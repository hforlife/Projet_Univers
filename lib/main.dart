import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  JournalErreurs.installer();
  // Changer de coffre ouvre le nouvel index AVANT de fermer l'ancien
  // (pour garder l'ancien si l'ouverture échoue) : deux IndexCoffre
  // coexistent un instant, sur deux fichiers différents. Sans risque.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // Seule attente avant le premier affichage : la lecture des préférences
  // locales (quelques millisecondes), pour éviter un flash de thème/langue.
  final SharedPreferences preferences = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      child: const ProjetUniversApp(),
    ),
  );
}
