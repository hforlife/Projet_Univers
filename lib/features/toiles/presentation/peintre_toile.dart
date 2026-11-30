import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as chemins;
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';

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

/// Mises en page de texte gardées d'une image à l'autre : un texte n'est
/// mis en page qu'une fois (en coordonnées du monde), puis seulement
/// redessiné, quel que soit le zoom.
class CacheRenduToile extends ChangeNotifier {
  final Map<String, RenduCarte> _parId = <String, RenduCarte>{};

  /// Mises en page autorisées par image : au-delà, la carte est dessinée
  /// sans texte et complétée aux images suivantes (pas d'à-coup quand
  /// des centaines de cartes apparaissent d'un coup).
  static const int budgetParImage = 60;
  int _budget = budgetParImage;
  bool _enRetard = false;

  /// Du texte reste à mettre en page (images suivantes).
  bool get enRetard => _enRetard;

  /// Début d'une image.
  void nouvelleImage() {
    _budget = budgetParImage;
    _enRetard = false;
  }

  /// Fin d'une image : redemande une image s'il reste du texte à mettre
  /// en page.
  void finImage() {
    if (!_enRetard) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_parId.isNotEmpty || _libelles.isNotEmpty) notifyListeners();
    });
  }

  final Map<String, TextPainter> _libelles = <String, TextPainter>{};

  int get taille => _parId.length;

  /// Textes mis en page de [e], ou `null` si le budget de l'image est
  /// épuisé (ils viendront à l'image suivante).
  RenduCarte? rendu(
    ElementToile e,
    StyleUnivers style,
    TextTheme textes, {
    required bool resume,
  }) {
    final String cle = '${e.codeType}|${e.largeur}|$resume|${_contenu(e)}';
    final RenduCarte? r = _parId[e.id];
    if (r != null && r.cle == cle) return r;
    if (_budget <= 0) {
      _enRetard = true;
      return null;
    }
    _budget--;
    r?.liberer();
    final RenduCarte nouveau = RenduCarte.pour(
      e,
      cle,
      style,
      textes,
      resume: resume,
    );
    _parId[e.id] = nouveau;
    return nouveau;
  }

  TextPainter libelle(String texte, TextStyle style) {
    final TextPainter? tp = _libelles[texte];
    if (tp != null) return tp;
    final TextPainter n = TextPainter(
      text: TextSpan(text: texte, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: 260);
    _libelles[texte] = n;
    return n;
  }

  /// Oublie les éléments disparus.
  void elaguer(Set<String> ids) {
    _parId.removeWhere((String id, RenduCarte r) {
      if (ids.contains(id)) return false;
      r.liberer();
      return true;
    });
    if (_libelles.length > 400) {
      for (final TextPainter t in _libelles.values) {
        t.dispose();
      }
      _libelles.clear();
    }
  }

  void vider() {
    _enRetard = false;
    for (final RenduCarte r in _parId.values) {
      r.liberer();
    }
    _parId.clear();
    for (final TextPainter t in _libelles.values) {
      t.dispose();
    }
    _libelles.clear();
  }

  static String _contenu(ElementToile e) => switch (e) {
    ElementTexte(:final String texte) => texte,
    ElementFichier(:final String fichier, :final String? sousChemin) =>
      '$fichier${sousChemin ?? ''}',
    ElementImage(:final String fichier) => fichier,
    ElementLien(:final String url) => url,
    ElementGroupe(:final String? libelle) => libelle ?? '',
    ElementInconnu(:final String codeType) => codeType,
  };
}

/// Textes mis en page d'une carte.
class RenduCarte {
  new(this.cle, this.titre, this.corps);

