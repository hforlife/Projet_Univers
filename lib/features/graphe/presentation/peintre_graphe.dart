import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/graphe/domain/camera_graphe.dart';
import 'package:projet_univers/features/graphe/domain/dispositions_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';

/// Taille d'un nœud (unités du monde) selon son nombre d'arêtes. Trois
/// tailles seulement : les nœuds se dessinent par lots.
double rayonNoeud(int degre) => degre <= 1 ? 4 : (degre <= 5 ? 6 : 9);

/// Nœud sous le point [ecran], ou `null` (le plus proche dans le rayon).
int? noeudSous(
  Offset ecran,
  GrapheDonnees graphe,
  Float32List? positions,
  CameraGraphe camera,
) {
  if (positions == null || positions.length < graphe.noeuds.length * 2) {
    return null;
  }
  final Offset monde = camera.versMonde(ecran);
  int? meilleur;
  double meilleureDistance = double.infinity;
  for (int i = 0; i < graphe.noeuds.length; i++) {
    final double dx = positions[2 * i] - monde.dx;
    final double dy = positions[2 * i + 1] - monde.dy;
    final double d2 = dx * dx + dy * dy;
    // Au moins 10 px à l'écran : facile à toucher même dézoomé.
    final double tolerance = math.max(
      rayonNoeud(graphe.degres[i]) + 2,
      10 / camera.echelle,
    );
    if (d2 <= tolerance * tolerance && d2 < meilleureDistance) {
      meilleureDistance = d2;
      meilleur = i;
    }
  }
  return meilleur;
}

/// Tampon de coordonnées réutilisé d'une image à l'autre (aucune
/// allocation par arête ou par nœud pendant le dessin).
class TamponPoints {
  Float32List _donnees = Float32List(256);
  int longueur = 0;

  void ajouter2(double a, double b) {
    if (longueur + 2 > _donnees.length) _agrandir();
    _donnees[longueur++] = a;
    _donnees[longueur++] = b;
  }

  void ajouter4(double a, double b, double c, double d) {
    if (longueur + 4 > _donnees.length) _agrandir();
    _donnees[longueur++] = a;
    _donnees[longueur++] = b;
    _donnees[longueur++] = c;
    _donnees[longueur++] = d;
  }

  void _agrandir() {
    _donnees = Float32List(_donnees.length * 2)..setAll(0, _donnees);
  }

  /// Vue sur la partie remplie (sans copie).
  Float32List get vue => Float32List.sublistView(_donnees, 0, longueur);
}

/// Tampon d'entiers (couleurs) réutilisé d'une image à l'autre.
class TamponEntiers {
  Int32List _donnees = Int32List(1024);
  int longueur = 0;

  void ajouterRepete(int valeur, int fois) {
    while (longueur + fois > _donnees.length) {
      _donnees = Int32List(_donnees.length * 2)..setAll(0, _donnees);
    }
    _donnees.fillRange(longueur, longueur + fois, valeur);
    longueur += fois;
  }

  Int32List get vue => Int32List.sublistView(_donnees, 0, longueur);
}

/// Cache du dessin : étiquettes (mise en page du texte faite une fois)
/// et tampons de coordonnées, réutilisés d'une image à l'autre.
class CacheEtiquettes {
  final Map<Object, TamponPoints> _tampons = <Object, TamponPoints>{};

  /// Couleurs des sommets des arêtes.
  final TamponEntiers couleursSommets = TamponEntiers();

  /// Tampon vidé pour [cle].
  TamponPoints tampon(Object cle) =>
      (_tampons[cle] ??= TamponPoints())..longueur = 0;

  /// Tampon pour [cle], SANS le vider (accumulation pendant un dessin).
  TamponPoints tampon2(Object cle) => _tampons[cle] ??= TamponPoints();

  /// Tampons remplis pendant le dessin en cours.
  Iterable<MapEntry<Object, TamponPoints>> get tamponsRemplis => _tampons
      .entries
      .where((MapEntry<Object, TamponPoints> e) => e.value.longueur > 0);

  void viderTampons() {
    for (final TamponPoints t in _tampons.values) {
      t.longueur = 0;
    }
  }

  final Map<String, TextPainter> _cache = <String, TextPainter>{};
  static const int _maximum = 800;
  TextStyle? _style;

