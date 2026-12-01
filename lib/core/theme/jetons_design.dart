import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';

/// Tokens de design : la seule source des couleurs, espacements, rayons
/// et durées. Les widgets ne codent jamais une valeur en dur.
abstract final class JetonsDesign {
  /// Couleur d'origine du schéma Material 3 (orange) ; les rôles
  /// principaux sont ensuite fixés à la main ([PaletteUnivers]).
  static const Color couleurGraine = Color(0xFFF28A4B);

  /// Couleur d'un type de fiche en thème sombre (tons clairs, lisibles
  /// sur fond foncé).
  static Color couleurTypeSombre(TypeEntite type) => switch (type) {
    TypeEntite.personnage => const Color(0xFFF28A4B),
    TypeEntite.lieu => const Color(0xFF3CC4A4),
    TypeEntite.faction => const Color(0xFFAB8DFA),
    TypeEntite.evenement => const Color(0xFFF2667A),
    TypeEntite.pouvoir => const Color(0xFFF2C14E),
    TypeEntite.objet => const Color(0xFF5B9BF2),
    TypeEntite.espece => const Color(0xFF7CCB5C),
    TypeEntite.note => const Color(0xFFA2A5B0),
  };

  /// Couleurs des arêtes de relation dans le graphe (une par type de
  /// relation, attribuée de façon stable).
  static const List<Color> couleursRelationsSombre = <Color>[
    Color(0xFFFFB86C),
    Color(0xFF8BE9FD),
    Color(0xFFFF79C6),
    Color(0xFF50FA7B),
    Color(0xFFBD93F9),
    Color(0xFFF1FA8C),
    Color(0xFFFF5555),
    Color(0xFF6272F4),
  ];
  static const List<Color> couleursRelationsClair = <Color>[
    Color(0xFFB35900),
    Color(0xFF00708A),
    Color(0xFFB0186E),
    Color(0xFF137A2E),
    Color(0xFF6236B8),
    Color(0xFF7A6A00),
    Color(0xFFB3261E),
    Color(0xFF2A3BB5),
  ];

  /// Couleur stable d'un type de relation (la même à chaque lancement).
  static Color couleurRelation(Brightness b, String code) {
    final List<Color> l = b == Brightness.dark
        ? couleursRelationsSombre
        : couleursRelationsClair;
    int h = 0;
    for (final int c in code.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return l[h % l.length];
  }

  /// Couleur des types de fiches personnalisés (thème sombre / clair).
  static const Color couleurTypePersonnaliseSombre = Color(0xFFE88BC4);
  static const Color couleurTypePersonnaliseClair = Color(0xFF9C2D6E);

  /// Couleur d'un type de fiche en thème clair (tons foncés, lisibles
  /// sur fond clair).
  static Color couleurTypeClair(TypeEntite type) => switch (type) {
    TypeEntite.personnage => const Color(0xFFB54A10),
    TypeEntite.lieu => const Color(0xFF0F7A62),
    TypeEntite.faction => const Color(0xFF6745D3),
    TypeEntite.evenement => const Color(0xFFB8283F),
    TypeEntite.pouvoir => const Color(0xFF7D5A00),
    TypeEntite.objet => const Color(0xFF1F5FB8),
    TypeEntite.espece => const Color(0xFF3D7A1F),
    TypeEntite.note => const Color(0xFF5C5F6A),
  };
}

/// Palette d'un thème « atelier » : sombre (nuit bleutée, cartes à
/// filet fin, accent orange) ou clair (papier blanc cassé, encre
/// graphite, orange brûlé).
///
/// Les noms des rôles datent du premier thème : [or] est l'accent
/// principal (orange), [violet] l'accent secondaire, [pourpre] l'accent
/// d'appel (ambre des questions guides).
@immutable
class PaletteUnivers {
  const new({
    required this.fond,
    required this.surface,
    required this.surfacePlusBasse,
    required this.surfaceBasse,
    required this.surfaceMoyenne,
    required this.surfaceHaute,
    required this.surfacePlusHaute,
    required this.texte,
    required this.texteDiscret,
    required this.trait,
    required this.traitDiscret,
    required this.or,
    required this.surOr,
    required this.conteneurOr,
    required this.surConteneurOr,
    required this.violet,
    required this.surViolet,
    required this.conteneurViolet,
    required this.surConteneurViolet,
    required this.pourpre,
    required this.surPourpre,
    required this.conteneurPourpre,
    required this.surConteneurPourpre,
    required this.erreur,
    required this.lueurs,
    required this.papierCitation,
    required this.encreCitation,
  });

  /// Fond des pages.
  final Color fond;
  final Color surface;
  final Color surfacePlusBasse;
  final Color surfaceBasse;
  final Color surfaceMoyenne;
  final Color surfaceHaute;
  final Color surfacePlusHaute;
  final Color texte;
  final Color texteDiscret;
  final Color trait;
  final Color traitDiscret;

