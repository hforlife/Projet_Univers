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
  });

  final Offset centre;
  final double rayon;
  final Color couleur;
  final String libelle;

  /// Halos des [groupes] (voir `GrapheDonnees.groupes`) pour les
  /// [positions] courantes : un cercle qui englobe le groupe.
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
    final List<int> tous = <int>[f, ...membres];
    double sx = 0;
    double sy = 0;
    for (final int i in tous) {
      sx += p[2 * i];
      sy += p[2 * i + 1];
    }
    final Offset c = Offset(sx / tous.length, sy / tous.length);
    double r = 0;
    for (final int i in tous) {
      r = math.max(r, (Offset(p[2 * i], p[2 * i + 1]) - c).distance);
    }
    return HaloGraphe(
      centre: c,
      rayon: r + 26,
      couleur: couleur,
      libelle: g.noeuds[f].titre,
    );
  }
}
