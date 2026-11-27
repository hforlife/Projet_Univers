import 'package:flutter/material.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Extension de thème qui expose une couleur par type de fiche.
///
/// Usage : `CouleursEntite.de(context).pour(TypeEntite.lieu)`.
@immutable
class CouleursEntite extends ThemeExtension<CouleursEntite> {
  /// Construit l'extension en calculant une couleur pour chaque type.
  ///
  /// Le constructeur passe par une fonction pour garantir qu'aucun type
  /// n'est oublié : la table contient toujours les huit entrées.
  CouleursEntite.depuis(Color Function(TypeEntite type) couleurDe)
    : _couleurs = Map<TypeEntite, Color>.unmodifiable(<TypeEntite, Color>{
        for (final TypeEntite type in TypeEntite.values) type: couleurDe(type),
      });

  /// Palette du thème sombre.
  factory CouleursEntite.sombre() =>
      CouleursEntite.depuis(JetonsDesign.couleurTypeSombre);

  /// Palette du thème clair.
  factory CouleursEntite.clair() =>
      CouleursEntite.depuis(JetonsDesign.couleurTypeClair);

  /// Lit l'extension du thème courant.
  ///
  /// Si le thème ne la déclare pas (cas d'un test isolé), on retombe sur
  /// la palette adaptée à la luminosité courante.
  factory CouleursEntite.de(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<CouleursEntite>() ??
        switch (theme.brightness) {
          Brightness.dark => CouleursEntite.sombre(),
          Brightness.light => CouleursEntite.clair(),
        };
  }

  final Map<TypeEntite, Color> _couleurs;

  /// Couleur associée à [type].
  // La table est complète par construction (voir `depuis`), d'où le `!`.
  Color pour(TypeEntite type) => _couleurs[type]!;

  @override
  CouleursEntite copyWith({Map<TypeEntite, Color>? couleurs}) =>
      CouleursEntite.depuis(
        (TypeEntite type) => couleurs?[type] ?? pour(type),
      );

  @override
  CouleursEntite lerp(ThemeExtension<CouleursEntite>? other, double t) {
    if (other is! CouleursEntite) return this;
    return CouleursEntite.depuis(
      (TypeEntite type) => Color.lerp(pour(type), other.pour(type), t)!,
    );
  }
}
