/// Niveau de détail de l'interface.
///
/// En Mode Simple (par défaut), seules les fonctions essentielles sont
/// visibles ; le Mode Avancé affiche tout (aperçu à côté de l'éditeur,
/// options avancées…).
enum ModeInterface {
  simple(code: 'simple'),
  avance(code: 'avance');

  new({required this.code});

  /// Valeur stockée dans les préférences.
  final String code;

  /// Mode par défaut : simple.
  static const ModeInterface parDefaut = ModeInterface.simple;

  /// Retrouve un mode depuis sa valeur stockée ; `null` si inconnu.
  static ModeInterface? depuisCode(String? code) {
    for (final ModeInterface mode in ModeInterface.values) {
      if (mode.code == code) return mode;
    }
    return null;
  }
}
