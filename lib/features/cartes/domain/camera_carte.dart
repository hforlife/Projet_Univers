import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';

/// Vue sur une carte : point de l'image = (écran − décalage) / échelle.
@immutable
class CameraCarte {
  const new({this.echelle = 1, this.decalage = Offset.zero});

  /// La carte entière, centrée dans un écran de [ecran].
  factory cadrer(Size carte, Size ecran, {double marge = 16}) {
    if (carte.isEmpty || ecran.isEmpty) return const CameraCarte();
    final double e = math.min(
      (ecran.width - 2 * marge) / carte.width,
      (ecran.height - 2 * marge) / carte.height,
    );
    return CameraCarte(
      echelle: e,
      decalage:
          Offset(ecran.width / 2, ecran.height / 2) -
          Offset(carte.width / 2, carte.height / 2) * e,
    );
  }

  /// Zoom maximal : 4 pixels d'écran par pixel d'image.
  static const double echelleMax = 4;

  final double echelle;
  final Offset decalage;

  Offset versImage(Offset ecran) => (ecran - decalage) / echelle;
  Offset versEcran(Offset image) => image * echelle + decalage;

  /// Partie de l'image visible dans un écran de [taille].
  Rect visible(Size taille) => Rect.fromPoints(
    versImage(Offset.zero),
    versImage(taille.bottomRight(Offset.zero)),
  );

  /// Zoom de [facteur] autour de [ecran], entre [min] et [echelleMax].
  CameraCarte zoomer(double facteur, Offset ecran, {double min = 0.01}) {
    final double e = (echelle * facteur).clamp(min, echelleMax);
    final Offset image = versImage(ecran);
    return CameraCarte(echelle: e, decalage: ecran - image * e);
  }

  CameraCarte deplacer(Offset delta) =>
      CameraCarte(echelle: echelle, decalage: decalage + delta);

  /// Centre la vue sur [image], à l'échelle [e] (actuelle par défaut).
  CameraCarte centrerSur(Offset image, Size ecran, {double? e}) {
    final double ech = e ?? echelle;
    return CameraCarte(
      echelle: ech,
      decalage: Offset(ecran.width / 2, ecran.height / 2) - image * ech,
    );
  }

  /// Niveau de tuiles à afficher : le plus petit dont la résolution
  /// suffit (un pixel de tuile ≥ un pixel d'écran, au rapport [densite]
  /// près).
  int niveau(InfosTuiles t, {double densite = 1}) {
    final double e = echelle * densite;
    if (e >= 1) return 0;
    final int z = (math.log(1 / e) / math.ln2).floor();
    return z.clamp(0, t.niveaux - 1);
  }

  /// Tuiles (x, y) du niveau [z] qui touchent [zone] (pixels d'image).
  static Iterable<(int, int)> tuilesVisibles(
    InfosTuiles t,
    int z,
    Rect zone,
  ) sync* {
    final double cote = t.taille * math.pow(2, z).toDouble();
    final (int colonnes, int lignes) = t.grille(z);
    final int x0 = (zone.left / cote).floor().clamp(0, colonnes - 1);
    final int x1 = (zone.right / cote).floor().clamp(0, colonnes - 1);
    final int y0 = (zone.top / cote).floor().clamp(0, lignes - 1);
    final int y1 = (zone.bottom / cote).floor().clamp(0, lignes - 1);
    if (zone.right < 0 ||
        zone.bottom < 0 ||
        zone.left > t.largeur ||
        zone.top > t.hauteur) {
      return;
    }
    for (int y = y0; y <= y1; y++) {
      for (int x = x0; x <= x1; x++) {
        yield (x, y);
      }
    }
  }

  /// Rectangle (pixels de l'image d'origine) couvert par une tuile.
  static Rect rectTuile(InfosTuiles t, int z, int x, int y) {
    final double cote = t.taille * math.pow(2, z).toDouble();
    return Rect.fromLTWH(x * cote, y * cote, cote, cote).intersect(
      Rect.fromLTWH(0, 0, t.largeur.toDouble(), t.hauteur.toDouble()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CameraCarte &&
      other.echelle == echelle &&
      other.decalage == decalage;

  @override
  int get hashCode => Object.hash(echelle, decalage);
}
