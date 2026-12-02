import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/data/preferences_repository.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'preferences_providers.g.dart';

/// Dépôt des préférences d'interface.
@Riverpod(keepAlive: true)
PreferencesRepository preferencesRepository(Ref ref) =>
    PreferencesRepository(ref.watch(sharedPreferencesProvider));

/// Préférences d'interface courantes (langue, thème, mode).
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

  /// Passe en Mode Simple ou en Mode Avancé.
  Future<Result<void>> changerModeInterface(ModeInterface mode) => _appliquer(
    state.copyWith(modeInterface: mode),
    (PreferencesRepository depot) => depot.enregistrerModeInterface(mode),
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

/// Taille du texte de l'interface (accessibilité), en plus de celle du
/// système : 90 %, 100 %, 115 % ou 130 %.
@Riverpod(keepAlive: true)
class TailleTexte extends _$TailleTexte {
  static const String cle = 'interface.tailleTexte';
  static const List<double> valeurs = <double>[0.9, 1, 1.15, 1.3];

  @override
  double build() {
    final double? v = ref.watch(sharedPreferencesProvider).getDouble(cle);
    return v != null && valeurs.contains(v) ? v : 1;
  }

  Future<void> changer(double v) async {
    state = v;
    try {
      await ref.read(sharedPreferencesProvider).setDouble(cle, v);
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecPreferences(
          message: 'Taille du texte non enregistrée.',
          cle: cle,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}
