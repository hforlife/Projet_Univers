import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Thèmes Material 3 de l'application.
///
/// Les thèmes sont construits une seule fois (champs `final` statiques)
/// pour ne pas refaire ce calcul à chaque reconstruction de l'appli.
abstract final class ThemeApp {
  /// Thème sombre (thème par défaut).
  static final ThemeData sombre = _construire(Brightness.dark);

  /// Thème clair.
  static final ThemeData clair = _construire(Brightness.light);

  static ThemeData _construire(Brightness luminosite) {
    final ColorScheme schema = ColorScheme.fromSeed(
      seedColor: JetonsDesign.couleurGraine,
      brightness: luminosite,
    );
    final CouleursEntite couleursEntite = switch (luminosite) {
      Brightness.dark => CouleursEntite.sombre(),
      Brightness.light => CouleursEntite.clair(),
    };
    final RoundedRectangleBorder formeMoyenne = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Rayons.moyen),
    );

    return ThemeData(
      colorScheme: schema,
      scaffoldBackgroundColor: schema.surface,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      extensions: <ThemeExtension<dynamic>>[couleursEntite],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: schema.surface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: schema.surfaceContainerLow,
        shape: formeMoyenne,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.petit),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.l,
            vertical: Espacements.m,
          ),
          shape: formeMoyenne,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.l,
            vertical: Espacements.m,
          ),
          shape: formeMoyenne,
        ),
      ),
    );
  }
}
