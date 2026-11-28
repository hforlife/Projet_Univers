import 'dart:math' as math;
import 'dart:typed_data';

/// Réglages de la simulation (valeurs par défaut proches de d3-force).
class ParametresSimulation {
  const new({
    this.repulsion = -40,
    this.longueurRessort = 40,
    this.gravite = 0.04,
    this.amortissement = 0.4,
    this.theta = 0.9,
    this.alphaMin = 0.001,
    this.pasJusquAuRepos = 300,
  });

  /// Force entre deux nœuds (négative : ils se repoussent).
  final double repulsion;

  /// Longueur au repos d'une arête.
  final double longueurRessort;

  /// Attraction vers le centre (évite que les composantes s'éloignent).
  final double gravite;

  /// Part de la vitesse perdue à chaque pas (0 : aucune, 1 : tout).
  final double amortissement;

  /// Précision de Barnes-Hut : plus grand = plus rapide, moins précis.
  final double theta;

  /// En dessous, la simulation est au repos.
  final double alphaMin;

  /// Nombre de pas pour refroidir de 1 à [alphaMin].
  final int pasJusquAuRepos;
}

/// Simulation de forces d'un graphe : répulsion entre tous les nœuds
/// (Barnes-Hut, O(n log n)), ressorts le long des arêtes, gravité vers le
/// centre, amortissement. Le « refroidissement » (alpha) fait converger
/// la disposition puis arrête les calculs.
///
/// Données en tableaux typés (pas d'objet par nœud) : le calcul tient dans
/// le cache et se transfère sans copie entre isolates.
class SimulationForces {
  new({
    required this.n,
    required this._aretes,
    Float64List? positionsInitiales,
    this.parametres = const ParametresSimulation(),
  }) : positions =
           positionsInitiales != null && positionsInitiales.length == 2 * n
           ? Float64List.fromList(positionsInitiales)
           : _phyllotaxie(n),
       vitesses = Float64List(2 * n),
       _fixes = Float64List(2 * n)..fillRange(0, 2 * n, double.nan),
       _alphaDecroissance =
           1 -
           math
               .pow(parametres.alphaMin, 1 / parametres.pasJusquAuRepos)
               .toDouble(),
       _nombreAretes = Int32List(n) {
    for (int k = 0; k < _aretes.length; k++) {
      _nombreAretes[_aretes[k]]++;
    }
    _arbre = _Quadtree(n);
  }

  /// Nombre de nœuds.
  final int n;

  /// Paires (source, cible) à plat : `[s0, c0, s1, c1, …]`.
  final Int32List _aretes;
  final ParametresSimulation parametres;

  /// `[x0, y0, x1, y1, …]`.
  final Float64List positions;
  final Float64List vitesses;

  /// Position imposée (NaN : libre).
  final Float64List _fixes;
  final Int32List _nombreAretes;
  final double _alphaDecroissance;
  late final _Quadtree _arbre;

  double alpha = 1;
  double alphaCible = 0;

  bool get active => alpha >= parametres.alphaMin || alphaCible > 0;

  /// Disposition de départ en spirale (phyllotaxie) : déterministe, sans
  /// superposition, comme d3.
  static Float64List _phyllotaxie(int n) {
    final Float64List p = Float64List(2 * n);
    final double angle = math.pi * (3 - math.sqrt(5));
    for (int i = 0; i < n; i++) {
      final double r = 10 * math.sqrt(0.5 + i);
      p[2 * i] = r * math.cos(i * angle);
      p[2 * i + 1] = r * math.sin(i * angle);
    }
    return p;
  }

  /// Relance la simulation (données changées, nœud déplacé).
  void rechauffer([double valeur = 0.3]) {
    if (alpha < valeur) alpha = valeur;
  }

  void fixer(int i, double x, double y) {
    _fixes[2 * i] = x;
    _fixes[2 * i + 1] = y;
  }

  void liberer(int i) {
    _fixes[2 * i] = double.nan;
    _fixes[2 * i + 1] = double.nan;
  }

