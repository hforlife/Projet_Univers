import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';

/// Bruit simplex 2D (algorithme de Ken Perlin, version de Stefan
/// Gustavson), avec une table de permutation tirée de la graine.
class BruitSimplex {
  new(int graine) {
    final List<int> p = List<int>.generate(256, (int i) => i)
      ..shuffle(math.Random(graine));
    for (int i = 0; i < 512; i++) {
      _perm[i] = p[i & 255];
    }
  }

  final Int16List _perm = Int16List(512);

  static const List<List<int>> _grad = <List<int>>[
    <int>[1, 1], <int>[-1, 1], <int>[1, -1], <int>[-1, -1], //
    <int>[1, 0], <int>[-1, 0], <int>[0, 1], <int>[0, -1],
  ];
  static final double _f2 = 0.5 * (math.sqrt(3) - 1);
  static final double _g2 = (3 - math.sqrt(3)) / 6;

  /// Valeur entre -1 et 1 environ.
  double bruit(double x, double y) {
    final double s = (x + y) * _f2;
    final int i = (x + s).floor();
    final int j = (y + s).floor();
    final double t = (i + j) * _g2;
    final double x0 = x - (i - t);
    final double y0 = y - (j - t);
    final int i1 = x0 > y0 ? 1 : 0;
    final int j1 = x0 > y0 ? 0 : 1;
    final double x1 = x0 - i1 + _g2;
    final double y1 = y0 - j1 + _g2;
    final double x2 = x0 - 1 + 2 * _g2;
    final double y2 = y0 - 1 + 2 * _g2;
    final int ii = i & 255;
    final int jj = j & 255;
    double coin(int g, double cx, double cy) {
      double t = 0.5 - cx * cx - cy * cy;
      if (t < 0) return 0;
      t *= t;
      final List<int> gr = _grad[g % 8];
      return t * t * (gr[0] * cx + gr[1] * cy);
    }

    final double n0 = coin(_perm[ii + _perm[jj]], x0, y0);
    final double n1 = coin(_perm[ii + i1 + _perm[jj + j1]], x1, y1);
    final double n2 = coin(_perm[ii + 1 + _perm[jj + 1]], x2, y2);
    return 70 * (n0 + n1 + n2);
  }

  /// Somme de [octaves] bruits de fréquence doublée (fBm), entre -1 et 1.
  double fbm(double x, double y, {int octaves = 5}) {
    double somme = 0;
    double amplitude = 1;
    double total = 0;
    double f = 1;
    for (int o = 0; o < octaves; o++) {
      somme += bruit(x * f, y * f) * amplitude;
      total += amplitude;
      amplitude *= 0.5;
      f *= 2;
    }
    return somme / total;
  }
}

/// Masques générés : deux images RVBA de la taille du masque.
typedef MasquesGeneres = ({Uint8List a, Uint8List b});

/// Génère une île ou un continent dans un isolat.
Future<MasquesGeneres> genererTerrain({
  required int largeurMasque,
  required int hauteurMasque,
  required DepartCarte depart,
  required StyleCarte style,
  int graine = 1,
}) => Isolate.run(
  () => genererTerrainSync(
    largeurMasque: largeurMasque,
    hauteurMasque: hauteurMasque,
    depart: depart,
    style: style,
    graine: graine,
  ),
  debugName: 'génération de terrain',
);