  /// Accent principal (boutons, liens, ornements).
  final Color or;
  final Color surOr;
  final Color conteneurOr;
  final Color surConteneurOr;

  /// Accent secondaire (sélections, puces).
  final Color violet;
  final Color surViolet;
  final Color conteneurViolet;
  final Color surConteneurViolet;

  /// Accent d'appel à l'action (grands boutons « Créer »).
  final Color pourpre;
  final Color surPourpre;
  final Color conteneurPourpre;
  final Color surConteneurPourpre;
  final Color erreur;

  /// Halos colorés du décor de fond (haut gauche, bas droite).
  final List<Color> lueurs;

  /// Fiche « carnet » des citations (papier et encre).
  final Color papierCitation;
  final Color encreCitation;

  static const PaletteUnivers sombre = PaletteUnivers(
    fond: Color(0xFF111217),
    surface: Color(0xFF15161B),
    surfacePlusBasse: Color(0xFF131419),
    surfaceBasse: Color(0xFF1A1B21),
    surfaceMoyenne: Color(0xFF1F2027),
    surfaceHaute: Color(0xFF25262E),
    surfacePlusHaute: Color(0xFF2D2E37),
    texte: Color(0xFFECEBE8),
    texteDiscret: Color(0xFF9597A2),
    trait: Color(0xFF4A4C58),
    traitDiscret: Color(0xFF282931),
    or: Color(0xFFF28A4B),
    surOr: Color(0xFF2B1406),
    conteneurOr: Color(0xFF3A2417),
    surConteneurOr: Color(0xFFFFB98D),
    violet: Color(0xFFAB8DFA),
    surViolet: Color(0xFF21123F),
    conteneurViolet: Color(0xFF2F2752),
    surConteneurViolet: Color(0xFFE5DBFF),
    pourpre: Color(0xFFF2C14E),
    surPourpre: Color(0xFF2E2200),
    conteneurPourpre: Color(0xFF332A17),
    surConteneurPourpre: Color(0xFFFFE3A3),
    erreur: Color(0xFFFF8A80),
    lueurs: <Color>[],
    papierCitation: Color(0xFF1F2027),
    encreCitation: Color(0xFFE6E2DA),
  );

  static const PaletteUnivers clair = PaletteUnivers(
    fond: Color(0xFFF3F2EF),
    surface: Color(0xFFF8F7F4),
    surfacePlusBasse: Color(0xFFFAF9F7),
    surfaceBasse: Color(0xFFFFFFFF),
    surfaceMoyenne: Color(0xFFF0EFEB),
    surfaceHaute: Color(0xFFE9E7E2),
    surfacePlusHaute: Color(0xFFE1DFD9),
    texte: Color(0xFF1C1D22),
    texteDiscret: Color(0xFF5E606B),
    trait: Color(0xFFA9AAB3),
    traitDiscret: Color(0xFFE2E1DC),
    or: Color(0xFFB04A12),
    surOr: Color(0xFFFFFFFF),
    conteneurOr: Color(0xFFFBE2D2),
    surConteneurOr: Color(0xFF4A1D03),
    violet: Color(0xFF6745D3),
    surViolet: Color(0xFFFFFFFF),
    conteneurViolet: Color(0xFFE9E2FF),
    surConteneurViolet: Color(0xFF22105C),
    pourpre: Color(0xFF8A6200),
    surPourpre: Color(0xFFFFFFFF),
    conteneurPourpre: Color(0xFFFFF1CC),
    surConteneurPourpre: Color(0xFF2B1D00),
    erreur: Color(0xFFB3261E),
    lueurs: <Color>[],
    papierCitation: Color(0xFFF0EFEB),
    encreCitation: Color(0xFF2A2B30),
  );
}

/// Familles de polices (livrées avec l'appli, licence OFL) : Manrope
/// partout ; les rôles restent distincts pour pouvoir les changer.
abstract final class Polices {
  /// Titres.
  static const String titres = 'Manrope';

  /// Intertitres en petites capitales espacées.
  static const String capitales = 'Manrope';

  /// Texte courant et interface.
  static const String texte = 'Manrope';

  /// Citations.
  static const String manuscrite = 'Manrope';
}

/// Espacements (grille de 4 px).
abstract final class Espacements {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// Rayons des coins.
abstract final class Rayons {
  static const double petit = 8;
  static const double moyen = 12;
  static const double grand = 16;
  static const double tresGrand = 28;
}

/// Largeurs de mise en page.
abstract final class Largeurs {
  /// Largeur maximale d'une colonne de lecture ou d'un formulaire.
  static const double contenuMax = 720;

  /// Largeur maximale d'une page large (accueil, fiche en lecture).
  static const double pageMax = 1180;
}

/// Durées d'animation.
abstract final class Durees {
  static const Duration courte = Duration(milliseconds: 150);
  static const Duration moyenne = Duration(milliseconds: 250);
}
