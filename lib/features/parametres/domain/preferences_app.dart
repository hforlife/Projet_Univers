import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';

/// Préférences d'interface de l'utilisateur (propres à l'appareil,
/// jamais stockées dans un coffre).
@immutable
class PreferencesApp {
  const PreferencesApp({
    this.langue = LangueApp.parDefaut,
    this.modeTheme = ModeTheme.parDefaut,
  });

  final LangueApp langue;
  final ModeTheme modeTheme;

  PreferencesApp copyWith({LangueApp? langue, ModeTheme? modeTheme}) =>
      PreferencesApp(
        langue: langue ?? this.langue,
        modeTheme: modeTheme ?? this.modeTheme,
      );

  @override
  bool operator ==(Object other) =>
      other is PreferencesApp &&
      other.langue == langue &&
      other.modeTheme == modeTheme;

  @override
  int get hashCode => Object.hash(langue, modeTheme);

  @override
  String toString() => 'PreferencesApp(langue: $langue, theme: $modeTheme)';
}