  factory pour(
    ElementToile e,
    String cle,
    StyleUnivers style,
    TextTheme textes, {
    required bool resume,
  }) {
    final PaletteUnivers p = style.palette;
    final double largeur = math.max(e.largeur.toDouble() - 32, 10);
    TextPainter mettre(String t, TextStyle s, int lignes) => TextPainter(
      text: TextSpan(text: t, style: s),
      textDirection: TextDirection.ltr,
      maxLines: lignes,
      ellipsis: '…',
    )..layout(maxWidth: largeur);

    final (String titre, String? corps) = switch (e) {
      ElementTexte(:final String texte) => _texte(texte),
      ElementFichier(:final String fichier, :final String? sousChemin) => (
        chemins.posix.basenameWithoutExtension(fichier) + (sousChemin ?? ''),
        chemins.posix.dirname(fichier),
      ),
      ElementImage(:final String fichier) => (
        chemins.posix.basename(fichier),
        null,
      ),
      ElementLien(:final String url) => (Uri.tryParse(url)?.host ?? url, url),
      ElementGroupe(:final String? libelle) => (libelle ?? '', null),
      ElementInconnu(:final String codeType) => ('« $codeType »', null),
    };
    // Vue d'ensemble (zoom faible) : grand titre, lisible de loin.
    final TextStyle styleTitre = resume
        ? textes.titleLarge!.copyWith(color: p.texte, fontSize: 64)
        : textes.titleLarge!.copyWith(color: p.texte, fontSize: 19);
    final TextPainter? t = titre.isEmpty
        ? null
        : mettre(titre, styleTitre, resume ? 2 : 3);
    // Le corps remplit la hauteur restante de la carte, sans déborder.
    final TextStyle styleCorps = textes.bodyMedium!.copyWith(
      color: p.texteDiscret,
    );
    final double ligne =
        (styleCorps.fontSize ?? 15) * (styleCorps.height ?? 1.5);
    final int lignes =
        ((e.hauteur - 32 - (t == null ? 0 : t.height + 4)) / ligne).floor();
    return RenduCarte(
      cle,
      t,
      corps == null || resume || lignes < 1
          ? null
          : mettre(corps, styleCorps, lignes),
    );
  }

  final String cle;
  final TextPainter? titre;
  final TextPainter? corps;

  /// Carte texte : première ligne en titre (sans `#`), le reste en corps.
  static (String, String?) _texte(String t) {
    final List<String> lignes = t.trim().split('\n');
    if (lignes.isEmpty || lignes.first.trim().isEmpty) return ('', null);
    final String premiere = lignes.first.replaceFirst(RegExp(r'^#+\s*'), '');
    final String reste = lignes.skip(1).join('\n').trim();
    return (premiere, reste.isEmpty ? null : reste);
  }

  void liberer() {
    titre?.dispose();
    corps?.dispose();
  }
}

/// Dessin de la toile, en coordonnées du monde (la caméra est appliquée
/// une fois au canevas) :
/// 1. grille (si zoom suffisant) ;
/// 2. groupes, flèches, puis cartes VISIBLES seulement (index spatial) ;
/// 3. sélection, poignée de redimensionnement, lasso.
///
/// Au-dessous de 30 % de zoom, les cartes n'affichent que leur couleur et
/// leur titre (niveau de détail).
class PeintreToile extends CustomPainter {
  new({
    required this.editeur,
    required this.camera,
    required this.style,
    required this.textes,
    required this.cache,
    super.repaint,
  });

  final EditeurToile editeur;
  final ValueNotifier<CameraToile> camera;
  final StyleUnivers style;
  final TextTheme textes;
  final CacheRenduToile cache;

  /// Taille de la poignée de redimensionnement (pixels d'écran).
  static const double poignee = 12;

  /// Nombre d'éléments dessinés à la dernière image (mesures).
  int dessines = 0;

