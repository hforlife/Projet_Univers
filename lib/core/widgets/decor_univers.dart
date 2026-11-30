import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';

/// Fond des pages : la couleur de fond du thème, sans décor (le style
/// « atelier » est plat). Gardé comme point unique si un décor revient.
class FondUnivers extends StatelessWidget {
  const new({required this.child, this.intensite = 1, super.key});

  final Widget child;

  /// Sans effet depuis le style « atelier » (gardé pour compatibilité).
  final double intensite;

  @override
  // Un Material (pas un ColoredBox) : les ListTile dessinent dessus.
  Widget build(BuildContext context) =>
      Material(color: StyleUnivers.de(context).palette.fond, child: child);
}

/// Filet discret : un trait fin qui s'efface vers les bords.
class Ornement extends StatelessWidget {
  const new({this.largeur = 220, this.couleur, super.key});

  final double largeur;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final Color c = couleur ?? StyleUnivers.de(context).palette.trait;
    return Container(
      width: largeur,
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[c.withValues(alpha: 0), c, c.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// Intertitre discret (petit, gras, espacé), avec une action facultative
/// à droite.
class TitreSection extends StatelessWidget {
  const new(this.texte, {this.couleur, this.action, super.key});

  final String texte;
  final Color? couleur;

  /// Bouton à droite du titre (facultatif).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    return Padding(
      padding: const EdgeInsets.only(top: Espacements.l, bottom: Espacements.s),
      child: Row(
        children: <Widget>[
          Expanded(
            // Casse d'origine : lue telle quelle par les lecteurs d'écran.
            child: Text(
              texte,
              style: couleur == null
                  ? style.titreSection
                  : style.titreSection.copyWith(color: couleur),
            ),
          ),
          ?action,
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
            border: Border(left: BorderSide(color: couleur, width: 3)),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Citation : fond légèrement relevé, filet d'accent à gauche, italique,
/// auteur en bas à droite.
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
        Espacements.m,
        Espacements.s + 2,
        Espacements.m,
        Espacements.s + 2,
      ),
      decoration: BoxDecoration(
        color: p.papierCitation,
        borderRadius: BorderRadius.circular(Rayons.petit),
        border: Border(left: BorderSide(color: p.or, width: 3)),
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
                  style: style.citation.copyWith(color: p.texteDiscret),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Médaillon : carré arrondi teinté de la couleur du type, avec les
/// initiales (« Awa Kanté » → « AK ») ou une icône.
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

  /// Initiales d'un nom : premières lettres des deux premiers mots.
  static String initiales(String nom) {
    final List<String> mots = <String>[
      for (final String m in nom.trim().split(RegExp(r'[\s\-_]+')))
        if (m.isNotEmpty && RegExp(r'\p{L}|\d', unicode: true).hasMatch(m)) m,
    ];
    if (mots.isEmpty) return '?';
    String premiere(String m) => m.characters.firstWhere(
      (String c) => RegExp(r'\p{L}|\d', unicode: true).hasMatch(c),
      orElse: () => m.characters.first,
    );
    return (mots.length == 1
            ? mots.first.characters.take(2).toString()
            : premiere(mots[0]) + premiere(mots[1]))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final Color fond = Color.alphaBlend(
      couleur.withValues(alpha: 0.2),
      p.surfaceBasse,
    );
    return Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(taille * 0.24),
        border: Border.all(color: couleur.withValues(alpha: 0.45)),
      ),
      child: icone != null && texte == null
          ? Icon(icone, color: couleur, size: taille * 0.46)
          : Text(
              initiales(texte ?? '?'),
              style: TextStyle(
                fontFamily: Polices.titres,
                fontWeight: FontWeight.w800,
                color: Color.lerp(couleur, p.texte, 0.25),
                fontSize: taille * 0.36,
                letterSpacing: -0.5,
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
