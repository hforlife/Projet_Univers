import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as chemins;
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Couleurs d'affichage des couleurs JSON Canvas (les six couleurs
/// prédéfinies d'Obsidian, ou la valeur `#RRGGBB`).
abstract final class CouleursToile {
  static const List<Color> prefinies = <Color>[
    Color(0xFFFB464C), // 1 rouge
    Color(0xFFE9973F), // 2 orange
    Color(0xFFE0DE71), // 3 jaune
    Color(0xFF44CF6E), // 4 vert
    Color(0xFF53DFDD), // 5 cyan
    Color(0xFFA882FF), // 6 violet
  ];

  static Color? de(CouleurToile? c) {
    if (c == null) return null;
    if (c.prefinie case final int n) return prefinies[n - 1];
    if (c.argb case final int v) return Color(v);
    return null;
  }
}

/// Aperçu en lecture seule d'une toile (zoom et déplacement libres).
class ApercuToile extends StatefulWidget {
  const new({required this.toile, super.key});

  final Toile toile;

  @override
  State<ApercuToile> createState() => _ApercuToileState();
}

class _ApercuToileState extends State<ApercuToile> {
  final TransformationController _vue = TransformationController();
  Size? _cadre;

  static const double _marge = 80;

  /// Rectangle qui englobe tous les éléments.
  static Rect bornes(Toile t) {
    if (t.elements.isEmpty) return Rect.zero;
    double g = double.infinity;
    double h = double.infinity;
    double d = -double.infinity;
    double b = -double.infinity;
    for (final ElementToile e in t.elements) {
      g = math.min(g, e.x.toDouble());
      h = math.min(h, e.y.toDouble());
      d = math.max(d, (e.x + e.largeur).toDouble());
      b = math.max(b, (e.y + e.hauteur).toDouble());
    }
    return Rect.fromLTRB(g, h, d, b);
  }

