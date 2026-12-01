import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/domain/graduations.dart';
import 'package:projet_univers/features/chronologie/presentation/peintre_frise.dart';
import 'package:projet_univers/features/export/domain/svg.dart';

/// La frise en SVG vectoriel : mêmes ères, graduations, couloirs et
/// placement que l'écran (voir [PlacementsFrise]).
abstract final class SvgFrise {
  /// Largeur estimée d'une étiquette (police de 11 px).
  static double largeurEtiquette(String titre) =>
      math.min(MesuresFrise.largeurEtiquetteMax, titre.length * 6.3);

  static String generer({
    required List<Couloir> couloirs,
    required CameraFrise camera,
    required Size taille,
    required Calendrier calendrier,
    required CatalogueCalendriers catalogue,
    required Color Function(ElementFrise e) couleurDe,
    required Color Function(Couloir c) couleurCouloir,
    required PaletteUnivers palette,
    double largeurLibelles = 170,
  }) {
    final PaletteUnivers p = palette;
    final double l = largeurLibelles;
    final double largeur = taille.width - l;
    final EcrivainSvg svg = EcrivainSvg(Offset.zero & taille, fond: p.fond);

    // Ères.
    for (final BandeEre b in Graduations.eres(calendrier)) {
      final double x0 = math.max(
        l,
        l + camera.versEcran(b.debut.clamp(-1e12, 1e12)),
      );
      final double x1 = math.min(
        taille.width,
        l + camera.versEcran(b.fin.clamp(-1e12, 1e12)),
      );
      if (x1 <= x0) continue;
      svg
        ..rect(
          Rect.fromLTRB(x0, MesuresFrise.axe, x1, taille.height),
          remplissage: b.rang.isEven ? p.surfaceBasse : p.surface,
        )
        ..texte(
          b.nom.toUpperCase(),
          Offset(x0 + 8, MesuresFrise.axe + 3),
          couleur: p.texteDiscret,
          taille: 10,
          gras: true,
        );
    }

    // Graduations et axe.
    svg.rect(
      Rect.fromLTWH(0, 0, taille.width, MesuresFrise.axe),
      remplissage: p.surfacePlusBasse,
    );
    for (final Graduation g in Graduations.calculer(
      camera,
      largeur,
      calendrier,
      catalogue,
    )) {
      final double x = l + camera.versEcran(g.jour);
      svg
        ..ligne(
          Offset(x, MesuresFrise.axe),
          Offset(x, taille.height),
          p.traitDiscret,
        )
        ..texte(
          g.libelle,
          Offset(x + 4, 13),
          couleur: g.majeure ? p.texte : p.texteDiscret,
          taille: 11,
          gras: g.majeure,
        );
    }

    // Couloirs.
    final double hc = MesuresFrise.hauteurCouloir(
      MesuresFrise.lignes(couloirs.length, taille.height),
    );
    svg.rect(
      Rect.fromLTWH(0, MesuresFrise.axe, l, taille.height),
      remplissage: p.surface,
    );
    for (int ic = 0; ic < couloirs.length; ic++) {
      final double y0 = MesuresFrise.haut + ic * hc;
      if (y0 > taille.height) break;
      final Couloir co = couloirs[ic];
      final double yt = y0 + math.min(hc / 2, 31);
      svg
        ..ligne(
          Offset(0, y0 + hc),
          Offset(taille.width, y0 + hc),
          p.traitDiscret,
        )
        ..cercle(Offset(14, yt), 4, couleurCouloir(co))
        ..texte(
          co.libelle,
          Offset(24, yt - 7),
          couleur: p.texte,
          taille: 11,
          gras: true,
        );
    }

    // Éléments.
    for (final ElementPlace x in PlacementsFrise.calculer(
      couloirs: couloirs,
      camera: camera,
      taille: taille,
      largeurLibelles: l,
      largeurEtiquette: (ElementFrise e) => largeurEtiquette(e.titre),
    )) {
      final Color c = couleurDe(x.element);
      if (x.barre) {
        svg.rect(
          x.zone,
          remplissage: c.withValues(alpha: 0.35),
          trait: c,
          epaisseur: 1.2,
          rayon: 4,
        );
      } else {
        svg.cercle(x.zone.center, MesuresFrise.rayonPoint, c);
      }
      if (x.place) {
        svg.texte(
          x.element.titre,
          Offset(math.max(x.xEtiquette, l + 2), x.yc - 7),
          couleur: p.texte,
          taille: 11,
        );
      }
    }
    return svg.fin();
  }
}
