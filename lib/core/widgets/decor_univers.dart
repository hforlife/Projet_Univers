import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';

/// Décor de fond des pages : halos colorés sur la nuit (thème sombre) ou
/// grain de papier (thème clair). Dessiné en code, une fois (aucune image
/// à télécharger ni à livrer).
class FondUnivers extends StatelessWidget {
  const new({required this.child, this.intensite = 1, super.key});

  final Widget child;

  /// 1 : décor complet (accueil) ; plus bas pour les pages de travail.
  final double intensite;

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PeintreFond(
                palette: style.palette,
                parchemin: style.parchemin,
                intensite: intensite,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _PeintreFond extends CustomPainter {
  new({
    required this.palette,
    required this.parchemin,
    required this.intensite,
  });

  final PaletteUnivers palette;
  final bool parchemin;
  final double intensite;

  @override
  void paint(Canvas canvas, Size taille) {
    if (taille.isEmpty) return;
    final Rect r = Offset.zero & taille;
    canvas.drawRect(r, Paint()..color = palette.fond);

    // Halos : en haut à gauche, en bas à droite, au centre en haut.
    final List<(Alignment, double)> positions = <(Alignment, double)>[
      (const Alignment(-0.9, -1), 0.9),
      (const Alignment(1, 0.9), 0.8),
      (const Alignment(0.3, -0.6), 0.55),
    ];
    for (int i = 0; i < positions.length && i < palette.lueurs.length; i++) {
      final (Alignment a, double rayon) = positions[i];
      final Color c = palette.lueurs[i];
      final Offset centre = a.alongSize(taille);
      final double rPx = taille.longestSide * rayon;
      canvas.drawCircle(
        centre,
        rPx,
        Paint()
          ..shader = ui.Gradient.radial(centre, rPx, <Color>[
            c.withValues(alpha: c.a * intensite),
            c.withValues(alpha: 0),
          ]),
      );
    }

    // Grain : fibres de papier, ou poussière d'étoiles.
    final math.Random hasard = math.Random(7);
    final int n = math.min(
      2400,
      (taille.width * taille.height / (parchemin ? 700 : 2600)).round(),
    );
    final Float32List points = Float32List(n * 2);
    for (int i = 0; i < n; i++) {
      points[2 * i] = hasard.nextDouble() * taille.width;
      points[2 * i + 1] = hasard.nextDouble() * taille.height;
    }
    canvas.drawRawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..strokeWidth = parchemin ? 1.4 : 1.1
        ..strokeCap = StrokeCap.round
        ..color = (parchemin ? const Color(0xFF7A5C34) : palette.texte)
            .withValues(alpha: (parchemin ? 0.08 : 0.12) * intensite),
    );

    _vignette(canvas, r, taille);
  }

  /// Vignette douce sur les bords.
  void _vignette(Canvas canvas, Rect r, Size taille) {
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          r.center,
          taille.longestSide * 0.75,
          <Color>[
            const Color(0x00000000),
            (parchemin ? const Color(0xFF6B4A22) : const Color(0xFF000000))
                .withValues(alpha: (parchemin ? 0.10 : 0.35) * intensite),
          ],
          <double>[0.55, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_PeintreFond old) =>
      old.palette != palette ||
      old.parchemin != parchemin ||
      old.intensite != intensite;
}

/// Filet décoratif : trait — losange — trait, dégradé or.
class Ornement extends StatelessWidget {
  const new({this.largeur = 220, this.couleur, super.key});

  final double largeur;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final Color c = couleur ?? StyleUnivers.de(context).palette.or;
    Widget trait(bool versGauche) => Expanded(
      child: Container(
        height: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: versGauche
                ? <Color>[c.withValues(alpha: 0), c]
                : <Color>[c, c.withValues(alpha: 0)],
          ),
        ),
      ),
    );
    return SizedBox(
      width: largeur,
      child: Row(
        children: <Widget>[
          trait(true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espacements.s),
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  border: Border.all(color: c, width: 1.2),
                ),
              ),
            ),
          ),
          trait(false),
        ],
      ),
    );
  }
}

/// Intertitre gravé (capitales Cinzel) souligné d'un filet, comme dans
/// un traité ou un bestiaire.
class TitreSection extends StatelessWidget {
  const new(this.texte, {this.couleur, this.action, super.key});

  final String texte;
  final Color? couleur;

