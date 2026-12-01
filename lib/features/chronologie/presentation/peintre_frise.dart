import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/domain/graduations.dart';

/// Géométrie fixe de la frise.
abstract final class MesuresFrise {
  static const double axe = 40;

  /// Bande des noms d'ères, sous l'axe.
  static const double bandeEres = 20;

  /// Haut du premier couloir.
  static const double haut = axe + bandeEres;
  static const double ligne = 22;
  static const int lignesParCouloir = 3;

  /// Lignes d'un couloir : 3 quand il y en a plusieurs ; un couloir seul
  /// prend toute la hauteur [hauteur] disponible (20 lignes au plus).
  static int lignes(int couloirs, double hauteur) => couloirs == 1
      ? ((hauteur - haut - 2 * margeCouloir) / ligne).floor().clamp(
          lignesParCouloir,
          20,
        )
      : lignesParCouloir;

  /// Hauteur d'un couloir de [lignes] lignes.
  static double hauteurCouloir(int lignes) => lignes * ligne + 2 * margeCouloir;
  static const double margeCouloir = 10;
  static const double hauteurBarre = 14;
  static const double rayonPoint = 5;
  static const double largeurPoint = 8;
  static const double largeurEtiquetteMax = 170;
}

/// Ce que le dernier dessin a placé où (pour le toucher et la souris).
class PlacementFrise {
  final List<(Rect, ElementFrise)> zones = <(Rect, ElementFrise)>[];

  /// Élément sous [p] (le dernier dessiné l'emporte).
  ElementFrise? sous(Offset p) {
    for (int i = zones.length - 1; i >= 0; i--) {
      if (zones[i].$1.inflate(3).contains(p)) return zones[i].$2;
    }
    return null;
  }
}

/// Cache des textes des étiquettes (mise en page coûteuse).
class CacheTextesFrise {
  final Map<String, TextPainter> _textes = <String, TextPainter>{};

  TextPainter texte(String cle, String texte, TextStyle style, double max) {
    final String c = '$cle|${style.hashCode}|$max';
    return _textes[c] ??= TextPainter(
      text: TextSpan(text: texte, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max);
  }

  void vider() {
    for (final TextPainter t in _textes.values) {
      t.dispose();
    }
    _textes.clear();
  }
}

/// Un élément placé sur la frise (pixels de la vue).
typedef ElementPlace = ({
  ElementFrise element,
  int couloir,

  /// Point (cercle) ou barre (rectangle) de l'élément.
  Rect zone,
  bool barre,
  double yc,

  /// Début de son étiquette ; [place] : elle a la place d'être écrite.
  double xEtiquette,
  bool place,
});

/// Placement des éléments : chacun prend la première ligne libre de son
/// couloir (sinon la moins occupée), étiquette comprise. Partagé par
/// l'écran et l'export SVG : les deux placent pareil.
abstract final class PlacementsFrise {
  static List<ElementPlace> calculer({
    required List<Couloir> couloirs,
    required CameraFrise camera,
    required Size taille,
    required double largeurLibelles,
    required double Function(ElementFrise e) largeurEtiquette,
    double decalageY = 0,
    (String, double)? deplacement,
  }) {
    final double l = largeurLibelles;
    final int lignes = MesuresFrise.lignes(couloirs.length, taille.height);
    final double hc = MesuresFrise.hauteurCouloir(lignes);
    final List<ElementPlace> r = <ElementPlace>[];
    for (int ic = 0; ic < couloirs.length; ic++) {
      final double y0 = MesuresFrise.haut + ic * hc - decalageY;
      if (y0 > taille.height || y0 + hc < MesuresFrise.haut) continue;
      final List<double> fins = List<double>.filled(
        lignes,
        double.negativeInfinity,
      );
      for (final ElementFrise e in couloirs[ic].elements) {
        final double delta = deplacement != null && deplacement.$1 == e.cle
            ? deplacement.$2
            : 0;
        final double xa = l + camera.versEcran(e.debut + delta);
        final double xb = l + camera.versEcran(e.fin + 1 + delta);
        if (xb < l - MesuresFrise.largeurEtiquetteMax) continue;
        if (xa > taille.width) break;
        final bool barre = xb - xa >= MesuresFrise.largeurPoint;
        final double we = largeurEtiquette(e);
        final double fin = barre
            ? math.max(xb, xa + 6 + we)
            : xa + MesuresFrise.rayonPoint + 4 + we;
        int ligne = 0;
        for (int k = 0; k < fins.length; k++) {
          if (fins[k] + 6 <= xa) {
            ligne = k;
            break;
          }
          if (fins[k] < fins[ligne]) ligne = k;
        }
        final bool place = fins[ligne] + 6 <= xa;
        fins[ligne] = math.max(fins[ligne], fin);
        final double yc =
            y0 + MesuresFrise.margeCouloir + (ligne + 0.5) * MesuresFrise.ligne;
        r.add((
          element: e,
          couloir: ic,
          zone: barre
              ? Rect.fromLTRB(
                  xa,
                  yc - MesuresFrise.hauteurBarre / 2,
                  math.max(xb, xa + 2),
                  yc + MesuresFrise.hauteurBarre / 2,
                )
              : Rect.fromCircle(
                  center: Offset(xa, yc),
                  radius: MesuresFrise.rayonPoint,
                ),
          barre: barre,
          yc: yc,
          xEtiquette: barre && xb - xa > we + 10
              ? xa + 5
              : (barre ? xb + 4 : xa + MesuresFrise.rayonPoint + 4),
          place: place,
        ));
      }
    }
    return r;
  }
}

/// Dessin de la frise : ères en bandes de fond, axe gradué, couloirs,
/// points (jour précis) et barres (périodes), étiquettes sans
/// chevauchement.
///
/// Coût par image : proportionnel aux éléments VISIBLES ; mesuré avec
/// 1 000 événements sur 5 000 ans (test « mesure »).
class PeintreFrise extends CustomPainter {
  new({
    required this.couloirs,
    required this.camera,
    required this.calendrier,
    required this.catalogue,
    required this.couleurDe,
    required this.couleurCouloir,
    required this.palette,
    required this.style,
    required this.cache,
    required this.placement,
    this.largeurLibelles = 170,
    this.decalageY = 0,
    this.selection,
    this.correspondances,
    this.deplacement,
  });

