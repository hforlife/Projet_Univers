import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/theme_app.dart';

/// Rapport de contraste WCAG entre deux couleurs.
double contraste(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('ThemeApp', () {
    test('les deux thèmes sont Material 3 avec la bonne luminosité', () {
      expect(ThemeApp.sombre.useMaterial3, isTrue);
      expect(ThemeApp.sombre.brightness, Brightness.dark);
      expect(ThemeApp.clair.brightness, Brightness.light);
    });

    test('chaque thème embarque les couleurs par type de fiche', () {
      expect(ThemeApp.sombre.extension<CouleursEntite>(), isNotNull);
      expect(ThemeApp.clair.extension<CouleursEntite>(), isNotNull);
    });
  });

  group('CouleursEntite', () {
    for (final (String nom, ThemeData theme) in <(String, ThemeData)>[
      ('sombre', ThemeApp.sombre),
      ('clair', ThemeApp.clair),
    ]) {
      final CouleursEntite couleurs = theme.extension<CouleursEntite>()!;

      test('thème $nom : une couleur distincte par type', () {
        final Set<Color> distinctes = <Color>{
          for (final TypeEntite type in TypeEntite.values) couleurs.pour(type),
        };
        expect(distinctes, hasLength(TypeEntite.values.length));
      });

      // 3:1 = seuil WCAG AA pour les éléments graphiques (icônes, bordures).
      test('thème $nom : contraste ≥ 3:1 sur la surface', () {
        for (final TypeEntite type in TypeEntite.values) {
          expect(
            contraste(couleurs.pour(type), theme.colorScheme.surface),
            greaterThanOrEqualTo(3),
            reason: '${type.code} manque de contraste en thème $nom',
          );
        }
      });
    }

    test('lerp interpole chaque couleur', () {
      final CouleursEntite milieu = CouleursEntite.sombre().lerp(
        CouleursEntite.clair(),
        0.5,
      );
      expect(
        milieu.pour(TypeEntite.lieu),
        Color.lerp(
          CouleursEntite.sombre().pour(TypeEntite.lieu),
          CouleursEntite.clair().pour(TypeEntite.lieu),
          0.5,
        ),
      );
    });

    test('copyWith ne remplace que les couleurs fournies', () {
      const Color rose = Color(0xFFFF00AA);
      final CouleursEntite modifiee = CouleursEntite.sombre().copyWith(
        couleurs: <TypeEntite, Color>{TypeEntite.note: rose},
      );
      expect(modifiee.pour(TypeEntite.note), rose);
      expect(
        modifiee.pour(TypeEntite.lieu),
        CouleursEntite.sombre().pour(TypeEntite.lieu),
      );
    });
  });
}
