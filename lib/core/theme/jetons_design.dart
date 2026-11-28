import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';

/// Tokens de design : la seule source des couleurs, espacements, rayons
/// et durées. Les widgets ne codent jamais une valeur en dur.
abstract final class JetonsDesign {
  /// Couleur d'origine du schéma Material 3 (or ancien) ; les rôles
  /// principaux sont ensuite fixés à la main ([PaletteUnivers]).
  static const Color couleurGraine = Color(0xFFC8963E);

  /// Couleur d'un type de fiche en thème sombre (tons clairs, lisibles
  /// sur fond foncé).
  static Color couleurTypeSombre(TypeEntite type) => switch (type) {
    TypeEntite.personnage => const Color(0xFFF2A541),
    TypeEntite.lieu => const Color(0xFF5BC489),
    TypeEntite.faction => const Color(0xFFEF6F6C),
    TypeEntite.evenement => const Color(0xFF5FA8F5),
    TypeEntite.pouvoir => const Color(0xFFB18CFF),
    TypeEntite.objet => const Color(0xFFD4B06A),
    TypeEntite.espece => const Color(0xFF4FC7C7),
    TypeEntite.note => const Color(0xFFA7ADB7),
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

  /// Couleur des types de fiches personnalisés (thème sombre / clair).
  static const Color couleurTypePersonnaliseSombre = Color(0xFFE88BC4);
  static const Color couleurTypePersonnaliseClair = Color(0xFF9C2D6E);

  /// Couleur d'un type de fiche en thème clair (tons foncés, lisibles
  /// sur fond clair).
  static Color couleurTypeClair(TypeEntite type) => switch (type) {
    TypeEntite.personnage => const Color(0xFFA45A00),
    TypeEntite.lieu => const Color(0xFF1E7A46),
    TypeEntite.faction => const Color(0xFFB3261E),
    TypeEntite.evenement => const Color(0xFF1A5FB4),
    TypeEntite.pouvoir => const Color(0xFF6A3FC9),
    TypeEntite.objet => const Color(0xFF7D5F14),
    TypeEntite.espece => const Color(0xFF00696F),
    TypeEntite.note => const Color(0xFF5C6370),
  };
}

/// Palette d'un thème : « grimoire nocturne » (sombre : prune profonde,
/// or et pourpre) ou « parchemin » (clair : papier, encre brune, bronze).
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
    fond: Color(0xFF100B14),
    surface: Color(0xFF140E19),
    surfacePlusBasse: Color(0xFF0C0810),
    surfaceBasse: Color(0xFF19121F),
    surfaceMoyenne: Color(0xFF1F1726),
    surfaceHaute: Color(0xFF281E31),
    surfacePlusHaute: Color(0xFF32263C),
    texte: Color(0xFFEFE6D6),
    texteDiscret: Color(0xFFB8ACC4),
    trait: Color(0xFF6E5F7C),
    traitDiscret: Color(0xFF3A2E45),
    or: Color(0xFFE6B95F),
    surOr: Color(0xFF2E1F00),
    conteneurOr: Color(0xFF5C4210),
    surConteneurOr: Color(0xFFFFDEA6),
    violet: Color(0xFFC0A6F7),
    surViolet: Color(0xFF2B1560),
    conteneurViolet: Color(0xFF452C7E),
    surConteneurViolet: Color(0xFFE9DDFF),
    pourpre: Color(0xFFF08C8C),
    surPourpre: Color(0xFF4A0A12),
    conteneurPourpre: Color(0xFF7D1E2C),
    surConteneurPourpre: Color(0xFFFFDADA),
    erreur: Color(0xFFFFB4AB),
    lueurs: <Color>[Color(0x334B2A7A), Color(0x267D1E2C), Color(0x1AE6B95F)],
    papierCitation: Color(0xFF241B2C),
    encreCitation: Color(0xFFE9DCC4),
  );

  static const PaletteUnivers clair = PaletteUnivers(
    fond: Color(0xFFEEE4D2),
    surface: Color(0xFFF3EBDD),
    surfacePlusBasse: Color(0xFFFBF7F0),
    surfaceBasse: Color(0xFFF8F2E8),
    surfaceMoyenne: Color(0xFFEFE6D6),
    surfaceHaute: Color(0xFFE8DCC8),
    surfacePlusHaute: Color(0xFFE0D2BA),
    texte: Color(0xFF3B2F26),
    texteDiscret: Color(0xFF6B5B4C),
    trait: Color(0xFF9C8B74),
    traitDiscret: Color(0xFFD3C4AC),
    or: Color(0xFF7D5114),
    surOr: Color(0xFFFFFFFF),
    conteneurOr: Color(0xFFF2DDB4),
    surConteneurOr: Color(0xFF2E1C00),
    violet: Color(0xFF5E3FA3),
    surViolet: Color(0xFFFFFFFF),
    conteneurViolet: Color(0xFFE6DBFF),
    surConteneurViolet: Color(0xFF1F0B55),
    pourpre: Color(0xFF8E2431),
    surPourpre: Color(0xFFFFFFFF),
    conteneurPourpre: Color(0xFFFFDAD9),
    surConteneurPourpre: Color(0xFF40000C),
    erreur: Color(0xFFB3261E),
    lueurs: <Color>[Color(0x14FFFFFF), Color(0x128E5A1E), Color(0x0F5E3FA3)],
    papierCitation: Color(0xFFF7F5F0),
    encreCitation: Color(0xFF2F2A26),
  );
}

/// Familles de polices (livrées avec l'appli, licence OFL).
abstract final class Polices {
  /// Titres : serif humaniste.
  static const String titres = 'Alegreya';

  /// Intertitres en capitales gravées.
  static const String capitales = 'Cinzel';

  /// Texte courant et interface.
  static const String texte = 'SourceSans3';

  /// Citations manuscrites.
  static const String manuscrite = 'Caveat';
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