  final List<Couloir> couloirs;
  final CameraFrise camera;
  final Calendrier calendrier;
  final CatalogueCalendriers catalogue;
  final Color Function(ElementFrise e) couleurDe;
  final Color Function(Couloir c) couleurCouloir;
  final PaletteUnivers palette;
  final TextStyle style;
  final CacheTextesFrise cache;
  final PlacementFrise placement;
  final double largeurLibelles;
  final double decalageY;
  final String? selection;

  /// Clés des éléments trouvés par la recherche (les autres s'estompent),
  /// `null` sans recherche.
  final Set<String>? correspondances;

  /// Élément en cours de déplacement : (clé, décalage en jours).
  final (String, double)? deplacement;

  @override
  void paint(Canvas canvas, Size taille) {
    placement.zones.clear();
    final double l = largeurLibelles;
    final double largeur = taille.width - l;
    if (largeur <= 0) return;
    final Rect zone = Rect.fromLTWH(l, 0, largeur, taille.height);
    canvas
      ..drawRect(Offset.zero & taille, Paint()..color = palette.fond)
      ..save()
      ..clipRect(zone);

    // 1. Ères : bandes de fond alternées.
    for (final BandeEre b in Graduations.eres(calendrier)) {
      final double x0 =
          l + math.max(-1, camera.versEcran(b.debut.clamp(-1e12, 1e12)));
      final double x1 =
          l + math.min(largeur + 1, camera.versEcran(b.fin.clamp(-1e12, 1e12)));
      if (x1 <= l || x0 >= taille.width) continue;
      canvas.drawRect(
        Rect.fromLTRB(x0, MesuresFrise.axe, x1, taille.height),
        Paint()
          ..color = (b.rang.isEven ? palette.surfaceBasse : palette.surface)
              .withValues(alpha: 0.7),
      );
      final TextPainter t = cache.texte(
        'ere:${b.nom}',
        b.nom.toUpperCase(),
        style.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
          color: palette.texteDiscret.withValues(alpha: 0.8),
        ),
        300,
      );
      final double xt = math.max(x0, l) + 8;
      if (xt + t.width < x1) {
        t.paint(
          canvas,
          Offset(
            xt,
            MesuresFrise.axe + (MesuresFrise.bandeEres - t.height) / 2,
          ),
        );
      }
      if (x0 > l) {
        canvas.drawLine(
          Offset(x0, MesuresFrise.axe),
          Offset(x0, taille.height),
          Paint()
            ..color = palette.or.withValues(alpha: 0.5)
            ..strokeWidth = 1.5,
        );
      }
    }

    // 2. Graduations : traits verticaux.
    final List<Graduation> graduations = Graduations.calculer(
      camera,
      largeur,
      calendrier,
      catalogue,
    );
    final Paint trait = Paint()..strokeWidth = 1;
    for (final Graduation g in graduations) {
      final double x = l + camera.versEcran(g.jour);
      trait.color = palette.traitDiscret.withValues(alpha: g.majeure ? 1 : 0.5);
      canvas.drawLine(
        Offset(x, MesuresFrise.axe),
        Offset(x, taille.height),
        trait,
      );
    }

