import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';

/// Thèmes Material 3 de l'application, style « atelier ».
///
/// - Sombre (par défaut) : nuit bleutée, panneaux et cartes à filet fin,
///   accent orange, pastilles de couleur par type de fiche.
/// - Clair : papier blanc cassé, encre graphite, orange brûlé.
///
/// Une seule famille, Manrope (grotesque géométrique), de 400 à 800.
///
/// Les thèmes sont construits une seule fois (champs `final` statiques).
abstract final class ThemeApp {
  /// Transitions entre écrans. Sur ordinateur, changement d'écran
  /// instantané, comme dans un éditeur de texte : sans animation, la route
  /// poussée est complète dès sa première image, et le contrôleur des
  /// « Hero » n'impose plus une image hors champ pour mesurer (ouverture
  /// d'une fiche plus rapide, lot V3-7). Ailleurs : les transitions par
  /// défaut.
  static final PageTransitionsTheme transitions = PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      ...const PageTransitionsTheme().builders,
      TargetPlatform.windows: const TransitionInstantanee(),
      TargetPlatform.linux: const TransitionInstantanee(),
      TargetPlatform.macOS: const TransitionInstantanee(),
    },
  );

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
          fontWeight: g ?? FontWeight.w800,
          letterSpacing: -0.02 * taille,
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
      headlineSmall: titre(22, 1.3),
      titleLarge: titre(19, 1.3, g: FontWeight.w700),
      titleMedium: sans(15, 1.4, g: FontWeight.w700),
      titleSmall: sans(14, 1.4, g: FontWeight.w700),
      bodyLarge: sans(15, 1.6),
      bodyMedium: sans(14, 1.5),
      bodySmall: sans(12.5, 1.45),
      labelLarge: sans(14, 1.3, g: FontWeight.w700),
      labelMedium: sans(12.5, 1.3, g: FontWeight.w600),
      labelSmall: sans(11.5, 1.3, g: FontWeight.w600, espacement: 0.2),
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
      horizontal: Espacements.m + 2,
      vertical: Espacements.m - 4,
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
      pageTransitionsTheme: transitions,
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
        titleTextStyle: textes.titleLarge?.copyWith(color: p.texte),
        shape: Border(bottom: BorderSide(color: p.traitDiscret)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: p.surfaceBasse,
        margin: const EdgeInsets.symmetric(vertical: Espacements.xs),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.moyen),
          side: BorderSide(color: p.traitDiscret),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surfaceMoyenne,
        selectedColor: p.conteneurOr,
        checkmarkColor: p.or,
        side: BorderSide(color: p.traitDiscret),
        labelStyle: textes.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: Espacements.xs),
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
        backgroundColor: p.or,
        foregroundColor: p.surOr,
        elevation: 0,
        highlightElevation: 0,
        extendedTextStyle: textes.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.petit + 2),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (Set<WidgetState> e) =>
                e.contains(WidgetState.selected) ? p.conteneurOr : null,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (Set<WidgetState> e) =>
                e.contains(WidgetState.selected) ? p.surConteneurOr : p.texte,
          ),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: p.traitDiscret),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textes.labelMedium),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceMoyenne,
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
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.petit + 2),
        ),
        selectedIconTheme: IconThemeData(color: p.or, size: 20),
        unselectedIconTheme: IconThemeData(color: p.texteDiscret, size: 20),
        selectedLabelTextStyle: textes.labelSmall?.copyWith(color: p.texte),
        unselectedLabelTextStyle: textes.labelSmall?.copyWith(
          color: p.texteDiscret,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surfacePlusBasse,
        indicatorColor: p.conteneurOr,
        surfaceTintColor: Colors.transparent,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith(
          (Set<WidgetState> e) => IconThemeData(
            color: e.contains(WidgetState.selected) ? p.or : p.texteDiscret,
            size: 22,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> e) => textes.labelSmall?.copyWith(
            color: e.contains(WidgetState.selected) ? p.texte : p.texteDiscret,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surfaceHaute,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textes.titleLarge?.copyWith(color: p.texte),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.grand),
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
        labelColor: p.texte,
        unselectedLabelColor: p.texteDiscret,
        dividerColor: p.traitDiscret,
        labelStyle: textes.labelLarge,
        unselectedLabelStyle: textes.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        indicatorSize: TabBarIndicatorSize.label,
        tabAlignment: TabAlignment.start,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.texteDiscret,
        titleTextStyle: textes.titleSmall?.copyWith(color: p.texte),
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

/// Transition sans animation (durée nulle) : l'écran suivant s'affiche
/// directement.
class TransitionInstantanee extends PageTransitionsBuilder {
  const new();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
