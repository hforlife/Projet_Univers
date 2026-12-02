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
import 'package:projet_univers/features/toiles/domain/geometrie_fleche.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/presentation/markdown_carte.dart';
import 'package:projet_univers/features/toiles/presentation/ressources_toile.dart';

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

/// Textes mis en page d'une carte.
class RenduCarte {
  new(this.cle, {this.titre, this.corps, this.entete, this.icone});

  final String cle;

  /// Titre (fiche, lien, image) ou texte complet (carte texte).
  final TextPainter? titre;

  /// Texte sous le titre (chemin, url, champs clés d'une fiche).
  final TextPainter? corps;

  /// Ligne au-dessus du titre (type d'une fiche, en capitales).
  final TextPainter? entete;

  /// Icône du type de fiche.
  final TextPainter? icone;

  void liberer() {
    titre?.dispose();
    corps?.dispose();
    entete?.dispose();
    icone?.dispose();
  }
}

/// Mises en page de texte gardées d'une image à l'autre : un texte n'est
/// mis en page qu'une fois (en coordonnées du monde), puis seulement
/// redessiné, quel que soit le zoom.
class CacheRenduToile extends ChangeNotifier {
  final Map<String, RenduCarte> _parId = <String, RenduCarte>{};
  final Map<String, TextPainter> _libelles = <String, TextPainter>{};

  /// Mises en page autorisées par image : au-delà, la carte est dessinée
  /// sans texte et complétée aux images suivantes (pas d'à-coup quand
  /// des centaines de cartes apparaissent d'un coup).
  static const int budgetParImage = 60;
  int _budget = budgetParImage;
  bool _enRetard = false;

  int get taille => _parId.length;

  /// Du texte reste à mettre en page (images suivantes).
  bool get enRetard => _enRetard;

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

  /// Textes de l'élément [id] (calculés par [creer] si [cle] a changé),
  /// ou `null` si le budget de l'image est épuisé.
  RenduCarte? rendu(String id, String cle, RenduCarte Function() creer) {
    final RenduCarte? r = _parId[id];
    if (r != null && r.cle == cle) return r;
    if (_budget <= 0) {
      _enRetard = true;
      return null;
    }
    _budget--;
    r?.liberer();
    return _parId[id] = creer();
  }