    // 3. Couloirs et éléments.
    final int lignes = MesuresFrise.lignes(couloirs.length, taille.height);
    final double hc = MesuresFrise.hauteurCouloir(lignes);
    for (int ic = 0; ic < couloirs.length; ic++) {
      final double y = MesuresFrise.haut + (ic + 1) * hc - decalageY;
      if (y < MesuresFrise.haut || y - hc > taille.height) continue;
      canvas.drawLine(
        Offset(l, y),
        Offset(taille.width, y),
        Paint()..color = palette.traitDiscret,
      );
    }
    final Set<String>? trouves = correspondances;
    int etiquettes = 0;
    for (final ElementPlace x in PlacementsFrise.calculer(
      couloirs: couloirs,
      camera: camera,
      taille: taille,
      largeurLibelles: l,
      decalageY: decalageY,
      deplacement: deplacement,
      largeurEtiquette: (ElementFrise e) => cache
          .texte(e.cle, e.titre, style, MesuresFrise.largeurEtiquetteMax)
          .width,
    )) {
      final ElementFrise e = x.element;
      final TextPainter t = cache.texte(
        e.cle,
        e.titre,
        style,
        MesuresFrise.largeurEtiquetteMax,
      );
      final Color c = couleurDe(e);
      final bool estompe = trouves != null && !trouves.contains(e.cle);
      final Color cc = estompe ? c.withValues(alpha: 0.2) : c;
      final Rect zoneElement = x.zone;
      if (x.barre) {
        final RRect r = RRect.fromRectAndRadius(
          zoneElement,
          const Radius.circular(4),
        );
        canvas
          ..drawRRect(
            r,
            Paint()..color = cc.withValues(alpha: estompe ? 0.15 : 0.35),
          )
          ..drawRRect(
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = cc,
          );
      } else {
        canvas.drawCircle(
          zoneElement.center,
          MesuresFrise.rayonPoint,
          Paint()..color = cc,
        );
      }
      if (e.cle == selection) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            zoneElement.inflate(3),
            const Radius.circular(6),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = palette.texte,
        );
      }
      // Étiquette, si sa place est libre (et dans la limite par image).
      if ((x.place || e.cle == selection) && etiquettes < 400 && !estompe) {
        t.paint(
          canvas,
          Offset(math.max(x.xEtiquette, l + 2), x.yc - t.height / 2),
        );
        etiquettes++;
      }
      placement.zones.add((zoneElement.inflate(x.barre ? 0 : 2), e));
    }
    // 4. Axe du temps (au-dessus de tout).
    canvas
      ..restore()
      ..drawRect(
        Rect.fromLTWH(0, 0, taille.width, MesuresFrise.axe),
        Paint()..color = palette.surfacePlusBasse,
      )
      ..drawLine(
        const Offset(0, MesuresFrise.axe),
        Offset(taille.width, MesuresFrise.axe),
        Paint()..color = palette.traitDiscret,
      )
      ..save()
      ..clipRect(Rect.fromLTWH(l, 0, largeur, MesuresFrise.axe));
    for (final Graduation g in graduations) {
      final double x = l + camera.versEcran(g.jour);
      final TextPainter t = cache.texte(
        'g:${g.libelle}',
        g.libelle,
        style.copyWith(
          fontSize: 11,
          fontWeight: g.majeure ? FontWeight.w800 : FontWeight.w500,
          color: g.majeure ? palette.texte : palette.texteDiscret,
        ),
        Graduations.ecartMin * 2,
      );
      t.paint(canvas, Offset(x + 4, (MesuresFrise.axe - t.height) / 2));
      canvas.drawLine(
        Offset(x, MesuresFrise.axe - 6),
        Offset(x, MesuresFrise.axe),
        Paint()..color = palette.trait,
      );
    }
    // 5. Noms des couloirs, à gauche.
    canvas
      ..restore()
      ..drawRect(
        Rect.fromLTWH(0, 0, l, taille.height),
        Paint()..color = palette.surface,
      )
      ..drawLine(
        Offset(l, 0),
        Offset(l, taille.height),
        Paint()..color = palette.traitDiscret,
      )
      ..save()
      ..clipRect(Rect.fromLTWH(0, MesuresFrise.haut, l, taille.height));
    for (int ic = 0; ic < couloirs.length; ic++) {
      final Couloir co = couloirs[ic];
      final double y0 = MesuresFrise.haut + ic * hc - decalageY;
      if (y0 > taille.height || y0 + hc < MesuresFrise.haut) {
        continue;
      }
      final Color c = couleurCouloir(co);
      canvas.drawCircle(
        Offset(14, y0 + math.min(hc / 2, 31)),
        4,
        Paint()..color = c,
      );
      final TextPainter t = cache.texte(
        'c:${co.cle}',
        co.libelle,
        style.copyWith(fontWeight: FontWeight.w700, color: palette.texte),
        l - 30,
      );
      t.paint(canvas, Offset(24, y0 + math.min(hc / 2, 31) - t.height / 2));
      canvas.drawLine(
        Offset(0, y0 + hc),
        Offset(l, y0 + hc),
        Paint()..color = palette.traitDiscret,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PeintreFrise ancien) =>
      ancien.couloirs != couloirs ||
      ancien.camera != camera ||
      ancien.decalageY != decalageY ||
      ancien.selection != selection ||
      ancien.correspondances != correspondances ||
      ancien.deplacement != deplacement ||
      ancien.calendrier != calendrier ||
      ancien.palette != palette ||
      ancien.largeurLibelles != largeurLibelles;
}