  TextPainter obtenir(String cle, String texte, TextStyle style) {
    if (style != _style) {
      _vider();
      _style = style;
    }
    final TextPainter? existant = _cache.remove(cle);
    if (existant != null) {
      _cache[cle] = existant; // plus récent en fin
      return existant;
    }
    final TextPainter tp = TextPainter(
      text: TextSpan(text: texte, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 220);
    _cache[cle] = tp;
    if (_cache.length > _maximum) {
      _cache.remove(_cache.keys.first)?.dispose();
    }
    return tp;
  }

  void _vider() {
    for (final TextPainter tp in _cache.values) {
      tp.dispose();
    }
    _cache.clear();
  }

  void dispose() => _vider();
}

/// Statistiques du dernier dessin (tests, mesures).
class StatistiquesDessin {
  int noeuds = 0;
  int aretes = 0;
  int etiquettes = 0;
}

/// Dessin du graphe.
///
/// Performances (2 000 nœuds visés) :
/// - culling : un nœud hors écran n'est pas dessiné ; une arête seulement
///   si son rectangle englobant ne touche pas l'écran ;
/// - dessin PAR LOTS : un seul `drawRawPoints` par style d'arête et par
///   (couleur, taille) de nœud, au lieu d'un appel par élément ;
/// - étiquettes en coordonnées écran, mises en cache, limitées en nombre.
class PeintreGraphe extends CustomPainter {
  new({
    required this.graphe,
    required this.positions,
    required this.camera,
    required this.couleursTypes,
    required this.couleurDefaut,
    required this.couleursAretes,
    required this.couleurLien,
    required this.couleurSelection,
    required this.styleEtiquette,
    required this.cache,
    this.selection,
    this.survol,
    this.statistiques,
    this.groupes = const <(int, List<int>)>[],
    this.couleursHalos = const <Color>[],
    this.tailleSelonLiens = true,
    this.stylesPointilles = const <String>{},
    this.chemin,
  }) : super(repaint: positions);

  /// Groupes (factions) entourés d'un halo, sous le graphe ; les halos
  /// suivent les nœuds pendant la simulation.
  final List<(int, List<int>)> groupes;
  final List<Color> couleursHalos;

  /// Faux : tous les nœuds ont la même taille.
  final bool tailleSelonLiens;

  /// Styles d'arête (codes de relation) tracés en pointillés.
  final Set<String> stylesPointilles;

  /// Chemin mis en évidence (indices des nœuds, dans l'ordre).
  final List<int>? chemin;

  double _rayon(int i) => tailleSelonLiens ? rayonNoeud(graphe.degres[i]) : 6;

  final GrapheDonnees graphe;
  final ValueNotifier<Float32List?> positions;
  final CameraGraphe camera;
  final Map<String, Color> couleursTypes;
  final Color couleurDefaut;
  final Map<String, Color> couleursAretes;
  final Color couleurLien;
  final Color couleurSelection;
  final TextStyle styleEtiquette;
  final CacheEtiquettes cache;
  final int? selection;
  final int? survol;
  final StatistiquesDessin? statistiques;

  /// Zoom à partir duquel les étiquettes apparaissent.
  static const double seuilEtiquettes = 0.9;
  static const int maxEtiquettes = 200;

