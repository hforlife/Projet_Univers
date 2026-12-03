import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';

/// Rend le [ModeInterface] courant lisible depuis n'importe quel
/// `BuildContext` (vocabulaire des textes, éléments masqués en Mode
/// Simple), sans passer par Riverpod.
class PorteeModeInterface extends InheritedWidget {
  const new({required this.mode, required super.child, super.key});

  final ModeInterface mode;

  /// Mode courant ; [ModeInterface.parDefaut] hors de toute portée
  /// (tests de widgets isolés).
  static ModeInterface de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PorteeModeInterface>()?.mode ??
      ModeInterface.parDefaut;

  /// Code du mode, pour les textes à deux variantes des ARB
  /// (`{mode, select, simple{…} other{…}}`).
  static String code(BuildContext context) => de(context).code;

  /// Vrai en Mode Avancé.
  static bool avance(BuildContext context) =>
      de(context) == ModeInterface.avance;

  @override
  bool updateShouldNotify(PorteeModeInterface ancien) => ancien.mode != mode;
}
