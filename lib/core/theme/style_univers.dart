import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Ce que Material 3 ne prévoit pas : décor de fond, ornements et styles
/// « livre » (intertitres gravés, citations manuscrites).
///
/// Usage : `StyleUnivers.de(context).titreSection`.
@immutable
class StyleUnivers extends ThemeExtension<StyleUnivers> {
  const new({
    required this.palette,
    required this.parchemin,
    required this.titreSection,
    required this.titreFiche,
    required this.citation,
  });

  factory pour(PaletteUnivers palette, {required bool parchemin}) =>
      StyleUnivers(
        palette: palette,
        parchemin: parchemin,
        titreSection: TextStyle(
          fontFamily: Polices.capitales,
          fontWeight: FontWeight.w600,
          fontSize: 15,
          letterSpacing: 1.6,
          height: 1.3,
          color: palette.or,
        ),
        titreFiche: TextStyle(
          fontFamily: Polices.titres,
          fontWeight: FontWeight.w700,
          fontSize: 40,
          height: 1.1,
          color: palette.texte,
        ),
        citation: TextStyle(
          fontFamily: Polices.manuscrite,
          fontWeight: FontWeight.w500,
          fontSize: 22,
          height: 1.35,
          color: palette.encreCitation,
        ),
      );

  /// Lit l'extension du thème courant (repli : palette selon la
  /// luminosité, pour les tests qui montent un thème nu).
  factory de(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<StyleUnivers>() ??
        switch (theme.brightness) {
          Brightness.dark => StyleUnivers.pour(
            PaletteUnivers.sombre,
            parchemin: false,
          ),
          Brightness.light => StyleUnivers.pour(
            PaletteUnivers.clair,
            parchemin: true,
          ),
        };
  }

  final PaletteUnivers palette;

  /// Vrai : fond de papier (thème clair) ; faux : nuit et halos.
  final bool parchemin;

  /// Intertitre en capitales gravées, couleur or.
  final TextStyle titreSection;

  /// Grand titre d'une fiche ou d'une page.
  final TextStyle titreFiche;

  /// Citation manuscrite (« carnet de voyage »).
  final TextStyle citation;

  @override
  StyleUnivers copyWith({
    PaletteUnivers? palette,
    bool? parchemin,
    TextStyle? titreSection,
    TextStyle? titreFiche,
    TextStyle? citation,
  }) => StyleUnivers(
    palette: palette ?? this.palette,
    parchemin: parchemin ?? this.parchemin,
    titreSection: titreSection ?? this.titreSection,
    titreFiche: titreFiche ?? this.titreFiche,
    citation: citation ?? this.citation,
  );

  @override
  StyleUnivers lerp(ThemeExtension<StyleUnivers>? other, double t) {
    if (other is! StyleUnivers) return this;
    return t < 0.5 ? this : other;
  }
}