  @override
  void paint(Canvas canvas, Size taille) {
    final CameraToile cam = camera.value;
    final PaletteUnivers p = style.palette;
    final bool detail = cam.detaillee;
    final Rect visible = cam.visible(taille).inflate(40 / cam.echelle);

    canvas
      ..save()
      ..translate(cam.decalage.dx, cam.decalage.dy)
      ..scale(cam.echelle);

    if (editeur.grille) _grille(canvas, visible, cam, p);

    cache.nouvelleImage();
    // Éléments visibles : les immobiles à leur place, ceux qui bougent à
    // leur place AFFICHÉE (glissement en cours).
    final Set<String> mobiles = editeur.enMouvement;
    final Offset delta = editeur.deltaGlissement;
    final Set<String> idsVisibles = <String>{
      for (final String id in editeur.index.chercher(visible))
        if (!mobiles.contains(id)) id,
      if (mobiles.isNotEmpty)
        for (final String id in editeur.index.chercher(visible.shift(-delta)))
          if (mobiles.contains(id)) id,
      // Redimensionnement : l'élément peut grandir vers l'écran.
      if (editeur.geste == GesteToile.redimensionnement) ...mobiles,
    };
    final List<ElementToile> elements = <ElementToile>[
      for (final ElementToile e in editeur.toile.elements)
        if (idsVisibles.contains(e.id)) e,
    ];
    dessines = elements.length;

    // Groupes (derrière tout le reste).
    for (final ElementToile e in elements) {
      if (e is ElementGroupe) _groupe(canvas, e, cam, detail, p);
    }
    if (!detail) {
      _flechesResume(canvas, idsVisibles, visible, cam, p);
    } else {
      _flechesDetail(canvas, idsVisibles, visible, cam, p);
    }
    // Cartes : en vue d'ensemble, un seul tracé par couleur.
    if (!detail) {
      _cartesResume(canvas, elements, cam, p);
    } else {
      for (final ElementToile e in elements) {
        if (e is! ElementGroupe) _carte(canvas, e, cam, detail, p);
      }
    }
    _selection(canvas, cam, p);
    canvas.restore();
    cache.finImage();
  }

  /// Vue d'ensemble : cartes en rectangles regroupés par couleur (un
  /// tracé par couleur au lieu d'un par carte), puis titres lisibles.
  void _cartesResume(
    Canvas canvas,
    List<ElementToile> elements,
    CameraToile cam,
    PaletteUnivers p,
  ) {
    final Map<Color, Path> parCouleur = <Color, Path>{};
    for (final ElementToile e in elements) {
      if (e is ElementGroupe) continue;
      final Color c = CouleursToile.de(e.couleur) ?? p.surfacePlusHaute;
      (parCouleur[c] ??= Path()).addRect(editeur.rectAffiche(e));
    }
    parCouleur.forEach((Color c, Path chemin) {
      canvas.drawPath(chemin, Paint()..color = c);
    });
    if (cam.echelle * 64 < 9) return;
    for (final ElementToile e in elements) {
      if (e is ElementGroupe) continue;
      final TextPainter? t = cache.rendu(e, style, textes, resume: true)?.titre;
      final Rect r = editeur.rectAffiche(e);
      t?.paint(canvas, Offset(r.left + 16, r.top + 12));
    }
  }

  /// Vue d'ensemble : flèches en segments droits, un seul appel de
  /// dessin par couleur (les pointes seraient invisibles à cette taille).
  void _flechesResume(
    Canvas canvas,
    Set<String> idsVisibles,
    Rect visible,
    CameraToile cam,
    PaletteUnivers p,
  ) {
    final Map<Color, List<double>> parCouleur = <Color, List<double>>{};
    for (final ConnexionToile c in editeur.toile.connexions) {
      final ElementToile? a = editeur.element(c.de);
      final ElementToile? b = editeur.element(c.vers);
      if (a == null || b == null) continue;
      final Rect ra = editeur.rectAffiche(a);
      final Rect rb = editeur.rectAffiche(b);
      if (!idsVisibles.contains(a.id) &&
          !idsVisibles.contains(b.id) &&
          !ra.expandToInclude(rb).overlaps(visible)) {
        continue;
      }
      final Offset de = _ancre(ra, c.coteDe, rb.center);
      final Offset vers = _ancre(rb, c.coteVers, ra.center);
      (parCouleur[CouleursToile.de(c.couleur) ?? p.texteDiscret] ??= <double>[])
          .addAll(<double>[de.dx, de.dy, vers.dx, vers.dy]);
    }
    final Paint trait = Paint()
      ..strokeWidth = 1.5 / cam.echelle
      ..strokeCap = StrokeCap.round;
    parCouleur.forEach((Color c, List<double> pts) {
      canvas.drawRawPoints(
        ui.PointMode.lines,
        Float32List.fromList(pts),
        trait..color = c,
      );
    });
  }

