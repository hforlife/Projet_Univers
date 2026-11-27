import 'package:flutter/material.dart';

/// Thème choisi par l'utilisateur.
enum ModeTheme {
  sombre(code: 'sombre'),
  clair(code: 'clair'),
  systeme(code: 'systeme')
  ;

  const ModeTheme({required this.code});

  /// Valeur stockée dans les préférences.
  final String code;

  /// Correspondance avec le mode de thème de Flutter.
  ThemeMode get themeMode => switch (this) {
    ModeTheme.sombre => ThemeMode.dark,
    ModeTheme.clair => ThemeMode.light,
    ModeTheme.systeme => ThemeMode.system,
  };

  /// Thème par défaut : sombre.
  static const ModeTheme parDefaut = ModeTheme.sombre;

  /// Retrouve un mode depuis sa valeur stockée ; `null` si inconnu.
  static ModeTheme? depuisCode(String? code) {
    for (final ModeTheme mode in ModeTheme.values) {
      if (mode.code == code) return mode;
    }
    return null;
  }
}
