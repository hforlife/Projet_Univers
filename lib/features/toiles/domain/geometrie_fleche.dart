import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';

/// Tracé d'une flèche entre deux rectangles : départ, arrivée et points
/// de contrôle de la courbe de Bézier (égaux aux extrémités pour un trait
/// droit).
@immutable
class TraceCalcule {
  const new({
    required this.de,
    required this.c1,
    required this.c2,
    required this.vers,
    required this.coteDe,
    required this.coteVers,
  });

  final Offset de;
  final Offset c1;
  final Offset c2;
  final Offset vers;
  final CoteToile coteDe;
  final CoteToile coteVers;

  /// Point de la courbe à [t] (0 à 1).
  Offset point(double t) {
    final double u = 1 - t;
    return de * (u * u * u) +
        c1 * (3 * u * u * t) +
        c2 * (3 * u * t * t) +
        vers * (t * t * t);
  }

  /// Milieu de la courbe (place du libellé).
  Offset get milieu => point(0.5);

  /// Distance de [p] à la courbe (approchée sur 24 segments).
  double distance(Offset p) {
    double d = double.infinity;
    Offset a = de;
    for (int i = 1; i <= 24; i++) {
      final Offset b = point(i / 24);
      d = math.min(d, _distanceSegment(p, a, b));
      a = b;
    }
    return d;
  }

  static double _distanceSegment(Offset p, Offset a, Offset b) {
    final Offset ab = b - a;
    final double l2 = ab.distanceSquared;
    if (l2 == 0) return (p - a).distance;
    final double t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(
      0,
      1,
    );
    return (p - (a + ab * t)).distance;
  }
}

/// Calculs sur les flèches.
abstract final class GeometrieFleche {
  /// Côté de [r] tourné vers [cible].
  static CoteToile coteVers(Rect r, Offset cible) {
    final Offset d = cible - r.center;
    if (d.dx.abs() * r.height > d.dy.abs() * r.width) {
      return d.dx > 0 ? CoteToile.droite : CoteToile.gauche;
    }
    return d.dy > 0 ? CoteToile.bas : CoteToile.haut;
  }

  static Offset ancre(Rect r, CoteToile cote) => switch (cote) {
    CoteToile.haut => r.topCenter,
    CoteToile.droite => r.centerRight,
    CoteToile.bas => r.bottomCenter,
    CoteToile.gauche => r.centerLeft,
  };

  static Offset normale(CoteToile c) => switch (c) {
    CoteToile.haut => const Offset(0, -1),
    CoteToile.droite => const Offset(1, 0),
    CoteToile.bas => const Offset(0, 1),
    CoteToile.gauche => const Offset(-1, 0),
  };

  /// Tracé d'une flèche de [a] vers [b] ; côtés choisis automatiquement
  /// s'ils ne sont pas donnés. Courbe : sort perpendiculairement des
  /// côtés, comme dans Obsidian.
  static TraceCalcule tracer(
    Rect a,
    Rect b, {
    CoteToile? coteDe,
    CoteToile? coteVers,
    TraceFleche trace = TraceFleche.courbe,
  }) {
    final CoteToile cA = coteDe ?? GeometrieFleche.coteVers(a, b.center);
    final CoteToile cB = coteVers ?? GeometrieFleche.coteVers(b, a.center);
    final Offset de = ancre(a, cA);
    final Offset vers = ancre(b, cB);
    if (trace == TraceFleche.droit) {
      return TraceCalcule(
        de: de,
        c1: de,
        c2: vers,
        vers: vers,
        coteDe: cA,
        coteVers: cB,
      );
    }
    final double force = math.min(150, (vers - de).distance / 2);
    return TraceCalcule(
      de: de,
      c1: de + normale(cA) * force,
      c2: vers + normale(cB) * force,
      vers: vers,
      coteDe: cA,
      coteVers: cB,
    );
  }
}
