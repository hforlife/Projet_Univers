import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';

/// Tokens de design : la seule source des couleurs, espacements, rayons
/// et durées. Les widgets ne codent jamais une valeur en dur.
abstract final class JetonsDesign {
  /// Couleur d'origine du schéma Material 3 (indigo nuit).
  static const Color couleurGraine = Color(0xFF4F46C8);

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
}

/// Largeurs de mise en page.
abstract final class Largeurs {
  /// Largeur maximale d'une colonne de lecture ou d'un formulaire.
  static const double contenuMax = 720;
}

/// Durées d'animation.
abstract final class Durees {
  static const Duration courte = Duration(milliseconds: 150);
  static const Duration moyenne = Duration(milliseconds: 250);
}