  /// Nœuds mis en évidence (survol ou sélection, et leurs voisins).
  Set<int>? _focus() {
    final List<int>? c = chemin;
    if (c != null && c.length > 1) return c.toSet();
    final int? f = survol ?? selection;
    if (f == null) return null;
    final Set<int> s = <int>{f};
    for (final AreteGraphe a in graphe.aretes) {
      if (a.source == f) s.add(a.cible);
      if (a.cible == f) s.add(a.source);
    }
    return s;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Float32List? p = positions.value;
    final int n = graphe.noeuds.length;
    if (p == null || p.length < 2 * n || n == 0) return;
    final StatistiquesDessin? stats = statistiques
      ?..noeuds = 0
      ..aretes = 0
      ..etiquettes = 0;

    final double e = camera.echelle;
    final Rect vue = camera.visible(size).inflate(12 / e);
    final Set<int>? focus = _focus();
    final int? foyer = survol ?? selection;

    canvas
      ..save()
      ..translate(camera.decalage.dx, camera.decalage.dy)
      ..scale(e);

    // Arêtes : UN seul appel drawVertices. Chaque arête est un fin
    // rectangle (deux triangles) de 1 px (lien) ou 2 px (relation) à
    // l'écran, avec sa couleur. Tracer des milliers de traits un par un
    // coûtait ~50 ms par image à un GPU intégré ; un lot de triangles,
    // presque rien.
    List<HaloGraphe> halos = groupes.isEmpty || couleursHalos.isEmpty
        ? const <HaloGraphe>[]
        : HaloGraphe.calculer(graphe, p, groupes, couleursHalos);
    if (halos.isNotEmpty) {
      // Un groupe dispersé sur tout le graphe (simulation) n'est pas un
      // groupe lisible : seuls les halos compacts sont dessinés.
      double minX = double.infinity;
      double maxX = -double.infinity;
      double minY = double.infinity;
      double maxY = -double.infinity;
      for (int i = 0; i < n; i++) {
        minX = math.min(minX, p[2 * i]);
        maxX = math.max(maxX, p[2 * i]);
        minY = math.min(minY, p[2 * i + 1]);
        maxY = math.max(maxY, p[2 * i + 1]);
      }
      final double limite = 0.3 * math.max(maxX - minX, maxY - minY);
      halos = <HaloGraphe>[
        for (final HaloGraphe h in halos)
          if (h.rayon <= limite) h,
      ];
    }
    for (final HaloGraphe h in halos) {
      canvas
        ..drawCircle(
          h.centre,
          h.rayon,
          Paint()..color = h.couleur.withValues(alpha: 0.07),
        )
        ..drawCircle(
          h.centre,
          h.rayon,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 / e
            ..color = h.couleur.withValues(alpha: 0.35),
        );
    }

    final TamponPoints sommets = cache.tampon('sommets');
    final TamponEntiers couleurs = cache.couleursSommets..longueur = 0;
    for (final AreteGraphe a in graphe.aretes) {
      final double x1 = p[2 * a.source];
      final double y1 = p[2 * a.source + 1];
      final double x2 = p[2 * a.cible];
      final double y2 = p[2 * a.cible + 1];
      if (!(x1 >= vue.left &&
              x1 <= vue.right &&
              y1 >= vue.top &&
              y1 <= vue.bottom) &&
          !(x2 >= vue.left &&
              x2 <= vue.right &&
              y2 >= vue.top &&
              y2 <= vue.bottom) &&
          (math.max(x1, x2) < vue.left ||
              math.min(x1, x2) > vue.right ||
              math.max(y1, y2) < vue.top ||
              math.min(y1, y2) > vue.bottom)) {
        continue;
      }
      final double dx = x2 - x1;
      final double dy = y2 - y1;
      final double longueur = math.sqrt(dx * dx + dy * dy);
      if (longueur == 0) continue;
      final bool lien = a.genre == GenreArete.lien;
      // Demi-épaisseur, constante à l'écran.
      final double demi = (lien ? 0.6 : 1.0) / e;
      final double nx = -dy / longueur * demi;
      final double ny = dx / longueur * demi;
      final Color base = lien
          ? couleurLien
          : (couleursAretes[a.style] ?? couleurLien);
      final bool estompee =
          foyer != null && a.source != foyer && a.cible != foyer;
      final int c = (estompee ? base.withValues(alpha: 0.12) : base).toARGB32();
      void segment(double ax, double ay, double bx, double by) {
        sommets
          ..ajouter4(ax + nx, ay + ny, bx + nx, by + ny)
          ..ajouter4(bx - nx, by - ny, ax + nx, ay + ny)
          ..ajouter4(bx - nx, by - ny, ax - nx, ay - ny);
        couleurs.ajouterRepete(c, 6);
      }

      if (!lien && stylesPointilles.contains(a.style)) {
        // Pointillés : traits de 6 px, espaces de 4 px, à l'écran.
        final double trait = 6 / e;
        final double pas = 10 / e;
        final double ux = dx / longueur;
        final double uy = dy / longueur;
        for (double t = 0; t < longueur; t += pas) {
          final double f = math.min(t + trait, longueur);
          segment(x1 + ux * t, y1 + uy * t, x1 + ux * f, y1 + uy * f);
        }
      } else {
        segment(x1, y1, x2, y2);
      }
      stats?.aretes++;
    }
    if (couleurs.longueur > 0) {
      final ui.Vertices triangles = ui.Vertices.raw(
        VertexMode.triangles,
        sommets.vue,
        colors: couleurs.vue,
      );
      // BlendMode.dst : la couleur des sommets, sans teinte du pinceau.
      canvas.drawVertices(triangles, BlendMode.dst, Paint());
      triangles.dispose();
    }
    final List<int>? c = chemin;
    if (c != null && c.length > 1) {
      final Path trace = Path()..moveTo(p[2 * c.first], p[2 * c.first + 1]);
      for (final int i in c.skip(1)) {
        trace.lineTo(p[2 * i], p[2 * i + 1]);
      }
      canvas.drawPath(
        trace,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 / e
          ..strokeJoin = StrokeJoin.round
          ..color = couleurSelection,
      );
    }

    // Nœuds : points ronds, UN appel par (couleur, taille, estompé).
    // Mesuré sur un GPU intégré (Intel UHD 620) : c'est la méthode la
    // moins chère ; une image de cercle teintée par nœud (drawAtlas)
    // coûtait près de trois fois plus.
    final List<int> visibles = <int>[];
    for (int i = 0; i < n; i++) {
      final double x = p[2 * i];
      final double y = p[2 * i + 1];
      if (x < vue.left || x > vue.right || y < vue.top || y > vue.bottom) {
        continue;
      }
      visibles.add(i);
      final bool estompe = focus != null && !focus.contains(i);
      cache
          .tampon2(('n', graphe.noeuds[i].type, _rayon(i), estompe))
          .ajouter2(x, y);
    }
    stats?.noeuds = visibles.length;
    final Paint point = Paint()..strokeCap = StrokeCap.round;
    for (final MapEntry<Object, TamponPoints> g
        in cache.tamponsRemplis.toList()) {
      if (g.key case (
        'n',
        final String type,
        final double rayon,
        final bool estompe,
      )) {
        final Color c = couleursTypes[type] ?? couleurDefaut;
        point
          ..color = estompe ? c.withValues(alpha: 0.25) : c
          ..strokeWidth = rayon * 2;
        canvas.drawRawPoints(PointMode.points, g.value.vue, point);
      }
    }
    cache.viderTampons();
    final int? sel = selection;
    if (sel != null && sel < n) {
      canvas.drawCircle(
        Offset(p[2 * sel], p[2 * sel + 1]),
        _rayon(sel) + 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 / e
          ..color = couleurSelection,
      );
    }
    canvas.restore();

    // Étiquettes, en coordonnées écran : les nœuds en évidence toujours,
    // les autres à partir d'un certain zoom, les plus connectés d'abord.
    final List<int> etiquettes = <int>[
      if (focus != null) ...focus.where(visibles.contains),
      if (e >= seuilEtiquettes)
        ...(<int>[...visibles]..sort(
              (int a, int b) => graphe.degres[b].compareTo(graphe.degres[a]),
            ))
            .where((int i) => focus == null || !focus.contains(i)),
    ].take(maxEtiquettes).toList();
    // Une étiquette qui en chevaucherait une plus prioritaire n'est pas
    // dessinée : lisible même quand le graphe est dense.
    final List<Rect> posees = <Rect>[];
    for (final int i in etiquettes) {
      final TextPainter tp = cache.obtenir(
        graphe.noeuds[i].id,
        graphe.noeuds[i].titre,
        styleEtiquette,
      );
      final Offset ecran = camera.versEcran(Offset(p[2 * i], p[2 * i + 1]));
      final Offset coin = ecran + Offset(-tp.width / 2, _rayon(i) * e + 2);
      final Rect r = (coin & tp.size).inflate(2);
      final bool prioritaire = focus != null && focus.contains(i);
      if (!prioritaire && posees.any(r.overlaps)) continue;
      posees.add(r);
      tp.paint(canvas, coin);
    }
    stats?.etiquettes = posees.length;
    for (final HaloGraphe h in halos) {
      final TextPainter tp = cache.obtenir(
        'halo:${h.libelle}',
        h.libelle.toUpperCase(),
        styleEtiquette.copyWith(
          color: h.couleur,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      );
      final Offset haut = camera.versEcran(h.centre - Offset(0, h.rayon));
      tp.paint(canvas, haut + Offset(-tp.width / 2, -tp.height - 2));
    }
  }

  @override
  bool shouldRepaint(PeintreGraphe ancien) =>
      ancien.graphe != graphe ||
      ancien.camera != camera ||
      ancien.selection != selection ||
      ancien.survol != survol ||
      ancien.couleursTypes != couleursTypes ||
      ancien.styleEtiquette != styleEtiquette ||
      ancien.groupes != groupes ||
      ancien.tailleSelonLiens != tailleSelonLiens ||
      ancien.chemin != chemin;
}
