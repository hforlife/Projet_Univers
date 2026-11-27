import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/data/preferences_repository.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'preferences_providers.g.dart';

/// Dépôt des préférences d'interface.
@Riverpod(keepAlive: true)
PreferencesRepository preferencesRepository(Ref ref) =>
    PreferencesRepository(ref.watch(sharedPreferencesProvider));

/// Préférences d'interface courantes (langue, thème).
///
/// Les changements sont appliqués immédiatement puis enregistrés. Si
/// l'enregistrement échoue, l'état revient à la valeur précédente et
/// l'échec est renvoyé à l'appelant pour qu'il l'affiche.
@Riverpod(keepAlive: true)
class PreferencesControleur extends _$PreferencesControleur {
  @override
  PreferencesApp build() => ref.watch(preferencesRepositoryProvider).lire();

  /// Change la langue de l'interface.
  Future<Result<void>> changerLangue(LangueApp langue) => _appliquer(
    state.copyWith(langue: langue),
    (PreferencesRepository depot) => depot.enregistrerLangue(langue),
  );

  /// Change le thème de l'interface.
  Future<Result<void>> changerModeTheme(ModeTheme mode) => _appliquer(
    state.copyWith(modeTheme: mode),
    (PreferencesRepository depot) => depot.enregistrerModeTheme(mode),
  );

  Future<Result<void>> _appliquer(
    PreferencesApp nouvelEtat,
    Future<Result<void>> Function(PreferencesRepository depot) enregistrer,
  ) async {
    final PreferencesApp precedent = state;
    state = nouvelEtat;
    final Result<void> resultat = await enregistrer(
      ref.read(preferencesRepositoryProvider),
    );
    if (resultat case Echec<void>(:final Failure failure)) {
      JournalErreurs.consigner(failure);
      state = precedent;
    }
    return resultat;
  }
}