  /// Bouton à droite du titre (facultatif).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    final Color c = couleur ?? style.palette.or;
    return Padding(
      padding: const EdgeInsets.only(top: Espacements.l, bottom: Espacements.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                // Cinzel dessine les minuscules en petites capitales.
                child: Text(
                  texte,
                  style: style.titreSection.copyWith(color: c),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: Espacements.xs),
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  c.withValues(alpha: 0.7),
                  c.withValues(alpha: 0.05),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte bordée d'un liseré coloré à gauche (couleur du type, de la
/// faction…), comme les fiches d'un codex.
class CarteBordee extends StatelessWidget {
  const new({
    required this.couleur,
    required this.child,
    this.padding = const EdgeInsets.all(Espacements.m),
    this.surTap,
    super.key,
  });

  final Color couleur;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? surTap;

  @override
  Widget build(BuildContext context) {
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final BorderRadius rayon = BorderRadius.circular(Rayons.moyen);
    return Material(
      color: p.surfaceBasse,
      shape: RoundedRectangleBorder(
        borderRadius: rayon,
        side: BorderSide(color: p.traitDiscret),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: surTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: couleur, width: 4)),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Citation « carnet de voyage » : papier clair, écriture manuscrite,
/// signature en bas à droite.
class CarteCitation extends StatelessWidget {
  const new({required this.child, this.auteur, super.key});

  final Widget child;
  final String? auteur;

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    final PaletteUnivers p = style.palette;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: Espacements.s),
      padding: const EdgeInsets.fromLTRB(
        Espacements.l,
        Espacements.m,
        Espacements.l,
        Espacements.m,
      ),
      decoration: BoxDecoration(
        color: p.papierCitation,
        borderRadius: BorderRadius.circular(Rayons.moyen),
        border: Border(
          top: BorderSide(color: p.encreCitation.withValues(alpha: 0.6)),
          bottom: BorderSide(color: p.encreCitation, width: 3),
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: style.citation,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            child,
            if (auteur case final String a)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  '– $a',
                  style: style.citation.copyWith(
                    fontStyle: FontStyle.italic,
                    color: p.violet,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Médaillon : cercle cerclé d'or avec une initiale ou une icône
/// (blason d'un coffre, d'une fiche sans image).
class Medaillon extends StatelessWidget {
  const new({
    required this.couleur,
    this.texte,
    this.icone,
    this.taille = 56,
    super.key,
  });

  final Color couleur;
  final String? texte;
  final IconData? icone;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: <Color>[
            Color.lerp(couleur, Colors.white, 0.15)!,
            Color.lerp(couleur, Colors.black, 0.45)!,
          ],
        ),
        border: Border.all(color: p.or, width: taille / 22),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x55000000), blurRadius: 8),
        ],
      ),
      child: icone != null
          ? Icon(icone, color: Colors.white, size: taille * 0.48)
          : Text(
              (texte ?? '?').characters.take(2).toString().toUpperCase(),
              style: TextStyle(
                fontFamily: Polices.capitales,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                fontSize: taille * 0.36,
              ),
            ),
    );
  }
}

/// Constellation décorative : étoiles reliées, aux couleurs des types de
/// fiches, comme un graphe d'univers vu de loin (accueil).
class Constellation extends StatelessWidget {
  const new({required this.couleurs, this.graine = 3, super.key});

  final List<Color> couleurs;
  final int graine;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _PeintreConstellation(
        couleurs: couleurs,
        graine: graine,
        trait: StyleUnivers.de(context).palette.or,
      ),
    ),
  );
}

class _PeintreConstellation extends CustomPainter {
  new({required this.couleurs, required this.graine, required this.trait});

  final List<Color> couleurs;
  final int graine;
  final Color trait;

  @override
  void paint(Canvas canvas, Size taille) {
    if (taille.isEmpty || couleurs.isEmpty) return;
    final math.Random h = math.Random(graine);
    final Offset centre = taille.center(Offset.zero);
    final double rayon = taille.shortestSide * 0.46;
    // Spirale de Fermat : répartition régulière dans le disque.
    const int n = 46;
    final List<Offset> points = <Offset>[
      for (int i = 0; i < n; i++)
        centre +
            Offset.fromDirection(
              i * 2.39996 + h.nextDouble() * 0.3,
              rayon * math.sqrt((i + 0.5) / n) * (0.85 + h.nextDouble() * 0.2),
            ),
    ];
    final Paint ligne = Paint()
      ..strokeWidth = 1
      ..color = trait.withValues(alpha: 0.22);
    for (int i = 0; i < n; i++) {
      for (int j = i + 1; j < n; j++) {
        final double d = (points[i] - points[j]).distance;
        if (d < rayon * 0.34 && h.nextDouble() < 0.55) {
          canvas.drawLine(points[i], points[j], ligne);
        }
      }
    }
    for (int i = 0; i < n; i++) {
      final Color c = couleurs[i % couleurs.length];
      final double r = 3 + h.nextDouble() * (i < 6 ? 9 : 4);
      canvas
        ..drawCircle(
          points[i],
          r * 3.2,
          Paint()
            ..shader = ui.Gradient.radial(points[i], r * 3.2, <Color>[
              c.withValues(alpha: 0.35),
              c.withValues(alpha: 0),
            ]),
        )
        ..drawCircle(points[i], r, Paint()..color = c);
    }
    // Anneaux d'orbite.
    final Paint anneau = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = trait.withValues(alpha: 0.18);
    canvas
      ..drawCircle(centre, rayon * 1.04, anneau)
      ..drawCircle(centre, rayon * 0.62, anneau);
  }

  @override
  bool shouldRepaint(_PeintreConstellation old) =>
      old.graine != graine || old.trait != trait || old.couleurs != couleurs;
}
