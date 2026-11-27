import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'shared_preferences_provider.g.dart';

/// Instance de [SharedPreferences], chargée une fois dans `main()`.
///
/// Ce provider DOIT être surchargé dans le `ProviderScope` racine
/// (et dans les tests). L'erreur levée sinon est volontaire : elle
/// signale une erreur de câblage, pas un cas d'exécution normal.
@Riverpod(keepAlive: true)
SharedPreferences sharedPreferences(Ref ref) => throw UnimplementedError(
  'sharedPreferencesProvider doit être surchargé dans le ProviderScope.',
);
