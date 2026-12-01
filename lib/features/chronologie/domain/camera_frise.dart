import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Vue de la frise : quel jour absolu est au bord gauche, et combien de
/// jours tient un pixel (zoom temporel continu).
@immutable
class CameraFrise {
  const new({this.origine = 0, this.joursParPixel = 365});

  /// [debut]…[fin] tiennent dans [largeur] pixels, avec une marge.
  factory cadrer(num debut, num fin, double largeur) {
    final double etendue = math.max(1, (fin - debut).toDouble());
    final double jpp = (etendue * 1.1 / math.max(1, largeur)).clamp(
      minJoursParPixel,
      maxJoursParPixel,
    );
    final double milieu = (debut + fin) / 2;
    return CameraFrise(origine: milieu - largeur / 2 * jpp, joursParPixel: jpp);
  }

  /// Jour absolu (fractionnaire) au bord gauche de la zone des événements.
  final double origine;
  final double joursParPixel;

  /// Une journée sur 400 px au plus près…
  static const double minJoursParPixel = 1 / 400;

  /// … 50 000 ans sur 1 000 px au plus loin.
  static const double maxJoursParPixel = 50000 * 365.2425 / 1000;

  double versEcran(num jour) => (jour - origine) / joursParPixel;
  double versJour(double x) => origine + x * joursParPixel;

  /// Zoom de facteur [f] (> 1 : rapproche) autour du point [x].
  CameraFrise zoomer(double f, double x) {
    final double j = versJour(x);
    final double jpp = (joursParPixel / f).clamp(
      minJoursParPixel,
      maxJoursParPixel,
    );
    return CameraFrise(origine: j - x * jpp, joursParPixel: jpp);
  }

  /// Déplacement de [dx] pixels (vers la droite : le temps recule).
  CameraFrise deplacer(double dx) => CameraFrise(
    origine: origine - dx * joursParPixel,
    joursParPixel: joursParPixel,
  );

  /// Centre la vue sur [jour] sans changer le zoom.
  CameraFrise centrerSur(num jour, double largeur) => CameraFrise(
    origine: jour - largeur / 2 * joursParPixel,
    joursParPixel: joursParPixel,
  );

  @override
  bool operator ==(Object other) =>
      other is CameraFrise &&
      other.origine == origine &&
      other.joursParPixel == joursParPixel;

  @override
  int get hashCode => Object.hash(origine, joursParPixel);
}
