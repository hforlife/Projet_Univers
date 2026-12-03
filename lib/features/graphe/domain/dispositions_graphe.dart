import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/toiles/domain/disposition.dart';

/// Façons de placer les nœuds du graphe.
enum DispositionGraphe {
  /// Simulation physique (ressorts et répulsion), animée.
  forces,

  /// Cercles concentriques autour d'une fiche.
  radial,

  /// Arbre de haut en bas.
  hierarchie,

  /// Chaque faction au centre de ses membres.
  factions,
}

/// Positions calculées une fois (sans simulation).
abstract final class DispositionsGraphe {
  /// Type de fiche qui forme un groupe.
  static const Set<String> typesGroupes = <String>{'faction'};

  /// Positions `[x0, y0, x1, y1…]` de [g] pour [d] (autre que forces).
  /// [racine] : centre du radial ou de l'arbre (sinon, le plus connecté).
  static Float32List calculer(
    GrapheDonnees g,
    DispositionGraphe d, {
    int? racine,
  }) {
    final int n = g.noeuds.length;
    final Float32List p = Float32List(2 * n);
    if (n == 0) return p;
    int plusConnecte() {
      int m = 0;
      for (int i = 1; i < n; i++) {
        if (g.degres[i] > g.degres[m]) m = i;
      }
      return m;
    }

    switch (d) {
      case DispositionGraphe.forces:
        return p;
      case DispositionGraphe.radial || DispositionGraphe.hierarchie:
        final int r = racine ?? plusConnecte();
        final Map<String, Offset> pos = Disposition.calculer(
          d == DispositionGraphe.radial
              ? TypeDisposition.radiale
              : TypeDisposition.arbreVertical,
          <NoeudDispo>[
            for (final NoeudGraphe x in g.noeuds) NoeudDispo(x.id, 18, 18),
          ],
          <LienDispo>[
            for (final AreteGraphe a in g.aretes)
              LienDispo(g.noeuds[a.source].id, g.noeuds[a.cible].id),
          ],
          racine: g.noeuds[r].id,
          ecart: 26,
        );
        for (int i = 0; i < n; i++) {
          final Offset o = pos[g.noeuds[i].id] ?? Offset.zero;
          p[2 * i] = o.dx + 9;
          p[2 * i + 1] = o.dy + 9;
        }
        return p;
      case DispositionGraphe.factions:
        return _parFaction(g, p);
    }
  }

  static Float32List _parFaction(GrapheDonnees g, Float32List p) {
    final int n = g.noeuds.length;
    final List<(int, List<int>)> groupes = g.groupes(typesGroupes);
    final Set<int> places = <int>{};
    // Taille de chaque groupe : rayon selon le nombre de membres.
    double rayon(int membres) => 40 + 14 * math.sqrt(membres.toDouble());
    // Chaque groupe occupe sur le grand cercle un arc à sa taille ; le
    // cercle est assez grand pour que deux groupes voisins ne se
    // touchent pas (corde ≥ somme des rayons), et les arcs sont étirés
    // pour faire tout le tour.
    final double tour = groupes.fold(
      0,
      (double s, (int, List<int>) x) => s + 2 * rayon(x.$2.length) + 80,
    );
    final double grand = math.max(240, 1.2 * tour / (2 * math.pi));
    final double etirement = groupes.isEmpty ? 1 : 2 * math.pi / (tour / grand);
    double angle = 0;
    for (final (int f, List<int> membres) in groupes) {
      final double r = rayon(membres.length);
      angle += (r + 40) / grand * etirement;
      final double cx = math.cos(angle) * grand;
      final double cy = math.sin(angle) * grand;
      angle += (r + 40) / grand * etirement;
      p[2 * f] = cx;
      p[2 * f + 1] = cy;
      places.add(f);
      for (int k = 0; k < membres.length; k++) {
        // Spirale de Fermat : répartition régulière dans le disque.
        final double rr = r * math.sqrt((k + 0.5) / membres.length);
        final double a = k * 2.39996;
        p[2 * membres[k]] = cx + math.cos(a) * rr;
        p[2 * membres[k] + 1] = cy + math.sin(a) * rr;
        places.add(membres[k]);
      }
    }
    // Les autres : un anneau extérieur.
    final List<int> reste = <int>[
      for (int i = 0; i < n; i++)
        if (!places.contains(i)) i,
    ];
    final double ext = grand + 260;
    for (int k = 0; k < reste.length; k++) {
      final double a = 2 * math.pi * k / math.max(1, reste.length);
      final double r = ext + (k.isOdd ? 40 : 0);
      p[2 * reste[k]] = math.cos(a) * r;
      p[2 * reste[k] + 1] = math.sin(a) * r;
    }
    return p;
  }
}

/// Halo d'un groupe, en coordonnées du monde.
@immutable
class HaloGraphe {
  const new({
    required this.centre,
    required this.rayon,
    required this.couleur,
    required this.libelle,
    this.enveloppe = const <Offset>[],
  });

