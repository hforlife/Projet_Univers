import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';

/// Thèmes Material 3 de l'application.
///
/// - Sombre, « grimoire nocturne » (par défaut) : fond prune profond,
///   halos violets et pourpres, accents or, boutons d'appel pourpres.
/// - Clair, « parchemin » : papier, encre brune, accents bronze.
///
/// Titres en serif (Alegreya), intertitres en capitales gravées (Cinzel),
/// texte en Source Sans 3, citations manuscrites (Caveat).
///
/// Les thèmes sont construits une seule fois (champs `final` statiques).
abstract final class ThemeApp {
  /// Thème sombre (thème par défaut).
  static final ThemeData sombre = _construire(Brightness.dark);

  /// Thème clair.
  static final ThemeData clair = _construire(Brightness.light);

  static ColorScheme schema(PaletteUnivers p, Brightness b) => ColorScheme(
    brightness: b,
    primary: p.or,
    onPrimary: p.surOr,
    primaryContainer: p.conteneurOr,
    onPrimaryContainer: p.surConteneurOr,
    secondary: p.violet,
    onSecondary: p.surViolet,
    secondaryContainer: p.conteneurViolet,
    onSecondaryContainer: p.surConteneurViolet,
    tertiary: p.pourpre,
    onTertiary: p.surPourpre,
    tertiaryContainer: p.conteneurPourpre,
    onTertiaryContainer: p.surConteneurPourpre,
    error: p.erreur,
    onError: b == Brightness.dark
        ? const Color(0xFF690005)
        : const Color(0xFFFFFFFF),
    errorContainer: b == Brightness.dark
        ? const Color(0xFF93000A)
        : const Color(0xFFFFDAD6),
    onErrorContainer: b == Brightness.dark
        ? const Color(0xFFFFDAD6)
        : const Color(0xFF410002),
    surface: p.surface,
    onSurface: p.texte,
    onSurfaceVariant: p.texteDiscret,
    surfaceContainerLowest: p.surfacePlusBasse,
    surfaceContainerLow: p.surfaceBasse,
    surfaceContainer: p.surfaceMoyenne,
    surfaceContainerHigh: p.surfaceHaute,
    surfaceContainerHighest: p.surfacePlusHaute,
    outline: p.trait,
    outlineVariant: p.traitDiscret,
    inverseSurface: p.texte,
    onInverseSurface: p.fond,
    inversePrimary: b == Brightness.dark
        ? PaletteUnivers.clair.or
        : PaletteUnivers.sombre.or,
    shadow: const Color(0xFF000000),
    scrim: const Color(0xFF000000),
    surfaceTint: Colors.transparent,
  );

  static TextTheme typographie(Color texte) {
    TextStyle titre(double taille, double hauteur, {FontWeight? g}) =>
        TextStyle(
          fontFamily: Polices.titres,
          fontSize: taille,
          height: hauteur,
          fontWeight: g ?? FontWeight.w700,
        );
    TextStyle sans(
      double taille,
      double hauteur, {
      FontWeight g = FontWeight.w400,
      double espacement = 0,
    }) => TextStyle(
      fontFamily: Polices.texte,
      fontSize: taille,
      height: hauteur,
      fontWeight: g,
      letterSpacing: espacement,
    );
    return TextTheme(
      displayLarge: titre(57, 1.12),
      displayMedium: titre(45, 1.15),
      displaySmall: titre(38, 1.18),
      headlineLarge: titre(32, 1.25),
      headlineMedium: titre(28, 1.28),
      headlineSmall: titre(24, 1.3),
      titleLarge: titre(22, 1.3),
      titleMedium: sans(17, 1.4, g: FontWeight.w600),
      titleSmall: sans(15, 1.4, g: FontWeight.w600),
      bodyLarge: sans(17, 1.55),
      bodyMedium: sans(15, 1.5),
      bodySmall: sans(13, 1.4),
      labelLarge: sans(15, 1.3, g: FontWeight.w600, espacement: 0.2),
      labelMedium: sans(13, 1.3, g: FontWeight.w600, espacement: 0.3),
      labelSmall: sans(12, 1.3, g: FontWeight.w600, espacement: 0.4),
    ).apply(bodyColor: texte, displayColor: texte);
  }

