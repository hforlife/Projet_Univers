import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Vue sur la toile infinie : point du monde = (écran − décalage) / échelle.
@immutable
class CameraToile {
  const new({this.echelle = 1, this.decalage = Offset.zero});

  /// Cadre [monde] dans un écran de [taille] (avec une marge), sans
  /// dépasser 100 %.
  factory cadrer(Rect monde, Size taille, {double marge = 60}) {
    if (monde.isEmpty || taille.isEmpty) {
      return CameraToile(
        decalage: Offset(taille.width / 2, taille.height / 2) - monde.center,
      );
    }
    final double e = borner(
      math.min(
        (taille.width - 2 * marge) / monde.width,
        (taille.height - 2 * marge) / monde.height,
      ),
    ).clamp(echelleMin, 1).toDouble();
    return CameraToile(
      echelle: e,
      decalage: Offset(taille.width / 2, taille.height / 2) - monde.center * e,
    );
  }

  /// Zoom de 10 % à 400 %.
  static const double echelleMin = 0.1;
  static const double echelleMax = 4;

  /// En dessous, les cartes n'affichent que leur titre et leur couleur.
  static const double seuilDetail = 0.3;

  final double echelle;
  final Offset decalage;

  static double borner(double e) => e.clamp(echelleMin, echelleMax);

  bool get detaillee => echelle >= seuilDetail;

  Offset versMonde(Offset ecran) => (ecran - decalage) / echelle;
  Offset versEcran(Offset monde) => monde * echelle + decalage;

  Rect rectVersEcran(Rect monde) =>
      Rect.fromPoints(versEcran(monde.topLeft), versEcran(monde.bottomRight));

  /// Zone du monde visible dans un écran de [taille].
  Rect visible(Size taille) => Rect.fromPoints(
    versMonde(Offset.zero),
    versMonde(taille.bottomRight(Offset.zero)),
  );

  /// Zoom de [facteur] en gardant [ecran] immobile sous le pointeur.
  CameraToile zoomer(double facteur, Offset ecran) {
    final double e = borner(echelle * facteur);
    final Offset monde = versMonde(ecran);
    return CameraToile(echelle: e, decalage: ecran - monde * e);
  }

  /// Zoom à une échelle donnée autour de [ecran].
  CameraToile aEchelle(double e, Offset ecran) =>
      zoomer(borner(e) / echelle, ecran);

  CameraToile deplacer(Offset delta) =>
      CameraToile(echelle: echelle, decalage: decalage + delta);

  /// Centre la vue sur le point du monde [monde].
  CameraToile centrerSur(Offset monde, Size taille) => CameraToile(
    echelle: echelle,
    decalage: Offset(taille.width / 2, taille.height / 2) - monde * echelle,
  );

  @override
  bool operator ==(Object other) =>
      other is CameraToile &&
      other.echelle == echelle &&
      other.decalage == decalage;

  @override
  int get hashCode => Object.hash(echelle, decalage);
}
