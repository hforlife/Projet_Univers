import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Vue sur le graphe : zoom ([echelle]) et déplacement ([decalage]).
///
/// écran = monde × échelle + décalage.
@immutable
class CameraGraphe {
  const new({this.echelle = 1, this.decalage = Offset.zero});

  static const double echelleMin = 0.05;
  static const double echelleMax = 8;

  final double echelle;
  final Offset decalage;

  Offset versEcran(Offset monde) => monde * echelle + decalage;
  Offset versMonde(Offset ecran) => (ecran - decalage) / echelle;

  /// Partie du monde visible dans une fenêtre de [taille].
  Rect visible(Size taille) => Rect.fromPoints(
    versMonde(Offset.zero),
    versMonde(Offset(taille.width, taille.height)),
  );

  /// Zoom de [facteur] en gardant [ecran] immobile (sous la souris).
  CameraGraphe zoomer(double facteur, Offset ecran) {
    final double e = (echelle * facteur).clamp(echelleMin, echelleMax);
    final Offset monde = versMonde(ecran);
    return CameraGraphe(echelle: e, decalage: ecran - monde * e);
  }

  CameraGraphe deplacer(Offset delta) =>
      CameraGraphe(echelle: echelle, decalage: decalage + delta);

  /// Cadre [monde] dans une fenêtre de [taille], avec une [marge].
  // Fabrique avec calcul : une méthode statique est plus lisible ici.
  // ignore: prefer_constructors_over_static_methods
  static CameraGraphe cadrer(Rect monde, Size taille, {double marge = 40}) {
    if (monde.isEmpty || taille.isEmpty) {
      return CameraGraphe(
        decalage: Offset(taille.width / 2, taille.height / 2),
      );
    }
    final double e = math
        .min(
          (taille.width - 2 * marge) / monde.width,
          (taille.height - 2 * marge) / monde.height,
        )
        .clamp(echelleMin, 2.0);
    final Offset centre = Offset(taille.width / 2, taille.height / 2);
    return CameraGraphe(echelle: e, decalage: centre - monde.center * e);
  }

  /// Centre la vue sur [monde] sans changer le zoom.
  CameraGraphe centrerSur(Offset monde, Size taille) => CameraGraphe(
    echelle: echelle,
    decalage: Offset(taille.width / 2, taille.height / 2) - monde * echelle,
  );

  @override
  bool operator ==(Object other) =>
      other is CameraGraphe &&
      other.echelle == echelle &&
      other.decalage == decalage;

  @override
  int get hashCode => Object.hash(echelle, decalage);
}