  /// Marge entre les membres et le bord du halo.
  static const double marge = 26;

  /// Centre et rayon d'un cercle qui englobe le halo (tri, étiquette,
  /// test « hors de l'écran »).
  final Offset centre;
  final double rayon;
  final Color couleur;
  final String libelle;

  /// Enveloppe convexe des membres (sens trigonométrique) ; le halo
  /// dessiné l'entoure à [marge], coins arrondis.
  final List<Offset> enveloppe;

  /// Haut du halo (pour l'étiquette).
  double get haut => enveloppe.isEmpty
      ? centre.dy - rayon
      : enveloppe.map((Offset o) => o.dy).reduce(math.min) - marge;

  /// Contour lissé : l'enveloppe gonflée de [marge] (segments décalés,
  /// arcs de cercle aux sommets). Un seul membre : un cercle.
  Path contour() {
    final List<Offset> v = enveloppe;
    if (v.length < 2) {
      return Path()..addOval(
        Rect.fromCircle(center: v.isEmpty ? centre : v.first, radius: marge),
      );
    }
    final int n = v.length;
    Offset normale(int i) {
      final Offset d = v[(i + 1) % n] - v[i];
      final double l = d.distance;
      return l == 0 ? const Offset(0, -1) : Offset(d.dy / l, -d.dx / l);
    }

    final Path chemin = Path();
    for (int i = 0; i < n; i++) {
      final Offset avant = normale((i - 1 + n) % n);
      final Offset apres = normale(i);
      final double a0 = math.atan2(avant.dy, avant.dx);
      double balayage = math.atan2(apres.dy, apres.dx) - a0;
      // Polygone convexe parcouru dans un sens : on tourne toujours du
      // même côté, d'au plus un demi-tour (deux points : demi-tour).
      while (balayage < 0) {
        balayage += 2 * math.pi;
      }
      while (balayage > 2 * math.pi) {
        balayage -= 2 * math.pi;
      }
      final Rect cercle = Rect.fromCircle(center: v[i], radius: marge);
      if (i == 0) {
        chemin.arcTo(cercle, a0, balayage, true);
      } else {
        chemin.arcTo(cercle, a0, balayage, false);
      }
    }
    return chemin..close();
  }

  /// Enveloppe convexe de [points] (chaîne monotone d'Andrew), dans le
  /// sens où les normales `(dy, -dx)` pointent vers l'extérieur.
  static List<Offset> enveloppeConvexe(List<Offset> points) {
    final List<Offset> p = <Offset>{...points}.toList()
      ..sort(
        (Offset a, Offset b) =>
            a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy),
      );
    if (p.length < 3) return p;
    double croix(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final List<Offset> bas = <Offset>[];
    for (final Offset q in p) {
      while (bas.length >= 2 && croix(bas[bas.length - 2], bas.last, q) <= 0) {
        bas.removeLast();
      }
      bas.add(q);
    }
    final List<Offset> haut = <Offset>[];
    for (final Offset q in p.reversed) {
      while (haut.length >= 2 &&
          croix(haut[haut.length - 2], haut.last, q) <= 0) {
        haut.removeLast();
      }
      haut.add(q);
    }
    return <Offset>[
      ...bas.sublist(0, bas.length - 1),
      ...haut.sublist(0, haut.length - 1),
    ];
  }

  /// Halos des [groupes] (voir `GrapheDonnees.groupes`) pour les
  /// [positions] courantes.
  static List<HaloGraphe> calculer(
    GrapheDonnees g,
    Float32List positions,
    List<(int, List<int>)> groupes,
    List<Color> couleurs, {
    int membresMin = 2,
  }) => <HaloGraphe>[
    for (final (int k, (int f, List<int> membres)) in groupes.indexed)
      if (membres.length >= membresMin)
        _halo(g, positions, f, membres, couleurs[k % couleurs.length]),
  ];

  // ignore: prefer_constructors_over_static_methods — aide privée.
  static HaloGraphe _halo(
    GrapheDonnees g,
    Float32List p,
    int f,
    List<int> membres,
    Color couleur,
  ) {
    final List<Offset> points = <Offset>[
      for (final int i in <int>[f, ...membres]) Offset(p[2 * i], p[2 * i + 1]),
    ];
    double sx = 0;
    double sy = 0;
    for (final Offset o in points) {
      sx += o.dx;
      sy += o.dy;
    }
    final Offset c = Offset(sx / points.length, sy / points.length);
    double r = 0;
    for (final Offset o in points) {
      r = math.max(r, (o - c).distance);
    }
    return HaloGraphe(
      centre: c,
      rayon: r + marge,
      couleur: couleur,
      libelle: g.noeuds[f].titre,
      enveloppe: enveloppeConvexe(points),
    );
  }
}