  static ThemeData _construire(Brightness luminosite) {
    final bool sombre = luminosite == Brightness.dark;
    final PaletteUnivers p = sombre
        ? PaletteUnivers.sombre
        : PaletteUnivers.clair;
    final ColorScheme schema = ThemeApp.schema(p, luminosite);
    final TextTheme textes = typographie(p.texte);
    final CouleursEntite couleursEntite = sombre
        ? CouleursEntite.sombre()
        : CouleursEntite.clair();

    final BorderRadius rayonMoyen = BorderRadius.circular(Rayons.moyen);
    final RoundedRectangleBorder formeBouton = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Rayons.petit + 2),
    );
    const EdgeInsets margeBouton = EdgeInsets.symmetric(
      horizontal: Espacements.l,
      vertical: Espacements.m - 2,
    );
    OutlineInputBorder bord(Color c, [double largeur = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(Rayons.petit + 2),
          borderSide: BorderSide(color: c, width: largeur),
        );

    return ThemeData(
      colorScheme: schema,
      textTheme: textes,
      fontFamily: Polices.texte,
      scaffoldBackgroundColor: p.fond,
      canvasColor: p.fond,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      extensions: <ThemeExtension<dynamic>>[
        couleursEntite,
        StyleUnivers.pour(p, parchemin: !sombre),
      ],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: p.fond,
        foregroundColor: p.texte,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        titleTextStyle: textes.headlineSmall?.copyWith(color: p.texte),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: p.surfaceBasse,
        margin: const EdgeInsets.symmetric(vertical: Espacements.xs),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.grand),
          side: BorderSide(color: p.traitDiscret),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surfaceMoyenne,
        selectedColor: p.conteneurViolet,
        side: BorderSide(color: p.traitDiscret),
        labelStyle: textes.labelMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.petit),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: margeBouton,
          shape: formeBouton,
          textStyle: textes.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: margeBouton,
          shape: formeBouton,
          foregroundColor: p.or,
          side: BorderSide(color: p.or.withValues(alpha: 0.6)),
          textStyle: textes.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.or,
          shape: formeBouton,
          textStyle: textes.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: sombre ? p.conteneurPourpre : p.pourpre,
        foregroundColor: sombre ? p.surConteneurPourpre : p.surPourpre,
        elevation: 2,
        extendedTextStyle: textes.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.petit + 2),
          side: BorderSide(color: p.or.withValues(alpha: 0.7)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceBasse,
        border: bord(p.traitDiscret),
        enabledBorder: bord(p.traitDiscret),
        focusedBorder: bord(p.or, 1.6),
        floatingLabelStyle: TextStyle(color: p.or),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Espacements.m,
          vertical: Espacements.m - 2,
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.surfacePlusBasse,
        indicatorColor: p.conteneurOr,
        selectedIconTheme: IconThemeData(color: p.surConteneurOr),
        unselectedIconTheme: IconThemeData(color: p.texteDiscret),
        selectedLabelTextStyle: textes.labelMedium?.copyWith(color: p.or),
        unselectedLabelTextStyle: textes.labelMedium?.copyWith(
          color: p.texteDiscret,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surfacePlusBasse,
        indicatorColor: p.conteneurOr,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surfaceHaute,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textes.headlineSmall?.copyWith(color: p.texte),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.tresGrand),
          side: BorderSide(color: p.traitDiscret),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surfaceHaute,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surfaceHaute,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: rayonMoyen,
          side: BorderSide(color: p.traitDiscret),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.surfacePlusHaute,
        contentTextStyle: textes.bodyMedium?.copyWith(color: p.texte),
        actionTextColor: p.or,
        shape: RoundedRectangleBorder(
          borderRadius: rayonMoyen,
          side: BorderSide(color: p.traitDiscret),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.surfacePlusHaute,
          borderRadius: BorderRadius.circular(Rayons.petit),
          border: Border.all(color: p.traitDiscret),
        ),
        textStyle: textes.bodySmall?.copyWith(color: p.texte),
      ),
      dividerTheme: DividerThemeData(color: p.traitDiscret, space: 1),
      tabBarTheme: TabBarThemeData(
        indicatorColor: p.or,
        labelColor: p.or,
        unselectedLabelColor: p.texteDiscret,
        dividerColor: p.traitDiscret,
        labelStyle: textes.labelLarge,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.texteDiscret,
        titleTextStyle: textes.titleMedium,
        subtitleTextStyle: textes.bodyMedium?.copyWith(color: p.texteDiscret),
        shape: RoundedRectangleBorder(borderRadius: rayonMoyen),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.or,
        linearTrackColor: p.traitDiscret,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.or,
        selectionColor: p.or.withValues(alpha: 0.3),
        selectionHandleColor: p.or,
      ),
    );
  }
}