/// Altitude (0 à 1) puis terrains : eau sous le niveau de la mer, plage,
/// herbe ou forêt selon l'humidité, roche puis neige en altitude. Le
/// style Sahel donne plus de désert et de savane.
MasquesGeneres genererTerrainSync({
  required int largeurMasque,
  required int hauteurMasque,
  required DepartCarte depart,
  required StyleCarte style,
  int graine = 1,
}) {
  final int n = largeurMasque * hauteurMasque;
  final Uint8List a = Uint8List(n * 4);
  final Uint8List b = Uint8List(n * 4);
  if (depart == DepartCarte.vide) {
    for (int p = 0; p < n * 4; p += 4) {
      a[p + TerrainCarte.eau.index] = 255;
    }
    return (a: a, b: b);
  }
  final BruitSimplex relief = BruitSimplex(graine);
  final BruitSimplex humidite = BruitSimplex(graine + 7919);
  final double base = math.max(largeurMasque, hauteurMasque).toDouble();
  // Échelle du bruit : quelques « bosses » sur la largeur de la carte.
  final double frequence = depart == DepartCarte.ile ? 3.2 : 2.4;
  final bool sahel = style == StyleCarte.sahel;
  final List<double> poids = List<double>.filled(8, 0);

  for (int y = 0; y < hauteurMasque; y++) {
    for (int x = 0; x < largeurMasque; x++) {
      final double u = x / base;
      final double v = y / base;
      // Distance au centre, normalisée sur chaque axe (0 au centre, 1 au
      // bord) : la terre s'éloigne des bords.
      final double dx = (x / largeurMasque - 0.5) * 2;
      final double dy = (y / hauteurMasque - 0.5) * 2;
      final double d = math.sqrt(dx * dx + dy * dy);
      final double bruit = relief.fbm(u * frequence, v * frequence);
      final double e = switch (depart) {
        DepartCarte.ile => 0.7 + bruit * 0.4 - d * d * 0.85,
        _ => 0.72 + bruit * 0.45 - math.pow(d, 3) * 0.5,
      };
      final double h =
          (humidite.fbm(u * 2.5 + 11, v * 2.5 + 3, octaves: 4) + 1) / 2;
      poids.fillRange(0, 8, 0);
      const double mer = 0.5;
      // Transition douce eau / terre (largeur de 0,02 en altitude).
      final double terre = _lisse(mer - 0.01, mer + 0.01, e);
      poids[TerrainCarte.eau.index] = 1 - terre;
      if (terre > 0) {
        final double plage = 1 - _lisse(mer + 0.015, mer + 0.04, e);
        final double haut = _lisse(0.78, 0.84, e);
        final double sommet = _lisse(0.9, 0.95, e);
        final double milieu = (1 - plage) * (1 - haut);
        double foret;
        double herbe;
        double sec;
        if (sahel) {
          sec = 1 - _lisse(0.3, 0.5, h);
          foret = _lisse(0.68, 0.78, h);
          herbe = 1 - sec - foret;
        } else {
          foret = _lisse(0.5, 0.6, h);
          sec = 1 - _lisse(0.18, 0.28, h);
          herbe = (1 - foret - sec).clamp(0, 1);
        }
        poids[TerrainCarte.sable.index] = terre * plage;
        poids[TerrainCarte.foret.index] = terre * milieu * foret;
        poids[TerrainCarte.herbe.index] = terre * milieu * herbe;
        poids[(sahel ? TerrainCarte.desert : TerrainCarte.terre).index] =
            terre * milieu * sec;
        poids[TerrainCarte.roche.index] =
            terre * haut * (1 - plage) * (1 - sommet);
        poids[TerrainCarte.neige.index] =
            terre * sommet * (sahel ? 0.2 : 1) * (1 - plage);
        if (sahel) {
          poids[TerrainCarte.roche.index] += terre * sommet * 0.8 * (1 - plage);
        }
      }
      _ecrire(a, b, (y * largeurMasque + x) * 4, poids);
    }
  }
  return (a: a, b: b);
}

double _lisse(double bas, double haut, double x) {
  final double t = ((x - bas) / (haut - bas)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Normalise les poids à 255 et les range dans les deux images.
void _ecrire(Uint8List a, Uint8List b, int p, List<double> poids) {
  double total = 0;
  for (final double w in poids) {
    total += w;
  }
  if (total <= 0) {
    a[p] = 255;
    return;
  }
  int somme = 0;
  int plusGrand = 0;
  for (int k = 0; k < 8; k++) {
    final int v = (poids[k] / total * 255).floor();
    if (k < 4) {
      a[p + k] = v;
    } else {
      b[p + k - 4] = v;
    }
    somme += v;
    if (poids[k] > poids[plusGrand]) plusGrand = k;
  }
  // L'arrondi va au terrain dominant : la somme reste 255.
  if (plusGrand < 4) {
    a[p + plusGrand] += 255 - somme;
  } else {
    b[p + plusGrand - 4] += 255 - somme;
  }
}
