import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';

/// Préférences d'interface de l'utilisateur (propres à l'appareil,
/// jamais stockées dans un coffre).
@immutable
class PreferencesApp {
  const new({
    this.langue = LangueApp.parDefaut,
    this.modeTheme = ModeTheme.parDefaut,
    this.modeInterface = ModeInterface.parDefaut,
  });

  final LangueApp langue;
  final ModeTheme modeTheme;
  final ModeInterface modeInterface;

  PreferencesApp copyWith({
    LangueApp? langue,
    ModeTheme? modeTheme,
    ModeInterface? modeInterface,
  }) => PreferencesApp(
    langue: langue ?? this.langue,
    modeTheme: modeTheme ?? this.modeTheme,
    modeInterface: modeInterface ?? this.modeInterface,
  );

  @override
  bool operator ==(Object other) =>
      other is PreferencesApp &&
      other.langue == langue &&
      other.modeTheme == modeTheme &&
      other.modeInterface == modeInterface;

  @override
  int get hashCode => Object.hash(langue, modeTheme, modeInterface);

  @override
  String toString() =>
      'PreferencesApp(langue: $langue, theme: $modeTheme, '
      'mode: $modeInterface)';
}
