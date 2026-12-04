import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';

/// Tuiles décodées d'une carte, gardées en mémoire (les [capacite] plus
/// récemment dessinées). Une tuile absente est chargée en arrière-plan ;
/// [notifyListeners] redemande un dessin quand elle arrive.
class CacheTuiles extends ChangeNotifier {
  new(this.dossierCarte, {this.capacite = 192});

  /// Dossier absolu de la carte (`…/Cartes/Monde.carte`).
  final String dossierCarte;
  final int capacite;

  final LinkedHashMap<String, ui.Image> _images =
      LinkedHashMap<String, ui.Image>();
  final Set<String> _enCours = <String>{};
  final Set<String> _absentes = <String>{};
  bool _ferme = false;

  /// Nombre de tuiles en mémoire (tests).
  int get taille => _images.length;

  /// Tuile [relatif] si elle est prête ; sinon lance son chargement.
  ui.Image? image(String relatif) {
    final ui.Image? i = _images.remove(relatif);
    if (i != null) {
      _images[relatif] = i; // La plus récente passe en fin de liste.
      return i;
    }
    if (!_enCours.contains(relatif) && !_absentes.contains(relatif)) {
      _enCours.add(relatif);
      unawaited(_charger(relatif));
    }
    return null;
  }

  Future<void> _charger(String relatif) async {
    try {
      final File f = File('$dossierCarte/$relatif');
      final ui.Codec codec = await ui.instantiateImageCodec(
        await f.readAsBytes(),
      );
      final ui.FrameInfo frame = await codec.getNextFrame();
      codec.dispose();
      if (_ferme) {
        frame.image.dispose();
        return;
      }
      _images[relatif] = frame.image;
      while (_images.length > capacite) {
        final String ancienne = _images.keys.first;
        _images.remove(ancienne)?.dispose();
      }
      notifyListeners();
    } on Object {
      _absentes.add(relatif);
    } finally {
      _enCours.remove(relatif);
    }
  }

  /// Textes déjà mis en page (noms, icônes) : la mise en page coûte
  /// cher, et ils ne changent pas d'une image à l'autre.
  final LinkedHashMap<Object, List<TextPainter>> _textes =
      LinkedHashMap<Object, List<TextPainter>>();

  /// Peintres du texte [cle], créés par [creer] au premier usage.
  List<TextPainter> texte(Object cle, List<TextPainter> Function() creer) {
    final List<TextPainter>? t = _textes.remove(cle);
    if (t != null) return _textes[cle] = t;
    final List<TextPainter> n = creer();
    _textes[cle] = n;
    while (_textes.length > 2000) {
      final Object ancienne = _textes.keys.first;
      for (final TextPainter x in _textes.remove(ancienne)!) {
        x.dispose();
      }
    }
    return n;
  }

  @override
  void dispose() {
    _ferme = true;
    for (final List<TextPainter> t in _textes.values) {
      for (final TextPainter x in t) {
        x.dispose();
      }
    }
    _textes.clear();
    for (final ui.Image i in _images.values) {
      i.dispose();
    }
    _images.clear();
    super.dispose();
  }
}

/// Couleurs du dessin, tirées du thème.
typedef CouleursCarte = ({
  Color fond,
  Color repere,
  Color repereSelection,
  Color texte,
  Color contourTexte,
  Color brouillon,
});

/// Dessine le fond (tuiles), puis les zones, les trajets et les repères.
class PeintreCarte extends CustomPainter {
  new({
    required this.carte,
    required this.tuiles,
    required this.camera,
    required this.cache,
    required this.couleurs,
    this.selection,
    this.brouillon = const <Offset>[],
    this.brouillonFerme = false,
    this.densite = 1,
    this.calques = true,
    this.dessin,
  }) : super(
         repaint: dessin == null
             ? cache
             : Listenable.merge(<Listenable>[cache, dessin]),
       );

  /// Rendu de la carte dessinée (lot 5), à la place des tuiles.
  final RenduDessin? dessin;

  final Carte carte;

  /// Fond affiché : celui de la carte ou d'une version datée.
  final InfosTuiles tuiles;
  final CameraCarte camera;
  final CacheTuiles cache;
  final CouleursCarte couleurs;

  /// Id du repère ou du tracé sélectionné.
  final String? selection;

  /// Points du tracé en cours (zone ou trajet).
  final List<Offset> brouillon;
  final bool brouillonFerme;
  final double densite;

  /// Dessine zones, trajets et repères (non : fond seul).
  final bool calques;

