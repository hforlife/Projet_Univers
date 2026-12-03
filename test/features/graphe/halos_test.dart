import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/graphe/domain/dispositions_graphe.dart';

void main() {
  test('enveloppe convexe : les points intérieurs sont écartés', () {
    final List<Offset> e = HaloGraphe.enveloppeConvexe(const <Offset>[
      Offset.zero,
      Offset(100, 0),
      Offset(100, 100),
      Offset(0, 100),
      Offset(50, 50),
      Offset(30, 70),
    ]);
    expect(e, hasLength(4));
    expect(e, isNot(contains(const Offset(50, 50))));
  });

  HaloGraphe halo(List<Offset> points) => HaloGraphe(
    centre: Offset.zero,
    rayon: 0,
    couleur: const Color(0xFF000000),
    libelle: '',
    enveloppe: HaloGraphe.enveloppeConvexe(points),
  );

  test('contour : l’enveloppe gonflée de la marge, sans plus', () {
    const double m = HaloGraphe.marge;
    final Path c = halo(const <Offset>[
      Offset.zero,
      Offset(100, 0),
      Offset(100, 100),
      Offset(0, 100),
      Offset(40, 60),
    ]).contour();
    final Rect b = c.getBounds();
    expect(b.left, closeTo(-m, 0.5));
    expect(b.top, closeTo(-m, 0.5));
    expect(b.right, closeTo(100 + m, 0.5));
    expect(b.bottom, closeTo(100 + m, 0.5));
    // Les membres sont dedans ; un coin du carré gonflé, non (arrondi).
    expect(c.contains(const Offset(50, 50)), isTrue);
    expect(c.contains(const Offset(-m + 2, -m + 2)), isFalse);
    expect(c.contains(const Offset(-m + 2, 50)), isTrue);
  });

  test('deux membres : une gélule ; un triangle : arrondi', () {
    const double m = HaloGraphe.marge;
    final Rect g = halo(const <Offset>[
      Offset.zero,
      Offset(200, 0),
    ]).contour().getBounds();
    expect(g.width, closeTo(200 + 2 * m, 0.5));
    expect(g.height, closeTo(2 * m, 0.5));
    final Path t = halo(const <Offset>[
      Offset.zero,
      Offset(100, 0),
      Offset(50, 80),
    ]).contour();
    expect(t.contains(const Offset(50, 30)), isTrue);
    // (getBounds compte les points de contrôle des arcs : on teste des
    // points.)
    expect(t.contains(const Offset(50, 80 + m - 1)), isTrue);
    expect(t.contains(const Offset(50, 80 + m + 2)), isFalse);
    expect(t.contains(const Offset(-m - 2, 0)), isFalse);
  });
}
