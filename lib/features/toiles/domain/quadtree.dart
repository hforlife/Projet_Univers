import 'dart:ui';

/// Index spatial (arbre quaternaire) d'éléments rectangulaires : trouve
/// vite ceux qui touchent une zone (éléments visibles, clic, lasso).
///
/// Construit en une fois à partir d'une liste ; reconstruit quand la toile
/// change (rapide : 1 000 éléments en moins d'une milliseconde).
class Quadtree<T> {
  /// [elements] : (valeur, rectangle). L'ordre est conservé dans les
  /// résultats des requêtes (ordre de dessin).
  new(
    Iterable<(T, Rect)> elements, {
    this.capacite = 12,
    this.profondeurMax = 10,
  }) {
    final List<_Entree<T>> liste = <_Entree<T>>[
      for (final (int i, (T v, Rect r)) in elements.indexed)
        _Entree<T>(v, r, i),
    ];
    _nombre = liste.length;
    if (liste.isEmpty) {
      _racine = _Noeud<T>(Rect.zero);
      return;
    }
    Rect bornes = liste.first.rect;
    for (final _Entree<T> e in liste) {
      bornes = bornes.expandToInclude(e.rect);
    }
    _racine = _Noeud<T>(bornes.inflate(1));
    for (final _Entree<T> e in liste) {
      _racine.inserer(e, capacite, profondeurMax, 0);
    }
  }

  final int capacite;
  final int profondeurMax;
  late final _Noeud<T> _racine;
  late final int _nombre;

  int get length => _nombre;

  /// Valeurs dont le rectangle touche [zone], dans l'ordre d'origine.
  List<T> chercher(Rect zone) {
    final List<_Entree<T>> trouves = <_Entree<T>>[];
    _racine.chercher(zone, trouves);
    trouves.sort((_Entree<T> a, _Entree<T> b) => a.ordre.compareTo(b.ordre));
    return <T>[for (final _Entree<T> e in trouves) e.valeur];
  }

  /// Valeurs dont le rectangle contient [point], de la dernière dessinée
  /// (au-dessus) à la première.
  List<T> sous(Offset point) =>
      chercher(Rect.fromCenter(center: point, width: 0.01, height: 0.01))
          .reversed
          .toList();
}

class _Entree<T> {
  new(this.valeur, this.rect, this.ordre);

  final T valeur;
  final Rect rect;
  final int ordre;
}

class _Noeud<T> {
  new(this.bornes);

  final Rect bornes;
  final List<_Entree<T>> entrees = <_Entree<T>>[];
  List<_Noeud<T>>? enfants;

  void inserer(_Entree<T> e, int capacite, int profondeurMax, int profondeur) {
    final List<_Noeud<T>>? fils = enfants;
    if (fils != null) {
      for (final _Noeud<T> f in fils) {
        if (_contient(f.bornes, e.rect)) {
          f.inserer(e, capacite, profondeurMax, profondeur + 1);
          return;
        }
      }
      // Chevauche plusieurs quadrants : reste ici.
      entrees.add(e);
      return;
    }
    entrees.add(e);
    if (entrees.length > capacite && profondeur < profondeurMax) {
      _diviser(capacite, profondeurMax, profondeur);
    }
  }

  void _diviser(int capacite, int profondeurMax, int profondeur) {
    final Offset c = bornes.center;
    enfants = <_Noeud<T>>[
      _Noeud<T>(Rect.fromLTRB(bornes.left, bornes.top, c.dx, c.dy)),
      _Noeud<T>(Rect.fromLTRB(c.dx, bornes.top, bornes.right, c.dy)),
      _Noeud<T>(Rect.fromLTRB(bornes.left, c.dy, c.dx, bornes.bottom)),
      _Noeud<T>(Rect.fromLTRB(c.dx, c.dy, bornes.right, bornes.bottom)),
    ];
    final List<_Entree<T>> anciennes = <_Entree<T>>[...entrees];
    entrees.clear();
    for (final _Entree<T> e in anciennes) {
      inserer(e, capacite, profondeurMax, profondeur);
    }
  }

  static bool _contient(Rect a, Rect b) =>
      b.left >= a.left &&
      b.top >= a.top &&
      b.right <= a.right &&
      b.bottom <= a.bottom;

  void chercher(Rect zone, List<_Entree<T>> trouves) {
    // Chaque entrée est dans les bornes de son nœud : hors de la zone,
    // tout le sous-arbre l'est aussi.
    if (!_touche(bornes, zone)) return;
    for (final _Entree<T> e in entrees) {
      if (_touche(e.rect, zone)) trouves.add(e);
    }
    final List<_Noeud<T>>? fils = enfants;
    if (fils != null) {
      for (final _Noeud<T> f in fils) {
        f.chercher(zone, trouves);
      }
    }
  }

  static bool _touche(Rect a, Rect b) =>
      a.left <= b.right &&
      b.left <= a.right &&
      a.top <= b.bottom &&
      b.top <= a.bottom;
}