  /// Rayon d'un repère à l'écran.
  static const double rayonRepere = 11;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = couleurs.fond);
    final RenduDessin? rendu = dessin;
    final DessinCarte? d = carte.dessin;
    if (rendu != null && d != null) {
      rendu.peindre(canvas, d, camera, size);
    } else {
      _peindreFond(canvas, size);
    }
    if (!calques) return;
    for (final Trace z in carte.zones) {
      _peindreZone(canvas, z);
    }
    for (final Trace t in carte.trajets) {
      _peindreTrajet(canvas, t);
    }
    _peindreBrouillon(canvas);
    for (final Repere r in carte.reperes) {
      _peindreRepere(canvas, r);
    }
  }

  void _peindreFond(Canvas canvas, Size size) {
    final Paint p = Paint()..filterQuality = FilterQuality.medium;
    // Un fond daté peut avoir une autre taille que l'image d'origine (dont
    // les repères gardent les coordonnées) : il est étiré sur elle.
    final double sx = carte.tuiles.largeur / tuiles.largeur;
    final double sy = carte.tuiles.hauteur / tuiles.hauteur;
    final Rect v = camera.visible(size);
    final Rect zone = Rect.fromLTRB(
      v.left / sx,
      v.top / sy,
      v.right / sx,
      v.bottom / sy,
    );
    // Le niveau le plus grossier (une seule tuile) sert de repli pendant le
    // chargement des tuiles fines.
    final int haut = tuiles.niveaux - 1;
    final int z = CameraCarte(echelle: camera.echelle * sx)
        .niveau(tuiles, densite: densite);
    for (final int niveau in <int>{haut, z}) {
      for (final (int x, int y) in CameraCarte.tuilesVisibles(
        tuiles,
        niveau,
        zone,
      )) {
        final ui.Image? i = cache.image(tuiles.tuile(niveau, x, y));
        if (i == null) continue;
        final Rect r = CameraCarte.rectTuile(tuiles, niveau, x, y);
        final Rect cible = Rect.fromLTRB(
          r.left * sx,
          r.top * sy,
          r.right * sx,
          r.bottom * sy,
        );
        canvas.drawImageRect(
          i,
          Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()),
          Rect.fromPoints(
            camera.versEcran(cible.topLeft),
            camera.versEcran(cible.bottomRight),
          ),
          p,
        );
      }
    }
  }

  Path _chemin(List<Offset> points, {required bool ferme}) {
    final Path path = Path();
    for (int i = 0; i < points.length; i++) {
      final Offset e = camera.versEcran(points[i]);
      i == 0 ? path.moveTo(e.dx, e.dy) : path.lineTo(e.dx, e.dy);
    }
    if (ferme) path.close();
    return path;
  }

  void _peindreZone(Canvas canvas, Trace z) {
    if (z.points.length < 3) return;
    final Path path = _chemin(z.points, ferme: true);
    final bool choisie = z.id == selection;
    canvas
      ..drawPath(
        path,
        Paint()..color = z.couleur.withValues(alpha: choisie ? 0.4 : 0.25),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = choisie ? 3 : 2
          ..color = z.couleur,
      );
    if (z.libelle.isNotEmpty) {
      Offset centre = Offset.zero;
      for (final Offset o in z.points) {
        centre += o;
      }
      _texte(
        canvas,
        z.libelle,
        camera.versEcran(centre / z.points.length.toDouble()),
        gras: true,
      );
    }
  }

  void _peindreTrajet(Canvas canvas, Trace t) {
    if (t.points.length < 2) return;
    final bool choisi = t.id == selection;
    final Paint trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = choisi ? 4 : 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = t.couleur;
    canvas.drawPath(_chemin(t.points, ferme: false), trait);
    // Flèche au bout du trajet.
    final Offset b = camera.versEcran(t.points.last);
    final Offset a = camera.versEcran(t.points[t.points.length - 2]);
    final double angle = math.atan2(b.dy - a.dy, b.dx - a.dx);
    const double l = 14;
    final Path fleche = Path()
      ..moveTo(b.dx, b.dy)
      ..lineTo(
        b.dx - l * math.cos(angle - 0.45),
        b.dy - l * math.sin(angle - 0.45),
      )
      ..lineTo(
        b.dx - l * math.cos(angle + 0.45),
        b.dy - l * math.sin(angle + 0.45),
      )
      ..close();
    canvas.drawPath(fleche, Paint()..color = t.couleur);
    final String texte = <String>[
      if (t.libelle.isNotEmpty) t.libelle,
      if (t.duree.isNotEmpty) t.duree,
    ].join(' · ');
    if (texte.isNotEmpty) {
      final int m = t.points.length ~/ 2;
      final Offset milieu = t.points.length.isEven
          ? (t.points[m - 1] + t.points[m]) / 2
          : t.points[m];
      _texte(canvas, texte, camera.versEcran(milieu) + const Offset(0, -12));
    }
  }

  void _peindreBrouillon(Canvas canvas) {
    if (brouillon.isEmpty) return;
    final Paint trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = couleurs.brouillon;
    if (brouillon.length > 1) {
      canvas.drawPath(
        _chemin(brouillon, ferme: brouillonFerme && brouillon.length > 2),
        trait,
      );
    }
    for (final Offset o in brouillon) {
      canvas.drawCircle(
        camera.versEcran(o),
        4,
        Paint()..color = couleurs.brouillon,
      );
    }
  }

  void _peindreRepere(Canvas canvas, Repere r) {
    final Offset c = camera.versEcran(r.position);
    final bool choisi = r.id == selection;
    canvas
      ..drawCircle(
        c + const Offset(0, 1.5),
        rayonRepere + 1,
        Paint()..color = const Color(0x55000000),
      )
      ..drawCircle(
        c,
        rayonRepere,
        Paint()..color = choisi ? couleurs.repereSelection : couleurs.repere,
      )
      ..drawCircle(
        c,
        rayonRepere,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFFFFF),
      );
    final IconData icone = iconeRepere(r.icone);
    final TextPainter tp = cache
        .texte(
          icone,
          () => <TextPainter>[
            TextPainter(
              text: TextSpan(
                text: String.fromCharCode(icone.codePoint),
                style: TextStyle(
                  fontFamily: icone.fontFamily,
                  package: icone.fontPackage,
                  fontSize: 13,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout(),
          ],
        )
        .first;
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    if (r.sousCarte != null) {
      canvas.drawCircle(
        c + const Offset(rayonRepere * 0.75, -rayonRepere * 0.75),
        4,
        Paint()..color = couleurs.repereSelection,
      );
    }
    if (r.libelle.isNotEmpty) {
      _texte(canvas, r.libelle, c + const Offset(0, rayonRepere + 9));
    }
  }

  void _texte(Canvas canvas, String texte, Offset centre, {bool gras = false}) {
    final List<TextPainter> t = cache.texte(
      (texte, gras, couleurs.texte, couleurs.contourTexte),
      () {
        final TextStyle style = TextStyle(
          fontFamily: Polices.texte,
          fontSize: 12,
          fontWeight: gras ? FontWeight.w700 : FontWeight.w600,
        );
        return <TextPainter>[
          TextPainter(
            text: TextSpan(
              text: texte,
              style: style.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 3
                  ..color = couleurs.contourTexte,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 220),
          TextPainter(
            text: TextSpan(
              text: texte,
              style: style.copyWith(color: couleurs.texte),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 220),
        ];
      },
    );
    final Offset o = centre - Offset(t[1].width / 2, t[1].height / 2);
    t[0].paint(canvas, o);
    t[1].paint(canvas, o);
  }

  @override
  bool shouldRepaint(PeintreCarte old) =>
      old.carte != carte ||
      old.tuiles != tuiles ||
      old.camera != camera ||
      old.selection != selection ||
      old.brouillon != brouillon ||
      old.brouillonFerme != brouillonFerme ||
      old.calques != calques ||
      old.couleurs != couleurs ||
      old.dessin != dessin;
}

/// Icône d'un repère.
IconData iconeRepere(IconeRepere i) => switch (i) {
  IconeRepere.royaume => Icons.castle_outlined,
  IconeRepere.region => Icons.terrain,
  IconeRepere.ville => Icons.location_city,
  IconeRepere.village => Icons.holiday_village_outlined,
  IconeRepere.batiment => Icons.account_balance_outlined,
  IconeRepere.nature => Icons.forest_outlined,
  IconeRepere.autre => Icons.place,
};

/// Élément de la carte sous le point [ecran] : repère d'abord, puis trajet,
/// puis zone. Renvoie son id.
String? elementSous(Carte carte, CameraCarte camera, Offset ecran) {
  for (final Repere r in carte.reperes.reversed) {
    if ((camera.versEcran(r.position) - ecran).distance <=
        PeintreCarte.rayonRepere + 4) {
      return r.id;
    }
  }
  for (final Trace t in carte.trajets.reversed) {
    for (int i = 0; i + 1 < t.points.length; i++) {
      if (_distanceSegment(
            ecran,
            camera.versEcran(t.points[i]),
            camera.versEcran(t.points[i + 1]),
          ) <=
          8) {
        return t.id;
      }
    }
  }
  final Offset image = camera.versImage(ecran);
  for (final Trace z in carte.zones.reversed) {
    if (z.points.length < 3) continue;
    final Path path = Path()..addPolygon(z.points, true);
    if (path.contains(image)) return z.id;
  }
  return null;
}

double _distanceSegment(Offset p, Offset a, Offset b) {
  final Offset ab = b - a;
  final double l2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (l2 == 0) return (p - a).distance;
  final double t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(
    0.0,
    1.0,
  );
  return (p - (a + ab * t)).distance;
}