  /// Flèches détaillées : courbes, pointes et libellés, regroupées par
  /// couleur (un tracé par couleur).
  void _flechesDetail(
    Canvas canvas,
    Set<String> idsVisibles,
    Rect visible,
    CameraToile cam,
    PaletteUnivers p,
  ) {
    final Map<Color, Path> traits = <Color, Path>{};
    final Map<Color, Path> pointes = <Color, Path>{};
    final List<(String, Offset)> libelles = <(String, Offset)>[];
    for (final ConnexionToile c in editeur.toile.connexions) {
      final ElementToile? a = editeur.element(c.de);
      final ElementToile? b = editeur.element(c.vers);
      if (a == null || b == null) continue;
      if (!idsVisibles.contains(a.id) && !idsVisibles.contains(b.id)) {
        // Flèche entre deux éléments hors champ : visible seulement si
        // elle traverse l'écran.
        final Rect r = editeur
            .rectAffiche(a)
            .expandToInclude(editeur.rectAffiche(b));
        if (!r.overlaps(visible)) continue;
      }
      _fleche(c, a, b, cam, true, p, traits, pointes, libelles);
    }
    final Paint trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, 1.2 / cam.echelle);
    traits.forEach((Color c, Path chemin) {
      canvas.drawPath(chemin, trait..color = c);
    });
    pointes.forEach((Color c, Path chemin) {
      canvas.drawPath(chemin, Paint()..color = c);
    });
    for (final (String l, Offset m) in libelles) {
      final TextPainter tp = cache.libelle(
        l,
        textes.labelMedium!.copyWith(color: p.texte),
      );
      final Rect fond = Rect.fromCenter(
        center: m,
        width: tp.width + 12,
        height: tp.height + 6,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(fond, const Radius.circular(6)),
        Paint()..color = p.fond,
      );
      tp.paint(canvas, fond.topLeft + const Offset(6, 3));
    }
  }

  void _grille(Canvas canvas, Rect visible, CameraToile cam, PaletteUnivers p) {
    const double pas = GeometrieToile.pasGrille;
    // Points trop serrés à l'écran : une ligne sur 5.
    final double ecart = pas * cam.echelle < 8 ? pas * 5 : pas;
    if (ecart * cam.echelle < 8) return;
    final double x0 = (visible.left / ecart).floor() * ecart;
    final double y0 = (visible.top / ecart).floor() * ecart;
    final int nx = (visible.width / ecart).ceil() + 1;
    final int ny = (visible.height / ecart).ceil() + 1;
    if (nx * ny > 40000) return;
    final Float32List pts = Float32List(nx * ny * 2);
    int k = 0;
    for (int i = 0; i < nx; i++) {
      for (int j = 0; j < ny; j++) {
        pts[k++] = x0 + i * ecart;
        pts[k++] = y0 + j * ecart;
      }
    }
    canvas.drawRawPoints(
      ui.PointMode.points,
      pts,
      Paint()
        ..color = p.trait.withValues(alpha: 0.35)
        ..strokeWidth = 2 / cam.echelle
        ..strokeCap = StrokeCap.round,
    );
  }

  void _groupe(
    Canvas canvas,
    ElementGroupe g,
    CameraToile cam,
    bool detail,
    PaletteUnivers p,
  ) {
    final Rect r = editeur.rectAffiche(g);
    final Color c = CouleursToile.de(g.couleur) ?? p.trait;
    final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(14));
    canvas
      ..drawRRect(rr, Paint()..color = c.withValues(alpha: 0.07))
      ..drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / math.min(cam.echelle, 1)
          ..color = c.withValues(alpha: 0.75),
      );
    final String? l = g.libelle;
    if (l != null && l.isNotEmpty) {
      final TextPainter tp = cache.libelle(
        l,
        textes.titleMedium!.copyWith(color: c),
      );
      // Le libellé garde une taille lisible à l'écran.
      final double e = math.max(1, 1 / cam.echelle).toDouble();
      canvas
        ..save()
        ..translate(r.left + 4, r.top - tp.height * e - 4)
        ..scale(e);
      tp.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  void _carte(
    Canvas canvas,
    ElementToile e,
    CameraToile cam,
    bool detail,
    PaletteUnivers p,
  ) {
    final Rect r = editeur.rectAffiche(e);
    final Color? couleur = CouleursToile.de(e.couleur);
    final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
    if (!detail) {
      // Vue d'ensemble : couleur et titre seulement.
      canvas.drawRRect(
        rr,
        Paint()
          ..color = (couleur ?? p.surfacePlusHaute).withValues(alpha: 0.85),
      );
      final TextPainter? t = cam.echelle * 64 >= 9
          ? cache.rendu(e, style, textes, resume: true)?.titre
          : null;
      // Titre en grands caractères (64 px du monde), seulement s'il est
      // lisible à l'écran.
      if (t != null && cam.echelle * 64 >= 9) {
        t.paint(canvas, Offset(r.left + 16, r.top + 12));
      }
      return;
    }
    canvas
      ..drawRRect(rr, Paint()..color = p.surfaceHaute)
      ..drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = couleur == null ? 1 : 2.5
          ..color = couleur ?? p.traitDiscret,
      );
    if (couleur != null) {
      // Liseré du haut, comme Obsidian.
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(r.left, r.top, r.width, 6),
          topLeft: const Radius.circular(12),
          topRight: const Radius.circular(12),
        ),
        Paint()..color = couleur,
      );
    }
    final RenduCarte? rendu = cache.rendu(e, style, textes, resume: false);
    if (rendu == null) return;
    // Pas de découpe : les textes sont mis en page pour tenir dans la
    // carte (largeur et nombre de lignes).
    double y = r.top + 16;
    if (rendu.titre case final TextPainter t) {
      t.paint(canvas, Offset(r.left + 16, y));
      y += t.height + 4;
    }
    if (rendu.corps case final TextPainter c when y < r.bottom - 8) {
      c.paint(canvas, Offset(r.left + 16, y));
    }
  }

  static Offset _ancre(Rect r, CoteToile? cote, Offset vers) =>
      switch (cote ?? _coteVers(r, vers)) {
        CoteToile.haut => r.topCenter,
        CoteToile.droite => r.centerRight,
        CoteToile.bas => r.bottomCenter,
        CoteToile.gauche => r.centerLeft,
      };

  static CoteToile _coteVers(Rect r, Offset cible) {
    final Offset d = cible - r.center;
    if (d.dx.abs() * r.height > d.dy.abs() * r.width) {
      return d.dx > 0 ? CoteToile.droite : CoteToile.gauche;
    }
    return d.dy > 0 ? CoteToile.bas : CoteToile.haut;
  }

  static Offset _normale(CoteToile c) => switch (c) {
    CoteToile.haut => const Offset(0, -1),
    CoteToile.droite => const Offset(1, 0),
    CoteToile.bas => const Offset(0, 1),
    CoteToile.gauche => const Offset(-1, 0),
  };

  void _fleche(
    ConnexionToile c,
    ElementToile a,
    ElementToile b,
    CameraToile cam,
    bool detail,
    PaletteUnivers p,
    Map<Color, Path> traits,
    Map<Color, Path> pointes,
    List<(String, Offset)> libelles,
  ) {
    final Rect ra = editeur.rectAffiche(a);
    final Rect rb = editeur.rectAffiche(b);
    final CoteToile cA = c.coteDe ?? _coteVers(ra, rb.center);
    final CoteToile cB = c.coteVers ?? _coteVers(rb, ra.center);
    final Offset de = _ancre(ra, cA, rb.center);
    final Offset vers = _ancre(rb, cB, ra.center);
    final Color couleur = CouleursToile.de(c.couleur) ?? p.texteDiscret;
    // Courbe de Bézier qui sort perpendiculairement des côtés (Obsidian).
    final double force = math.min(150, (vers - de).distance / 2);
    final Offset c1 = de + _normale(cA) * force;
    final Offset c2 = vers + _normale(cB) * force;
    (traits[couleur] ??= Path())
      ..moveTo(de.dx, de.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, vers.dx, vers.dy);
    final double t = 14 / math.min(cam.echelle, 1);
    final Path pointesCouleur = pointes[couleur] ??= Path();
    void pointe(Offset bout, Offset direction) {
      final double angle = direction.direction;
      pointesCouleur
        ..moveTo(bout.dx, bout.dy)
        ..lineTo(
          bout.dx - t * math.cos(angle - 0.4),
          bout.dy - t * math.sin(angle - 0.4),
        )
        ..lineTo(
          bout.dx - t * math.cos(angle + 0.4),
          bout.dy - t * math.sin(angle + 0.4),
        )
        ..close();
    }

    if ((c.extremiteVers ?? ExtremiteToile.fleche) == ExtremiteToile.fleche) {
      pointe(vers, vers - c2);
    }
    if (c.extremiteDe == ExtremiteToile.fleche) pointe(de, de - c1);
    final String? l = c.libelle;
    if (detail && l != null && l.isNotEmpty) {
      // Milieu de la courbe (t = 0,5).
      libelles.add((l, (de + c1 * 3 + c2 * 3 + vers) / 8));
    }
  }

  void _selection(Canvas canvas, CameraToile cam, PaletteUnivers p) {
    final double px = 1 / cam.echelle;
    final Paint bord = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 * px
      ..color = p.or;
    final List<ElementToile> sel = editeur.elementsSelectionnes;
    // Tous les contours de sélection en un seul tracé.
    final Path contours = Path();
    for (final ElementToile e in sel) {
      contours.addRRect(
        RRect.fromRectAndRadius(
          editeur.rectAffiche(e).inflate(4 * px),
          const Radius.circular(14),
        ),
      );
    }
    if (sel.isNotEmpty) canvas.drawPath(contours, bord);
    if (sel.length == 1) {
      final Rect r = editeur.rectAffiche(sel.single);
      canvas.drawRect(
        Rect.fromCenter(
          center: r.bottomRight,
          width: poignee * px,
          height: poignee * px,
        ),
        Paint()..color = p.or,
      );
    }
    final Rect? lasso = editeur.lasso;
    if (lasso != null) {
      canvas
        ..drawRect(lasso, Paint()..color = p.or.withValues(alpha: 0.10))
        ..drawRect(
          lasso,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * px
            ..color = p.or,
        );
    }
  }

  @override
  bool shouldRepaint(PeintreToile old) =>
      old.editeur != editeur || old.style != style || old.camera != camera;
}