  TextPainter libelle(String texte, TextStyle style) {
    final TextPainter? tp = _libelles[texte];
    if (tp != null) return tp;
    return _libelles[texte] = TextPainter(
      text: TextSpan(text: texte, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: 260);
  }

  /// Oublie les éléments disparus.
  void elaguer(Set<String> ids) {
    _parId.removeWhere((String id, RenduCarte r) {
      if (ids.contains(id.split('#').first)) return false;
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
}

/// Dessin de la toile, en coordonnées du monde (la caméra est appliquée
/// une fois au canevas) :
/// 1. grille (si zoom suffisant) ;
/// 2. groupes, flèches, puis cartes VISIBLES seulement (index spatial) ;
/// 3. sélection, poignées, lasso, flèche en cours de tracé.
///
/// Au-dessous de 30 % de zoom, les cartes n'affichent que leur couleur et
/// leur titre (niveau de détail), en un tracé par couleur.
class PeintreToile extends CustomPainter {
  new({
    required this.editeur,
    required this.camera,
    required this.style,
    required this.textes,
    required this.cache,
    this.ressources,
    super.repaint,
  });

  final EditeurToile editeur;
  final ValueNotifier<CameraToile> camera;
  final StyleUnivers style;
  final TextTheme textes;
  final CacheRenduToile cache;

  /// Aperçus des fiches et images (facultatif : sans eux, une carte de
  /// fiche montre le nom du fichier).
  final RessourcesToile? ressources;

  /// Taille de la poignée de redimensionnement (pixels d'écran).
  static const double poignee = 12;

  /// Distance des poignées de flèche au bord d'une carte (écran).
  static const double ecartPoigneeFleche = 14;

  /// Centres (monde) des poignées de flèche d'un élément : une par côté.
  static Map<CoteToile, Offset> poigneesFleche(Rect r, double echelle) {
    final double e = ecartPoigneeFleche / echelle;
    return <CoteToile, Offset>{
      CoteToile.haut: r.topCenter.translate(0, -e),
      CoteToile.droite: r.centerRight.translate(e, 0),
      CoteToile.bas: r.bottomCenter.translate(0, e),
      CoteToile.gauche: r.centerLeft.translate(-e, 0),
    };
  }

  /// Hauteur d'image en bandeau en haut d'une carte de fiche.
  static const double bandeauImage = 140;

  /// Hauteur d'une carte de fiche de [largeur] ajustée à son contenu :
  /// même mise en page que le dessin (image, type, titre sur deux lignes
  /// au plus, champs clés), sans vide en bas.
  static int hauteurCarteFiche(
    ApercuCarteFiche a, {
    required double largeur,
    required StyleUnivers style,
    required TextTheme textes,
  }) {
    final double l = math.max(largeur - 32, 10);
    double hauteurDe(TextSpan t, int lignes) {
      final TextPainter p = TextPainter(
        text: t,
        textDirection: TextDirection.ltr,
        maxLines: lignes,
        ellipsis: '…',
      )..layout(maxWidth: l);
      final double h = p.height;
      p.dispose();
      return h;
    }

    double h = 14;
    if (a.image != null) h += bandeauImage + 10;
    h +=
        hauteurDe(
          TextSpan(
            text: a.libelleType,
            style: style.titreSection.copyWith(fontSize: 12),
          ),
          1,
        ) +
        4;
    h +=
        hauteurDe(
          TextSpan(
            text: a.titre,
            style: textes.titleLarge!.copyWith(fontSize: 21),
          ),
          2,
        ) +
        6;
    if (a.champs.isNotEmpty) {
      h += hauteurDe(
        TextSpan(
          text: a.champs
              .map(((String, String) c) => '${c.$1} : ${c.$2}')
              .join('\n'),
          style: textes.bodyMedium,
        ),
        a.champs.length,
      );
    }
    return math.max(h + 16, GeometrieToile.hauteurMin).ceil();
  }

  /// Nombre d'éléments dessinés à la dernière image (mesures).
  int dessines = 0;

  @override
  void paint(Canvas canvas, Size taille) {
    final CameraToile cam = camera.value;
    final PaletteUnivers p = style.palette;
    final bool detail = cam.detaillee;
    final Rect visible = cam.visible(taille).inflate(40 / cam.echelle);
    cache.nouvelleImage();

    canvas
      ..save()
      ..translate(cam.decalage.dx, cam.decalage.dy)
      ..scale(cam.echelle);

    if (editeur.grille) _grille(canvas, visible, cam, p);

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
      if (editeur.geste == GesteToile.redimensionnement) ...mobiles,
    };
    final List<ElementToile> elements = <ElementToile>[
      for (final ElementToile e in editeur.toile.elements)
        if (idsVisibles.contains(e.id)) e,
    ];
    dessines = elements.length;

    for (final ElementToile e in elements) {
      if (e is ElementGroupe) _groupe(canvas, e, cam, p);
    }
    if (detail) {
      _flechesDetail(canvas, idsVisibles, visible, cam, p);
      for (final ElementToile e in elements) {
        if (e is! ElementGroupe) _carte(canvas, e, p);
      }
    } else {
      _flechesResume(canvas, idsVisibles, visible, cam, p);
      _cartesResume(canvas, elements, cam, p);
    }
    _selection(canvas, cam, p);
    _connexionEnCours(canvas, cam, p);
    canvas.restore();
    cache.finImage();
  }

  void _grille(Canvas canvas, Rect visible, CameraToile cam, PaletteUnivers p) {
    const double pas = GeometrieToile.pasGrille;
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
        textes.titleMedium!.copyWith(color: c, fontFamily: Polices.titres),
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

  // ---------------------------------------------------------------- cartes

  RenduCarte? _rendu(ElementToile e) {
    final PaletteUnivers p = style.palette;
    final double largeur = math.max(e.largeur.toDouble() - 32, 10);
    TextPainter mettre(InlineSpan t, int lignes) => TextPainter(
      text: t,
      textDirection: TextDirection.ltr,
      maxLines: lignes,
      ellipsis: '…',
    )..layout(maxWidth: largeur);
    final TextStyle styleTitre = textes.titleLarge!.copyWith(
      color: p.texte,
      fontSize: 19,
    );
    final TextStyle styleCorps = textes.bodyMedium!.copyWith(
      color: p.texteDiscret,
    );
    final double ligne =
        (styleCorps.fontSize ?? 15) * (styleCorps.height ?? 1.5);

    switch (e) {
      case ElementTexte(:final String texte):
        // Le texte entier, en Markdown, ajusté à la hauteur de la carte.
        final String cle = 'texte|${e.largeur}|${e.hauteur}|$texte';
        return cache.rendu(e.id, cle, () {
          final TextSpan span = MarkdownCarte.versSpan(
            texte,
            textes.bodyLarge!.copyWith(color: p.texte, height: 1.45),
            p,
          );
          final double dispo = e.hauteur - 32;
          int lignes = math.max(1, (dispo / 24).floor());
          TextPainter t = mettre(span, lignes);
          while (t.height > dispo && lignes > 1) {
            t.dispose();
            lignes--;
            t = mettre(span, lignes);
          }
          return RenduCarte(cle, titre: t);
        });
      case ElementFichier(:final String fichier, :final String? sousChemin):
        final ApercuCarteFiche? a = ressources?.fiche(fichier);
        final String cle =
            'fichier|${e.largeur}|${e.hauteur}|$fichier$sousChemin|${a?.cle}';
        return cache.rendu(
          e.id,
          cle,
          () => a == null
              ? RenduCarte(
                  cle,
                  titre: mettre(
                    TextSpan(
                      text:
                          chemins.posix.basenameWithoutExtension(fichier) +
                          (sousChemin ?? ''),
                      style: styleTitre,
                    ),
                    2,
                  ),
                  corps: mettre(
                    TextSpan(
                      text: chemins.posix.dirname(fichier),
                      style: styleCorps,
                    ),
                    1,
                  ),
                )
              : _renduFiche(cle, a, sousChemin, mettre, styleTitre, styleCorps),
        );
      case ElementImage(:final String fichier):
        final String cle = 'image|${e.largeur}|$fichier';
        return cache.rendu(
          e.id,
          cle,
          () => RenduCarte(
            cle,
            titre: mettre(
              TextSpan(
                text: chemins.posix.basename(fichier),
                style: styleCorps,
              ),
              1,
            ),
          ),
        );
      case ElementLien(:final String url):
        final String cle = 'lien|${e.largeur}|${e.hauteur}|$url';
        return cache.rendu(
          e.id,
          cle,
          () => RenduCarte(
            cle,
            titre: mettre(
              TextSpan(text: Uri.tryParse(url)?.host ?? url, style: styleTitre),
              2,
            ),
            corps: mettre(
              TextSpan(text: url, style: styleCorps),
              math.max(1, ((e.hauteur - 70) / ligne).floor()),
            ),
          ),
        );
      case ElementInconnu(:final String codeType):
        final String cle = 'inconnu|$codeType';
        return cache.rendu(
          e.id,
          cle,
          () => RenduCarte(
            cle,
            titre: mettre(
              TextSpan(text: '« $codeType »', style: styleCorps),
              1,
            ),
          ),
        );
      case ElementGroupe():
        return null;
    }
  }

  RenduCarte _renduFiche(
    String cle,
    ApercuCarteFiche a,
    String? sousChemin,
    TextPainter Function(InlineSpan t, int lignes) mettre,
    TextStyle styleTitre,
    TextStyle styleCorps,
  ) {
    final PaletteUnivers p = style.palette;
    return RenduCarte(
      cle,
      icone: TextPainter(
        text: TextSpan(
          text: String.fromCharCode(a.icone.codePoint),
          style: TextStyle(
            fontFamily: a.icone.fontFamily,
            package: a.icone.fontPackage,
            fontSize: 18,
            color: a.couleur,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
      entete: mettre(
        TextSpan(
          text: a.libelleType,
          style: style.titreSection.copyWith(fontSize: 12, color: a.couleur),
        ),
        1,
      ),
      titre: mettre(
        TextSpan(
          text: a.titre + (sousChemin ?? ''),
          style: styleTitre.copyWith(fontSize: 21),
        ),
        2,
      ),
      corps: a.champs.isEmpty
          ? null
          : mettre(
              TextSpan(
                style: styleCorps,
                children: <InlineSpan>[
                  for (final (int i, (String l, String v))
                      in a.champs.indexed) ...<InlineSpan>[
                    if (i > 0) const TextSpan(text: '\n'),
                    TextSpan(
                      text: '$l : ',
                      style: TextStyle(color: p.or),
                    ),
                    TextSpan(
                      text: v,
                      style: TextStyle(color: p.texte),
                    ),
                  ],
                ],
              ),
              a.champs.length,
            ),
    );
  }

  void _carte(Canvas canvas, ElementToile e, PaletteUnivers p) {
    final Rect r = editeur.rectAffiche(e);
    final Color? couleur = CouleursToile.de(e.couleur);
    final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
    if (e is ElementImage) {
      _image(canvas, e, r, rr, couleur, p);
      return;
    }
    final ApercuCarteFiche? fiche = e is ElementFichier
        ? ressources?.fiche(e.fichier)
        : null;
    canvas
      ..drawRRect(rr, Paint()..color = p.surfaceHaute)
      ..drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = couleur == null ? 1 : 2.5
          ..color = couleur ?? p.traitDiscret,
      );
    if (couleur != null && fiche == null) {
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
    final RenduCarte? rendu = _rendu(e);
    if (fiche != null) {
      _carteFiche(canvas, fiche, r, rendu);
      return;
    }
    if (rendu == null) return;
    double y = r.top + 16;
    if (rendu.titre case final TextPainter t) {
      t.paint(canvas, Offset(r.left + 16, y));
      y += t.height + 4;
    }
    if (rendu.corps case final TextPainter c when y < r.bottom - 8) {
      c.paint(canvas, Offset(r.left + 16, y));
    }
  }

  /// Carte de fiche : liseré de la couleur du type à gauche, image en
  /// bandeau, type en capitales, titre, champs clés.
  void _carteFiche(
    Canvas canvas,
    ApercuCarteFiche fiche,
    Rect r,
    RenduCarte? rendu,
  ) {
    double y = r.top + 14;
    final String? cheminImage = fiche.image;
    final ui.Image? img = cheminImage == null
        ? null
        : ressources?.image(cheminImage);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)));
    if (img != null) {
      final double h = math.min(r.height * 0.42, bandeauImage);
      _dessinerImage(canvas, img, Rect.fromLTWH(r.left, r.top, r.width, h));
      y = r.top + h + 10;
    }
    canvas
      ..drawRect(
        Rect.fromLTWH(r.left, r.top, 5, r.height),
        Paint()..color = fiche.couleur,
      )
      ..restore();
    if (rendu == null) return;
    if (rendu.icone case final TextPainter i) {
      i.paint(canvas, Offset(r.left + 16, y - 2));
    }
    if (rendu.entete case final TextPainter t) {
      t.paint(canvas, Offset(r.left + 40, y));
      y += t.height + 4;
    }
    if (rendu.titre case final TextPainter t when y < r.bottom - 20) {
      t.paint(canvas, Offset(r.left + 16, y));
      y += t.height + 6;
    }
    if (rendu.corps case final TextPainter c when y + 10 < r.bottom) {
      c.paint(canvas, Offset(r.left + 16, y));
    }
  }

  void _image(
    Canvas canvas,
    ElementImage e,
    Rect r,
    RRect rr,
    Color? couleur,
    PaletteUnivers p,
  ) {
    final ui.Image? img = ressources?.image(e.fichier);
    if (img == null) {
      canvas.drawRRect(rr, Paint()..color = p.surfaceHaute);
      _rendu(e)?.titre?.paint(canvas, Offset(r.left + 16, r.top + 16));
    } else {
      canvas
        ..save()
        ..clipRRect(rr);
      _dessinerImage(canvas, img, r);
      canvas.restore();
    }
    if (couleur != null) {
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = couleur,
      );
    }
  }

  /// Image recadrée pour couvrir [dest] (comme `BoxFit.cover`).
  static void _dessinerImage(Canvas canvas, ui.Image img, Rect dest) {
    final Size source = Size(img.width.toDouble(), img.height.toDouble());
    final FittedSizes f = applyBoxFit(BoxFit.cover, source, dest.size);
    final Rect src = Alignment.center.inscribe(f.source, Offset.zero & source);
    canvas.drawImageRect(
      img,
      src,
      dest,
      Paint()..filterQuality = FilterQuality.medium,
    );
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
      final Color c =
          CouleursToile.de(e.couleur) ??
          (e is ElementFichier
              ? ressources?.fiche(e.fichier)?.couleur
              : null) ??
          p.surfacePlusHaute;
      (parCouleur[c] ??= Path()).addRect(editeur.rectAffiche(e));
    }
    parCouleur.forEach((Color c, Path chemin) {
      canvas.drawPath(chemin, Paint()..color = c);
    });
    // Titres en grands caractères (64 px du monde), s'ils sont lisibles.
    if (cam.echelle * 64 < 9) return;
    for (final ElementToile e in elements) {
      final String titre = switch (e) {
        ElementTexte(:final String texte) =>
          texte.trim().split('\n').first.replaceFirst(RegExp(r'^#+\s*'), ''),
        ElementFichier(:final String fichier) =>
          ressources?.fiche(fichier)?.titre ??
              chemins.posix.basenameWithoutExtension(fichier),
        ElementImage(:final String fichier) => chemins.posix.basename(fichier),
        ElementLien(:final String url) => Uri.tryParse(url)?.host ?? url,
        ElementInconnu(:final String codeType) => codeType,
        ElementGroupe() => '',
      };
      if (titre.isEmpty) continue;
      final String cle = 'resume|${e.largeur}|$titre';
      final RenduCarte? rendu = cache.rendu(
        '${e.id}#resume',
        cle,
        () => RenduCarte(
          cle,
          titre: TextPainter(
            text: TextSpan(
              text: titre,
              style: textes.titleLarge!.copyWith(color: p.texte, fontSize: 64),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 2,
            ellipsis: '…',
          )..layout(maxWidth: math.max(e.largeur.toDouble() - 32, 10)),
        ),
      );
      final Rect r = editeur.rectAffiche(e);
      rendu?.titre?.paint(canvas, Offset(r.left + 16, r.top + 12));
    }
  }

  // ---------------------------------------------------------------- flèches

  bool _aDessiner(ConnexionToile c, Set<String> idsVisibles, Rect visible) {
    if (idsVisibles.contains(c.de) || idsVisibles.contains(c.vers)) {
      return true;
    }
    final ElementToile? a = editeur.element(c.de);
    final ElementToile? b = editeur.element(c.vers);
    if (a == null || b == null) return false;
    // Flèche entre deux éléments hors champ : visible seulement si elle
    // traverse l'écran.
    return editeur
        .rectAffiche(a)
        .expandToInclude(editeur.rectAffiche(b))
        .overlaps(visible);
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
      if (!_aDessiner(c, idsVisibles, visible)) continue;
      final TraceCalcule? t = editeur.tracer(c);
      if (t == null) continue;
      (parCouleur[CouleursToile.de(c.couleur) ?? p.texteDiscret] ??= <double>[])
          .addAll(<double>[t.de.dx, t.de.dy, t.vers.dx, t.vers.dy]);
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

  /// Flèches détaillées : courbes ou traits droits, pointes et libellés,
  /// regroupés par couleur (un tracé par couleur).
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
    final double t = 14 / math.min(cam.echelle, 1);
    for (final ConnexionToile c in editeur.toile.connexions) {
      if (!_aDessiner(c, idsVisibles, visible)) continue;
      final TraceCalcule? f = editeur.tracer(c);
      if (f == null) continue;
      final Color couleur = CouleursToile.de(c.couleur) ?? p.texteDiscret;
      (traits[couleur] ??= Path())
        ..moveTo(f.de.dx, f.de.dy)
        ..cubicTo(f.c1.dx, f.c1.dy, f.c2.dx, f.c2.dy, f.vers.dx, f.vers.dy);
      final Path pc = pointes[couleur] ??= Path();
      if ((c.extremiteVers ?? ExtremiteToile.fleche) == ExtremiteToile.fleche) {
        _pointe(pc, f.vers, f.vers - (f.c2 == f.vers ? f.de : f.c2), t);
      }
      if (c.extremiteDe == ExtremiteToile.fleche) {
        _pointe(pc, f.de, f.de - (f.c1 == f.de ? f.vers : f.c1), t);
      }
      final String? l = c.libelle;
      if (l != null && l.isNotEmpty) libelles.add((l, f.milieu));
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

  static void _pointe(Path chemin, Offset bout, Offset direction, double t) {
    final double angle = direction.direction;
    chemin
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

  // -------------------------------------------------------------- sélection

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
    if (sel.length == 1 && editeur.geste == GesteToile.aucun) {
      final Rect r = editeur.rectAffiche(sel.single);
      canvas.drawRect(
        Rect.fromCenter(
          center: r.bottomRight,
          width: poignee * px,
          height: poignee * px,
        ),
        Paint()..color = p.or,
      );
      // Poignées de flèche : glisser l'une d'elles trace une flèche.
      if (sel.single is! ElementGroupe) {
        for (final Offset o in poigneesFleche(r, cam.echelle).values) {
          canvas
            ..drawCircle(o, 6 * px, Paint()..color = p.fond)
            ..drawCircle(
              o,
              6 * px,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2 * px
                ..color = p.or,
            );
        }
      }
    }
    // Flèche sélectionnée : surlignée.
    final ConnexionToile? c = editeur.connexion;
    final TraceCalcule? t = c == null ? null : editeur.tracer(c);
    if (t != null) {
      canvas.drawPath(
        Path()
          ..moveTo(t.de.dx, t.de.dy)
          ..cubicTo(t.c1.dx, t.c1.dy, t.c2.dx, t.c2.dy, t.vers.dx, t.vers.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * px
          ..color = p.or.withValues(alpha: 0.55),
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

  /// Flèche en cours de tracé : du côté de départ au pointeur, et la
  /// carte visée surlignée.
  void _connexionEnCours(Canvas canvas, CameraToile cam, PaletteUnivers p) {
    final (String, CoteToile, Offset)? en = editeur.connexionEnCours;
    if (en == null) return;
    final ElementToile? a = editeur.element(en.$1);
    if (a == null) return;
    final double px = 1 / cam.echelle;
    final Offset de = GeometrieFleche.ancre(editeur.rectAffiche(a), en.$2);
    final Paint trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 * px
      ..color = p.or;
    canvas.drawLine(de, en.$3, trait);
    final Path pointe = Path();
    _pointe(pointe, en.$3, en.$3 - de, 14 * px);
    canvas.drawPath(pointe, Paint()..color = p.or);
    final String? cible = editeur.cibleConnexion;
    final ElementToile? b = cible == null ? null : editeur.element(cible);
    if (b != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          editeur.rectAffiche(b).inflate(6 * px),
          const Radius.circular(14),
        ),
        trait..strokeWidth = 3 * px,
      );
    }
  }

  @override
  bool shouldRepaint(PeintreToile old) =>
      old.editeur != editeur ||
      old.style != style ||
      old.camera != camera ||
      old.ressources != ressources;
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
