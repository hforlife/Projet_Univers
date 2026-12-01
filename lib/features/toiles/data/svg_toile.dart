import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/export/domain/svg.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_fleche.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/peintre_toile.dart';
import 'package:projet_univers/features/toiles/presentation/ressources_toile.dart';

/// Une toile en SVG vectoriel : groupes, cartes (texte, fiches, images,
/// liens) et flèches, dans la `zone` du plan.
abstract final class SvgToile {
  /// Texte lisible d'une carte Markdown (sans `#`, `**`, `[[…]]`).
  static String texteBrut(String markdown) {
    final (String sansLiens, _) = Wikilien.reecrireEnTexte(
      markdown,
      (LienTrouve l) => l.alias ?? l.cible,
    );
    return sansLiens
        .split('\n')
        .map(
          (String l) => l
              .replaceFirst(RegExp(r'^\s{0,3}#{1,6}\s+'), '')
              .replaceFirst(RegExp(r'^\s*[-*+]\s+'), '• ')
              .replaceAll(RegExp(r'\*\*|__|\*|_|`'), ''),
        )
        .join('\n');
  }

  static String generer(
    Toile toile, {
    required Rect zone,
    required PaletteUnivers palette,
    ApercuCarteFiche? Function(String chemin)? fiche,
    String Function(String fichier)? cheminImage,
  }) {
    final EcrivainSvg svg = EcrivainSvg(zone, fond: palette.fond);
    final PaletteUnivers p0 = palette;
    bool visible(ElementToile e) => GeometrieToile.rect(e).overlaps(zone);

    // 1. Groupes, dessous.
    for (final ElementToile e in toile.elements) {
      if (e is! ElementGroupe || !visible(e)) continue;
      final Rect r = GeometrieToile.rect(e);
      final Color c = CouleursToile.de(e.couleur) ?? p0.trait;
      svg.rect(
        r,
        remplissage: c.withValues(alpha: 0.08),
        trait: c.withValues(alpha: 0.6),
        epaisseur: 2,
        rayon: 12,
      );
      if (e.libelle case final String l) {
        svg.texte(
          l,
          r.topLeft + const Offset(4, -24),
          couleur: c,
          taille: 16,
          gras: true,
        );
      }
    }

    // 2. Flèches.
    for (final ConnexionToile c in toile.connexions) {
      final ElementToile? a = toile.element(c.de);
      final ElementToile? b = toile.element(c.vers);
      if (a == null || b == null) continue;
      final Rect ra = GeometrieToile.rect(a);
      final Rect rb = GeometrieToile.rect(b);
      if (!ra.expandToInclude(rb).overlaps(zone)) continue;
      final TraceCalcule t = GeometrieFleche.tracer(
        ra,
        rb,
        coteDe: c.coteDe,
        coteVers: c.coteVers,
        trace: c.trace ?? TraceFleche.courbe,
      );
      final Color couleur = CouleursToile.de(c.couleur) ?? p0.texteDiscret;
      svg.courbe(t.de, t.c1, t.c2, t.vers, couleur);
      if ((c.extremiteVers ?? ExtremiteToile.fleche) == ExtremiteToile.fleche) {
        _pointe(svg, t.c2, t.vers, couleur);
      }
      if ((c.extremiteDe ?? ExtremiteToile.aucune) == ExtremiteToile.fleche) {
        _pointe(svg, t.c1, t.de, couleur);
      }
      if (c.libelle case final String l when l.trim().isNotEmpty) {
        final Offset m = t.point(0.5);
        svg
          ..rect(
            Rect.fromCenter(center: m, width: l.length * 7.0 + 14, height: 22),
            remplissage: p0.surfaceHaute,
            rayon: 6,
          )
          ..texte(
            l,
            m + const Offset(0, -9),
            couleur: p0.texte,
            taille: 12,
            ancre: 'middle',
          );
      }
    }

    // 3. Cartes.
    for (final ElementToile e in toile.elements) {
      if (e is ElementGroupe || !visible(e)) continue;
      final Rect r = GeometrieToile.rect(e);
      final Color? c = CouleursToile.de(e.couleur);
      svg.rect(
        r,
        remplissage: p0.surfaceBasse,
        trait: c ?? p0.traitDiscret,
        epaisseur: c == null ? 1 : 2,
        rayon: 12,
      );
      final Rect dedans = r.deflate(14);
      switch (e) {
        case ElementTexte(:final String texte):
          svg.paragraphe(
            texteBrut(texte),
            dedans.topLeft,
            dedans.width,
            dedans.height,
            couleur: p0.texte,
          );
        case ElementFichier(:final String fichier):
          final ApercuCarteFiche? a = fiche?.call(fichier);
          final Color couleur = a?.couleur ?? p0.or;
          svg.rect(
            Rect.fromLTWH(r.left, r.top + 6, 5, math.max(0, r.height - 12)),
            remplissage: couleur,
          );
          double y = dedans.top;
          if (a != null) {
            svg.texte(
              a.libelleType.toUpperCase(),
              Offset(dedans.left, y),
              couleur: couleur,
              taille: 11,
              gras: true,
            );
            y += 20;
          }
          svg.texte(
            a?.titre ?? p.posix.basenameWithoutExtension(fichier),
            Offset(dedans.left, y),
            couleur: p0.texte,
            taille: 18,
            gras: true,
          );
          y += 28;
          for (final (String l, String v)
              in a?.champs ?? const <(String, String)>[]) {
            if (y + 18 > dedans.bottom) break;
            svg.texte(
              '$l : $v',
              Offset(dedans.left, y),
              couleur: p0.texteDiscret,
              taille: 12,
            );
            y += 18;
          }
        case ElementImage(:final String fichier):
          svg.image(cheminImage?.call(fichier) ?? fichier, r);
        case ElementLien(:final String url):
          svg.paragraphe(
            url,
            dedans.topLeft,
            dedans.width,
            dedans.height,
            couleur: p0.or,
          );
        default:
      }
    }
    return svg.fin();
  }

  /// Pointe de flèche en [bout], dans le prolongement de [avant].
  static void _pointe(EcrivainSvg svg, Offset avant, Offset bout, Color c) {
    final Offset d = bout - avant;
    final double l = d.distance;
    if (l == 0) return;
    final Offset u = d / l;
    final Offset n = Offset(-u.dy, u.dx);
    const double taille = 12;
    svg.polygone(<Offset>[
      bout,
      bout - u * taille + n * (taille / 2),
      bout - u * taille - n * (taille / 2),
    ], c);
  }
}