  @override
  void dispose() {
    _vue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Rect r = bornes(widget.toile).inflate(_marge);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final Size cadre = c.biggest;
        if (_cadre != cadre && !r.isEmpty) {
          _cadre = cadre;
          // Toute la toile visible au départ.
          final double e = math.min(
            1,
            math.min(cadre.width / r.width, cadre.height / r.height),
          );
          _vue.value = Matrix4.identity()
            ..translateByDouble(
              (cadre.width - r.width * e) / 2,
              (cadre.height - r.height * e) / 2,
              0,
              1,
            )
            ..scaleByDouble(e, e, 1, 1);
        }
        return InteractiveViewer(
          transformationController: _vue,
          constrained: false,
          minScale: 0.1,
          maxScale: 4,
          boundaryMargin: const EdgeInsets.all(double.infinity),
          child: SizedBox(
            width: math.max(r.width, 1),
            height: math.max(r.height, 1),
            child: CustomPaint(
              painter: PeintreApercuToile(
                toile: widget.toile,
                origine: r.topLeft,
                style: StyleUnivers.de(context),
                textes: Theme.of(context).textTheme,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Dessin d'une toile : groupes, flèches, puis cartes.
class PeintreApercuToile extends CustomPainter {
  new({
    required this.toile,
    required this.origine,
    required this.style,
    required this.textes,
  });

  final Toile toile;
  final Offset origine;
  final StyleUnivers style;
  final TextTheme textes;

  Rect _rect(ElementToile e) => Rect.fromLTWH(
    e.x - origine.dx,
    e.y - origine.dy,
    e.largeur.toDouble(),
    e.hauteur.toDouble(),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final PaletteUnivers p = style.palette;
    // Groupes d'abord (fond).
    for (final ElementGroupe g in toile.elements.whereType<ElementGroupe>()) {
      final Rect r = _rect(g);
      final Color c = CouleursToile.de(g.couleur) ?? p.trait;
      final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
      canvas
        ..drawRRect(rr, Paint()..color = c.withValues(alpha: 0.08))
        ..drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = c.withValues(alpha: 0.7),
        );
      if (g.libelle case final String l) {
        _texte(
          canvas,
          l,
          r.topLeft + const Offset(4, -30),
          r.width,
          textes.titleMedium!.copyWith(color: c),
          lignes: 1,
        );
      }
    }
    // Flèches.
    for (final ConnexionToile c in toile.connexions) {
      final ElementToile? a = toile.element(c.de);
      final ElementToile? b = toile.element(c.vers);
      if (a == null || b == null) continue;
      _fleche(canvas, c, _rect(a), _rect(b));
    }
    // Cartes.
    for (final ElementToile e in toile.elements) {
      if (e is ElementGroupe) continue;
      _carte(canvas, e);
    }
  }

  void _carte(Canvas canvas, ElementToile e) {
    final PaletteUnivers p = style.palette;
    final Rect r = _rect(e);
    final Color bord = CouleursToile.de(e.couleur) ?? p.traitDiscret;
    final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
    canvas
      ..drawRRect(rr, Paint()..color = p.surfaceHaute)
      ..drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = e.couleur == null ? 1 : 2.5
          ..color = bord,
      );
    final Rect interieur = r.deflate(Espacements.m);
    final (String titre, String? corps) = switch (e) {
      ElementTexte(:final String texte) => ('', texte),
      ElementFichier(:final String fichier, :final String? sousChemin) => (
        chemins.posix.basenameWithoutExtension(fichier) + (sousChemin ?? ''),
        fichier,
      ),
      ElementImage(:final String fichier) => (
        chemins.posix.basename(fichier),
        null,
      ),
      ElementLien(:final String url) => (url, null),
      ElementGroupe() => ('', null),
      ElementInconnu(:final String codeType) => ('« $codeType »', null),
    };
    double y = interieur.top;
    if (titre.isNotEmpty) {
      y += _texte(
        canvas,
        titre,
        Offset(interieur.left, y),
        interieur.width,
        textes.titleLarge!.copyWith(color: p.texte, fontSize: 18),
        lignes: 2,
      );
    }
    if (corps != null && y < interieur.bottom) {
      _texte(
        canvas,
        corps,
        Offset(interieur.left, y + 2),
        interieur.width,
        textes.bodyMedium!.copyWith(
          color: titre.isEmpty ? p.texte : p.texteDiscret,
        ),
        lignes: math.max(1, ((interieur.bottom - y) / 21).floor()),
      );
    }
  }

  /// Écrit [texte] et renvoie la hauteur utilisée.
  double _texte(
    Canvas canvas,
    String texte,
    Offset position,
    double largeur,
    TextStyle style, {
    required int lignes,
  }) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: texte, style: style),
      textDirection: TextDirection.ltr,
      maxLines: lignes,
      ellipsis: '…',
    )..layout(maxWidth: math.max(largeur, 1));
    final double h = tp.height;
    tp
      ..paint(canvas, position)
      ..dispose();
    return h;
  }

  static Offset _ancre(Rect r, CoteToile? cote, Offset vers) => switch (cote) {
    CoteToile.haut => r.topCenter,
    CoteToile.droite => r.centerRight,
    CoteToile.bas => r.bottomCenter,
    CoteToile.gauche => r.centerLeft,
    // Sans côté : le bord le plus proche de l'autre élément.
    null => _bordVers(r, vers),
  };

  static Offset _bordVers(Rect r, Offset cible) {
    final Offset d = cible - r.center;
    if (d.dx.abs() * r.height > d.dy.abs() * r.width) {
      return d.dx > 0 ? r.centerRight : r.centerLeft;
    }
    return d.dy > 0 ? r.bottomCenter : r.topCenter;
  }

  void _fleche(Canvas canvas, ConnexionToile c, Rect a, Rect b) {
    final Color couleur =
        CouleursToile.de(c.couleur) ?? style.palette.texteDiscret;
    final Offset de = _ancre(a, c.coteDe, b.center);
    final Offset vers = _ancre(b, c.coteVers, a.center);
    final Paint trait = Paint()
      ..color = couleur
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(de, vers, trait);
    void pointe(Offset bout, Offset depuis) {
      final double angle = (bout - depuis).direction;
      final Path f = Path()
        ..moveTo(bout.dx, bout.dy)
        ..lineTo(
          bout.dx - 14 * math.cos(angle - 0.4),
          bout.dy - 14 * math.sin(angle - 0.4),
        )
        ..lineTo(
          bout.dx - 14 * math.cos(angle + 0.4),
          bout.dy - 14 * math.sin(angle + 0.4),
        )
        ..close();
      canvas.drawPath(f, Paint()..color = couleur);
    }

    // Par défaut (JSON Canvas) : flèche à l'arrivée seulement.
    if ((c.extremiteVers ?? ExtremiteToile.fleche) == ExtremiteToile.fleche) {
      pointe(vers, de);
    }
    if (c.extremiteDe == ExtremiteToile.fleche) pointe(de, vers);
    if (c.libelle case final String l when l.isNotEmpty) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: l,
          style: textes.labelMedium!.copyWith(color: style.palette.texte),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: 220);
      final Offset milieu = Offset.lerp(de, vers, 0.5)!;
      final Rect fond = Rect.fromCenter(
        center: milieu,
        width: tp.width + 12,
        height: tp.height + 6,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(fond, const Radius.circular(6)),
        Paint()..color = style.palette.fond,
      );
      tp
        ..paint(canvas, fond.topLeft + const Offset(6, 3))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(PeintreApercuToile old) =>
      old.toile != toile || old.origine != origine || old.style != style;
}