/// Mini-carte : toute la toile en petit et le cadre de la vue ; un
/// toucher ou un glissement y déplace la vue.
class PeintreMiniCarte extends CustomPainter {
  new({
    required this.editeur,
    required this.camera,
    required this.ecran,
    required this.palette,
    super.repaint,
  });

  final EditeurToile editeur;
  final ValueNotifier<CameraToile> camera;
  final Size ecran;
  final PaletteUnivers palette;

  /// Zone du monde représentée et échelle (pour convertir un toucher).
  (Rect, double) cadre(Size taille) {
    final Rect vue = camera.value.visible(ecran);
    final Rect b = (GeometrieToile.bornes(editeur.toile.elements) ?? vue)
        .expandToInclude(vue)
        .inflate(40);
    final double e = math.min(taille.width / b.width, taille.height / b.height);
    return (b, e);
  }

  @override
  void paint(Canvas canvas, Size taille) {
    final (Rect b, double e) = cadre(taille);
    canvas
      ..save()
      ..scale(e)
      ..translate(-b.left, -b.top);
    final Paint carte = Paint()..color = palette.trait.withValues(alpha: 0.7);
    for (final ElementToile x in editeur.toile.elements) {
      final Color? c = CouleursToile.de(x.couleur);
      if (x is ElementGroupe) {
        canvas.drawRect(
          GeometrieToile.rect(x),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / e
            ..color = c ?? palette.trait,
        );
      } else {
        canvas.drawRect(
          GeometrieToile.rect(x),
          c == null ? carte : (Paint()..color = c),
        );
      }
    }
    canvas
      ..drawRect(
        camera.value.visible(ecran),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / e
          ..color = palette.or,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(PeintreMiniCarte old) =>
      old.ecran != ecran || old.editeur != editeur;
}