  /// Un pas de simulation.
  void pas() {
    alpha += (alphaCible - alpha) * _alphaDecroissance;
    _ressorts();
    _repulsion();
    _gravite();
    final double garde = 1 - parametres.amortissement;
    for (int i = 0; i < n; i++) {
      final int x = 2 * i;
      final int y = x + 1;
      if (!_fixes[x].isNaN) {
        positions[x] = _fixes[x];
        positions[y] = _fixes[y];
        vitesses[x] = 0;
        vitesses[y] = 0;
        continue;
      }
      vitesses[x] *= garde;
      vitesses[y] *= garde;
      positions[x] += vitesses[x];
      positions[y] += vitesses[y];
    }
  }

  /// Fait [nombre] pas, ou moins si la simulation se met au repos.
  void avancer(int nombre) {
    for (int k = 0; k < nombre && active; k++) {
      pas();
    }
  }

  /// Copie des positions en simple précision (envoi à l'interface).
  Float32List positionsF32() => Float32List.fromList(positions);

  void _ressorts() {
    final double longueur = parametres.longueurRessort;
    for (int k = 0; k < _aretes.length; k += 2) {
      final int s = _aretes[k];
      final int c = _aretes[k + 1];
      double dx =
          positions[2 * c] +
          vitesses[2 * c] -
          positions[2 * s] -
          vitesses[2 * s];
      double dy =
          positions[2 * c + 1] +
          vitesses[2 * c + 1] -
          positions[2 * s + 1] -
          vitesses[2 * s + 1];
      if (dx == 0 && dy == 0) {
        dx = _gigue(k);
        dy = _gigue(k + 1);
      }
      double l = math.sqrt(dx * dx + dy * dy);
      final int ns = _nombreAretes[s];
      final int nc = _nombreAretes[c];
      // Un nœud très connecté est moins tiré par chacun de ses liens.
      final double force = 1 / math.min(ns, nc);
      l = (l - longueur) / l * alpha * force;
      dx *= l;
      dy *= l;
      final double b = ns / (ns + nc);
      vitesses[2 * c] -= dx * b;
      vitesses[2 * c + 1] -= dy * b;
      vitesses[2 * s] += dx * (1 - b);
      vitesses[2 * s + 1] += dy * (1 - b);
    }
  }

  void _repulsion() {
    _arbre.construire(positions, n);
    final double theta2 = parametres.theta * parametres.theta;
    final double force = parametres.repulsion * alpha;
    for (int i = 0; i < n; i++) {
      final (double fx, double fy) = _arbre.force(
        i,
        positions[2 * i],
        positions[2 * i + 1],
        theta2,
      );
      vitesses[2 * i] += fx * force;
      vitesses[2 * i + 1] += fy * force;
    }
  }

  void _gravite() {
    final double g = parametres.gravite * alpha;
    for (int i = 0; i < 2 * n; i++) {
      vitesses[i] -= positions[i] * g;
    }
  }

  /// Petit décalage déterministe pour séparer deux points confondus.
  static double _gigue(int graine) =>
      ((graine * 9301 + 49297) % 233280) / 233280e6 - 0.5e-6;
}

/// Quadtree de Barnes-Hut, stocké dans des tableaux (réutilisés d'un pas à
/// l'autre : aucune allocation par pas une fois la taille atteinte).
class _Quadtree {
  new(int n) {
    _reserver(4 * n + 4);
  }

  static const int _profondeurMax = 40;

  late Float64List _x0;
  late Float64List _y0;
  late Float64List _taille;
  late Float64List _masse;
  late Float64List _mx;
  late Float64List _my;

  /// Premier enfant (4 consécutifs), -1 pour une feuille.
  late Int32List _enfant;

  /// Point d'une feuille, -1 si vide ; -2 pour une feuille « pleine »
  /// (points confondus au-delà de la profondeur maximale).
  late Int32List _point;
  int _nombre = 0;
  final List<int> _pile = <int>[];

  void _reserver(int capacite) {
    _x0 = Float64List(capacite);
    _y0 = Float64List(capacite);
    _taille = Float64List(capacite);
    _masse = Float64List(capacite);
    _mx = Float64List(capacite);
    _my = Float64List(capacite);
    _enfant = Int32List(capacite);
    _point = Int32List(capacite);
  }

  void _agrandir() {
    final int nouvelle = _x0.length * 2;
    Float64List f(Float64List a) => Float64List(nouvelle)..setAll(0, a);
    Int32List e(Int32List a) => Int32List(nouvelle)..setAll(0, a);
    _x0 = f(_x0);
    _y0 = f(_y0);
    _taille = f(_taille);
    _masse = f(_masse);
    _mx = f(_mx);
    _my = f(_my);
    _enfant = e(_enfant);
    _point = e(_point);
  }

