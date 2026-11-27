import 'package:flutter/widgets.dart';

/// Langue choisie par l'utilisateur.
enum LangueApp {
  francais(code: 'fr'),
  anglais(code: 'en'),

  /// Suit la langue de l'appareil (français si elle n'est pas gérée).
  systeme(code: 'systeme')
  ;

  const LangueApp({required this.code});

  /// Valeur stockée dans les préférences.
  final String code;

  /// Locale à imposer à l'appli, `null` pour suivre l'appareil.
  Locale? get locale => switch (this) {
    LangueApp.francais => const Locale('fr'),
    LangueApp.anglais => const Locale('en'),
    LangueApp.systeme => null,
  };

  /// Langue par défaut : le français.
  static const LangueApp parDefaut = LangueApp.francais;

  /// Retrouve une langue depuis sa valeur stockée ; `null` si inconnue.
  static LangueApp? depuisCode(String? code) {
    for (final LangueApp langue in LangueApp.values) {
      if (langue.code == code) return langue;
    }
    return null;
  }
}
