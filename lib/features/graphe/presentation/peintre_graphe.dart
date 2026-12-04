import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals;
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

  /// Deux triangles : le segment (ax, ay) → (bx, by) épaissi de
  /// (nx, ny) de chaque côté.
  void ajouterSegment(
    double ax,
    double ay,
    double bx,
    double by,
    double nx,
    double ny,
  ) {
    while (longueur + 12 > _donnees.length) {
      _agrandir();
    }
    final Float32List d = _donnees;
    int k = longueur;
    d[k++] = ax + nx;
    d[k++] = ay + ny;
    d[k++] = bx + nx;
    d[k++] = by + ny;
    d[k++] = bx - nx;
    d[k++] = by - ny;
    d[k++] = bx - nx;
    d[k++] = by - ny;
    d[k++] = ax + nx;
    d[k++] = ay + ny;
    d[k++] = ax - nx;
    d[k++] = ay - ny;
    longueur = k;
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

/// Ce qui ne dépend que du graphe et des couleurs, calculé une fois et
/// non à chaque image : extrémités et couleurs des arêtes, groupe de
/// dessin (type, taille) de chaque nœud (lot V3-1).
class PrecalculGraphe {
  new _({
    required this.sources,
    required this.cibles,
    required this.liens,
    required this.couleurs,
    required this.couleursEstompees,
    required this.groupeDe,
    required this.groupes,
  }) : tampons = <TamponPoints>[
         for (int k = 0; k < 2 * groupes.length; k++) TamponPoints(),
       ];

  factory calculer(
    GrapheDonnees g, {
    required Color couleurLien,
    required Map<String, Color> couleursAretes,
    required double Function(int i) rayon,
  }) {
    final int m = g.aretes.length;
    final Int32List sources = Int32List(m);
    final Int32List cibles = Int32List(m);
    final Uint8List liens = Uint8List(m);
    final Int32List couleurs = Int32List(m);
    final Int32List estompees = Int32List(m);
    for (int k = 0; k < m; k++) {
      final AreteGraphe a = g.aretes[k];
      sources[k] = a.source;
      cibles[k] = a.cible;
      final bool lien = a.genre == GenreArete.lien;
      liens[k] = lien ? 1 : 0;
      final Color base = lien
          ? couleurLien
          : (couleursAretes[a.style] ?? couleurLien);
      couleurs[k] = base.toARGB32();
      estompees[k] = base.withValues(alpha: 0.12).toARGB32();
    }
    final Map<(String, double), int> indices = <(String, double), int>{};
    final Int32List groupeDe = Int32List(g.noeuds.length);
    for (int i = 0; i < g.noeuds.length; i++) {
      groupeDe[i] = indices.putIfAbsent((
        g.noeuds[i].type,
        rayon(i),
      ), () => indices.length);
    }
    return PrecalculGraphe._(
      sources: sources,
      cibles: cibles,
      liens: liens,
      couleurs: couleurs,
      couleursEstompees: estompees,
      groupeDe: groupeDe,
      groupes: indices.keys.toList(),
    );
  }

  final Int32List sources;
  final Int32List cibles;

  /// 1 pour un simple lien, 0 pour une relation.
  final Uint8List liens;

  /// Couleur ARGB de chaque arête, normale et estompée.
  final Int32List couleurs;
  final Int32List couleursEstompees;

  /// Groupe de dessin de chaque nœud (indice dans [groupes]).
  final Int32List groupeDe;
  final List<(String, double)> groupes;

  /// Points de chaque groupe : [groupes] normaux, puis estompés.
  final List<TamponPoints> tampons;
}

/// Cache du dessin : étiquettes (mise en page du texte faite une fois)
/// et tampons de coordonnées, réutilisés d'une image à l'autre.
class CacheEtiquettes {
  PrecalculGraphe? _precalcul;
  (GrapheDonnees, Color, Map<String, Color>, bool)? _clePrecalcul;

  /// Précalcul pour ce graphe et ces couleurs (recalculé s'ils changent).
  PrecalculGraphe precalcul(
    GrapheDonnees g, {
    required Color couleurLien,
    required Map<String, Color> couleursAretes,
    required bool tailleSelonLiens,
    required double Function(int i) rayon,
  }) {
    final PrecalculGraphe? actuel = _precalcul;
    final (GrapheDonnees, Color, Map<String, Color>, bool)? ancienne =
        _clePrecalcul;
    // La taille des nœuds (selon leurs liens ou non) change les groupes.
    if (actuel != null &&
        ancienne != null &&
        identical(ancienne.$1, g) &&
        ancienne.$2 == couleurLien &&
        mapEquals(ancienne.$3, couleursAretes) &&
        ancienne.$4 == tailleSelonLiens) {
      return actuel;
    }
    _clePrecalcul = (g, couleurLien, couleursAretes, tailleSelonLiens);
    return _precalcul = PrecalculGraphe.calculer(
      g,
      couleurLien: couleurLien,
      couleursAretes: couleursAretes,
      rayon: rayon,
    );
  }

  // Halos : ils ne dépendent que des positions et des groupes, pas de la
  // caméra. Les recalculer (enveloppes convexes, contours) à chaque image
  // coûtait plus que tout le reste du dessin (lot V3-7).
  (GrapheDonnees, Float32List, List<(int, List<int>)>, List<Color>)? _cleHalos;
  List<(HaloGraphe, Path)> _halos = const <(HaloGraphe, Path)>[];
  double _limiteHalos = 0;

  /// Halos compacts (rayon au plus 30 % de l'étendue du graphe : un
  /// groupe dispersé n'est pas lisible), avec leur contour.
  (List<(HaloGraphe, Path)>, double) halos(
    GrapheDonnees g,
    Float32List p,
    List<(int, List<int>)> groupes,
    List<Color> couleurs,
  ) {
    final ancienne = _cleHalos;
    if (ancienne != null &&
        identical(ancienne.$1, g) &&
        identical(ancienne.$2, p) &&
        identical(ancienne.$3, groupes) &&
        identical(ancienne.$4, couleurs)) {
      return (_halos, _limiteHalos);
    }
    _cleHalos = (g, p, groupes, couleurs);
    final List<HaloGraphe> tous = groupes.isEmpty || couleurs.isEmpty
        ? const <HaloGraphe>[]
        : HaloGraphe.calculer(g, p, groupes, couleurs);
    double minX = double.infinity;
    double maxX = -double.infinity;
    double minY = double.infinity;
    double maxY = -double.infinity;
    if (tous.isNotEmpty) {
      for (int i = 0; i < g.noeuds.length; i++) {
        minX = math.min(minX, p[2 * i]);
        maxX = math.max(maxX, p[2 * i]);
        minY = math.min(minY, p[2 * i + 1]);
        maxY = math.max(maxY, p[2 * i + 1]);
      }
    }
    _limiteHalos = tous.isEmpty ? 0 : 0.3 * math.max(maxX - minX, maxY - minY);
    _halos = <(HaloGraphe, Path)>[
      for (final HaloGraphe h in tous)
        if (h.rayon <= _limiteHalos) (h, h.contour()),
    ];
    return (_halos, _limiteHalos);
  }

  GrapheDonnees? _graphePourDegres;
  List<int> _parDegre = const <int>[];

  /// Indices des nœuds, les plus connectés d'abord (ordre des étiquettes).
  List<int> parDegre(GrapheDonnees g) {
    if (identical(_graphePourDegres, g)) return _parDegre;
    _graphePourDegres = g;
    return _parDegre = List<int>.generate(g.noeuds.length, (int i) => i)
      ..sort((int a, int b) => g.degres[b].compareTo(g.degres[a]));
  }

  Uint8List _visibles = Uint8List(0);

  /// Drapeaux « visible à l'écran » des [n] nœuds, remis à zéro.
  Uint8List visibles(int n) {
    if (_visibles.length < n) {
      _visibles = Uint8List(n);
    } else {
      _visibles.fillRange(0, n, 0);
    }
    return _visibles;
  }

  final Map<Object, TamponPoints> _tampons = <Object, TamponPoints>{};

  /// Couleurs des sommets des arêtes.
  final TamponEntiers couleursSommets = TamponEntiers();

  /// Tampon vidé pour [cle].
  TamponPoints tampon(Object cle) =>
      (_tampons[cle] ??= TamponPoints())..longueur = 0;

  /// Étiquettes mises en page, avec leur style (les nœuds et les halos
  /// n'ont pas le même) : un changement de style ne refait que l'entrée
  /// concernée. Vider tout le cache à chaque changement de style
  /// recalculait chaque image toutes les étiquettes quand nœuds et halos
  /// alternaient (~55 ms par image à 5 000 nœuds, lot V3-1).
  final Map<String, (TextStyle, TextPainter)> _cache =
      <String, (TextStyle, TextPainter)>{};
  static const int _maximum = 800;

  TextPainter obtenir(String cle, String texte, TextStyle style) {
    final (TextStyle, TextPainter)? existant = _cache.remove(cle);
    if (existant != null) {
      if (existant.$1 == style) {
        _cache[cle] = existant; // plus récent en fin
        return existant.$2;
      }
      existant.$2.dispose();
    }
    final TextPainter tp = TextPainter(
      text: TextSpan(text: texte, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 220);
    _cache[cle] = (style, tp);
    if (_cache.length > _maximum) {
      _cache.remove(_cache.keys.first)?.$2.dispose();
    }
    return tp;
  }

  void _vider() {
    for (final (TextStyle _, TextPainter tp) in _cache.values) {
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

  /// Étiquettes de halos au plus, et rayon minimal (px à l'écran) d'un
  /// halo étiqueté.
  static const int maxEtiquettesHalos = 60;
  static const double rayonEtiquetteHalo = 30;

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
    // Halos en cache ; hors de l'écran : ni contour ni étiquette.
    final List<HaloGraphe> halos = <HaloGraphe>[];
    for (final (HaloGraphe h, Path contour)
        in cache.halos(graphe, p, groupes, couleursHalos).$1) {
      if (!vue.overlaps(Rect.fromCircle(center: h.centre, radius: h.rayon))) {
        continue;
      }
      halos.add(h);
      canvas
        ..drawPath(contour, Paint()..color = h.couleur.withValues(alpha: 0.07))
        ..drawPath(
          contour,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 / e
            ..color = h.couleur.withValues(alpha: 0.35),
        );
    }

    final PrecalculGraphe pre = cache.precalcul(
      graphe,
      couleurLien: couleurLien,
      couleursAretes: couleursAretes,
      tailleSelonLiens: tailleSelonLiens,
      rayon: _rayon,
    );
    final TamponPoints sommets = cache.tampon('sommets');
    final TamponEntiers couleurs = cache.couleursSommets..longueur = 0;
    final List<AreteGraphe> aretes = graphe.aretes;
    final double demiLien = 0.6 / e;
    final double demiRelation = 1.0 / e;
    final double gauche = vue.left;
    final double droite = vue.right;
    final double haut = vue.top;
    final double bas = vue.bottom;
    for (int k = 0; k < aretes.length; k++) {
      final int s = pre.sources[k];
      final int t = pre.cibles[k];
      final double x1 = p[2 * s];
      final double y1 = p[2 * s + 1];
      final double x2 = p[2 * t];
      final double y2 = p[2 * t + 1];
      // Rectangle englobant hors de l'écran : rien à tracer.
      if ((x1 > x2 ? x1 : x2) < gauche ||
          (x1 < x2 ? x1 : x2) > droite ||
          (y1 > y2 ? y1 : y2) < haut ||
          (y1 < y2 ? y1 : y2) > bas) {
        continue;
      }
      final double dx = x2 - x1;
      final double dy = y2 - y1;
      final double longueur = math.sqrt(dx * dx + dy * dy);
      if (longueur == 0) continue;
      final bool lien = pre.liens[k] == 1;
      // Demi-épaisseur, constante à l'écran.
      final double demi = lien ? demiLien : demiRelation;
      final double nx = -dy / longueur * demi;
      final double ny = dx / longueur * demi;
      final bool estompee = foyer != null && s != foyer && t != foyer;
      final int c = estompee ? pre.couleursEstompees[k] : pre.couleurs[k];
      if (!lien && stylesPointilles.contains(aretes[k].style)) {
        // Pointillés : traits de 6 px, espaces de 4 px, à l'écran.
        final double trait = 6 / e;
        final double pas = 10 / e;
        final double ux = dx / longueur;
        final double uy = dy / longueur;
        for (double d = 0; d < longueur; d += pas) {
          final double f = math.min(d + trait, longueur);
          sommets.ajouterSegment(
            x1 + ux * d,
            y1 + uy * d,
            x1 + ux * f,
            y1 + uy * f,
            nx,
            ny,
          );
          couleurs.ajouterRepete(c, 6);
        }
      } else {
        sommets.ajouterSegment(x1, y1, x2, y2, nx, ny);
        couleurs.ajouterRepete(c, 6);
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

    // Nœuds : points ronds, UN appel par (type, taille, estompé), groupes
    // calculés une fois par graphe. Mesuré sur un GPU intégré (Intel UHD
    // 620) : c'est la méthode la moins chère ; une image de cercle teintée
    // par nœud (drawAtlas) coûtait près de trois fois plus.
    final Uint8List visible = cache.visibles(n);
    int nbVisibles = 0;
    final int nbGroupes = pre.groupes.length;
    for (final TamponPoints t in pre.tampons) {
      t.longueur = 0;
    }
    for (int i = 0; i < n; i++) {
      final double x = p[2 * i];
      final double y = p[2 * i + 1];
      if (x < gauche || x > droite || y < haut || y > bas) continue;
      visible[i] = 1;
      nbVisibles++;
      final bool estompe = focus != null && !focus.contains(i);
      pre.tampons[pre.groupeDe[i] + (estompe ? nbGroupes : 0)].ajouter2(x, y);
    }
    stats?.noeuds = nbVisibles;
    final Paint point = Paint()..strokeCap = StrokeCap.round;
    // Les estompés d'abord : les nœuds en évidence passent dessus.
    for (int g = 2 * nbGroupes - 1; g >= 0; g--) {
      final TamponPoints t = pre.tampons[g];
      if (t.longueur == 0) continue;
      final (String type, double rayon) = pre.groupes[g % nbGroupes];
      final Color couleur = couleursTypes[type] ?? couleurDefaut;
      point
        ..color = g >= nbGroupes ? couleur.withValues(alpha: 0.25) : couleur
        ..strokeWidth = rayon * 2;
      canvas.drawRawPoints(PointMode.points, t.vue, point);
    }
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
    final List<int> etiquettes = <int>[];
    if (focus != null) {
      for (final int i in focus) {
        if (etiquettes.length >= maxEtiquettes) break;
        if (visible[i] == 1) etiquettes.add(i);
      }
    }
    if (e >= seuilEtiquettes) {
      for (final int i in cache.parDegre(graphe)) {
        if (etiquettes.length >= maxEtiquettes) break;
        if (visible[i] == 1 && (focus == null || !focus.contains(i))) {
          etiquettes.add(i);
        }
      }
    }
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
    // Étiquettes des halos : seulement les halos assez grands à l'écran,
    // sans chevauchement, et au plus [maxEtiquettesHalos].
    int etiquettesHalos = 0;
    for (final HaloGraphe h in halos) {
      if (etiquettesHalos >= maxEtiquettesHalos) break;
      if (h.rayon * e < rayonEtiquetteHalo) continue;
      final TextPainter tp = cache.obtenir(
        'halo:${h.libelle}',
        h.libelle.toUpperCase(),
        styleEtiquette.copyWith(
          color: h.couleur,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      );
      final Offset haut = camera.versEcran(Offset(h.centre.dx, h.haut));
      final Offset coin = haut + Offset(-tp.width / 2, -tp.height - 2);
      final Rect r = (coin & tp.size).inflate(2);
      if (posees.any(r.overlaps)) continue;
      posees.add(r);
      tp.paint(canvas, coin);
      etiquettesHalos++;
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
