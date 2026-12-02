import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Clés de stockage des préférences.
abstract final class ClesPreferences {
  static const String langue = 'interface.langue';
  static const String modeTheme = 'interface.theme';
  static const String modeInterface = 'interface.mode';
}

/// Lecture et écriture des préférences d'interface.
class PreferencesRepository {
  new(this._stockage);

  final SharedPreferences _stockage;

  /// Lit les préférences enregistrées.
  ///
  /// Une valeur absente ou inconnue (ancienne version, fichier modifié à la
  /// main) est remplacée par la valeur par défaut : ce n'est pas une erreur.
  PreferencesApp lire() => PreferencesApp(
    langue:
        LangueApp.depuisCode(_stockage.getString(ClesPreferences.langue)) ??
        LangueApp.parDefaut,
    modeTheme:
        ModeTheme.depuisCode(_stockage.getString(ClesPreferences.modeTheme)) ??
        ModeTheme.parDefaut,
    modeInterface:
        ModeInterface.depuisCode(
          _stockage.getString(ClesPreferences.modeInterface),
        ) ??
        ModeInterface.parDefaut,
  );

  /// Enregistre la langue choisie.
  Future<Result<void>> enregistrerLangue(LangueApp langue) =>
      _ecrire(ClesPreferences.langue, langue.code);

  /// Enregistre le thème choisi.
  Future<Result<void>> enregistrerModeTheme(ModeTheme mode) =>
      _ecrire(ClesPreferences.modeTheme, mode.code);

  /// Enregistre le mode d'interface (simple ou avancé).
  Future<Result<void>> enregistrerModeInterface(ModeInterface mode) =>
      _ecrire(ClesPreferences.modeInterface, mode.code);

  Future<Result<void>> _ecrire(String cle, String valeur) async {
    final Result<bool> resultat = await Result.capturer<bool>(
      () => _stockage.setString(cle, valeur),
      versFailure: (Object erreur, StackTrace pile) => EchecPreferences(
        message: 'Écriture de la préférence « $cle » impossible.',
        cle: cle,
        cause: erreur,
        pileAppels: pile,
      ),
    );
    return switch (resultat) {
      Succes<bool>(valeur: true) => succesVide,
      Succes<bool>(valeur: false) => Echec<void>(
        EchecPreferences(
          message: 'La plateforme a refusé la préférence « $cle ».',
          cle: cle,
        ),
      ),
      Echec<bool>(:final Failure failure) => Echec<void>(failure),
    };
  }
}