  int _nouvelleCellule(double x0, double y0, double taille) {
    if (_nombre >= _x0.length) _agrandir();
    final int c = _nombre++;
    _x0[c] = x0;
    _y0[c] = y0;
    _taille[c] = taille;
    _masse[c] = 0;
    _mx[c] = 0;
    _my[c] = 0;
    _enfant[c] = -1;
    _point[c] = -1;
    return c;
  }

  late Float64List _p;

  void construire(Float64List positions, int n) {
    _p = positions;
    _nombre = 0;
    if (n == 0) return;
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;
    for (int i = 0; i < n; i++) {
      final double x = positions[2 * i];
      final double y = positions[2 * i + 1];
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    final double taille = math.max(maxX - minX, maxY - minY) + 1;
    _nouvelleCellule(minX, minY, taille);
    for (int i = 0; i < n; i++) {
      _inserer(i, positions[2 * i], positions[2 * i + 1]);
    }
  }

  int _quadrant(int c, double x, double y) {
    final double demi = _taille[c] / 2;
    final int qx = x >= _x0[c] + demi ? 1 : 0;
    final int qy = y >= _y0[c] + demi ? 1 : 0;
    return qx + 2 * qy;
  }

  void _diviser(int c) {
    final double demi = _taille[c] / 2;
    final int premier = _nouvelleCellule(_x0[c], _y0[c], demi);
    _nouvelleCellule(_x0[c] + demi, _y0[c], demi);
    _nouvelleCellule(_x0[c], _y0[c] + demi, demi);
    _nouvelleCellule(_x0[c] + demi, _y0[c] + demi, demi);
    _enfant[c] = premier;
  }

  void _inserer(int i, double x, double y) {
    int c = 0;
    int profondeur = 0;
    while (true) {
      _masse[c] += 1;
      _mx[c] += x;
      _my[c] += y;
      if (_enfant[c] < 0) {
        final int p = _point[c];
        if (p == -1) {
          _point[c] = i;
          return;
        }
        if (p == -2 || profondeur >= _profondeurMax) {
          // Points confondus : la feuille garde leur masse totale.
          _point[c] = -2;
          return;
        }
        // Feuille occupée : on la divise et on y redescend l'ancien point.
        _diviser(c);
        _point[c] = -1;
        final double px = _p[2 * p];
        final double py = _p[2 * p + 1];
        final int cp = _enfant[c] + _quadrant(c, px, py);
        _masse[cp] += 1;
        _mx[cp] += px;
        _my[cp] += py;
        _point[cp] = p;
      }
      c = _enfant[c] + _quadrant(c, x, y);
      profondeur++;
    }
  }

  /// Somme des (dx, dy) / d² des cellules « assez lointaines » vues depuis
  /// le nœud [i] en ([x], [y]), pondérées par leur masse.
  (double, double) force(int i, double x, double y, double theta2) {
    double fx = 0;
    double fy = 0;
    _pile
      ..clear()
      ..add(0);
    while (_pile.isNotEmpty) {
      final int c = _pile.removeLast();
      final double m = _masse[c];
      if (m == 0) continue;
      final bool feuille = _enfant[c] < 0;
      if (feuille && _point[c] == i) continue;
      double dx = _mx[c] / m - x;
      double dy = _my[c] / m - y;
      double d2 = dx * dx + dy * dy;
      final double t = _taille[c];
      if (feuille || t * t / d2 < theta2) {
        if (d2 < 1) {
          // Distance minimale : évite des forces infinies.
          if (d2 == 0) {
            dx = 1e-3;
            dy = 1e-3;
          }
          d2 = 1;
        }
        // Une feuille « pleine » contient peut-être i : on retire sa part.
        final double masse = feuille && _point[c] == -2 && d2 <= 1 ? m - 1 : m;
        fx += dx * masse / d2;
        fy += dy * masse / d2;
      } else {
        final int e = _enfant[c];
        _pile
          ..add(e)
          ..add(e + 1)
          ..add(e + 2)
          ..add(e + 3);
      }
    }
    return (fx, fy);
  }
}
