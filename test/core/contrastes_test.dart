import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Contraste WCAG 2.1 entre deux couleurs opaques.
double contraste(Color a, Color b) {
  double lum(Color c) {
    double canal(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);
  }

  final double la = lum(a);
  final double lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final (String nom, PaletteUnivers p, Color Function(TypeEntite) type)
      in <(String, PaletteUnivers, Color Function(TypeEntite))>[
        ('sombre', PaletteUnivers.sombre, JetonsDesign.couleurTypeSombre),
        ('clair', PaletteUnivers.clair, JetonsDesign.couleurTypeClair),
      ]) {
    test('thème $nom : contrastes AA (4,5:1) du texte', () {
      final Map<String, (Color, Color)> couples = <String, (Color, Color)>{
        'texte / fond': (p.texte, p.fond),
        'texte / carte': (p.texte, p.surfaceBasse),
        'texte / panneau': (p.texte, p.surfacePlusBasse),
        'texte discret / fond': (p.texteDiscret, p.fond),
        'texte discret / carte': (p.texteDiscret, p.surfaceBasse),
        'bouton : texte / accent': (p.surOr, p.or),
        'lien : accent / carte': (p.or, p.surfaceBasse),
        'lien : accent / fond': (p.or, p.fond),
        'pastille : accent / conteneur': (p.surConteneurOr, p.conteneurOr),
        'erreur / fond': (p.erreur, p.fond),
      };
      for (final MapEntry<String, (Color, Color)> c in couples.entries) {
        final double r = contraste(c.value.$1, c.value.$2);
        expect(
          r,
          greaterThanOrEqualTo(4.5),
          reason: '${c.key} : ${r.toStringAsFixed(2)}',
        );
      }
    });

    test('thème $nom : couleurs des types lisibles sur les cartes (3:1)', () {
      // Couleurs d'icônes et de pastilles : 3:1 (WCAG, éléments graphiques).
      for (final TypeEntite t in TypeEntite.values) {
        expect(
          contraste(type(t), p.surfaceBasse),
          greaterThanOrEqualTo(3),
          reason:
              '$t : ${contraste(type(t), p.surfaceBasse).toStringAsFixed(2)}',
        );
      }
    });
  }
}
