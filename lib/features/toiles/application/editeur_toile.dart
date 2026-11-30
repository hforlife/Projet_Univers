import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/domain/commandes_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/quadtree.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Enregistre la toile sur le disque et la renvoie relue.
typedef EnregistreurToile = Future<Result<Toile>> Function(Toile toile);

/// État de la sauvegarde automatique.
enum EtatSauvegardeToile { aJour, enAttente, enCours, echec }

/// Ce que fait le geste en cours sur la toile.
enum GesteToile { aucun, glissement, redimensionnement, lasso }

/// Contrôleur de l'éditeur de toile (indépendant de l'affichage).
///
/// - chaque modification passe par une commande de l'[historique]
///   (annuler, rétablir) ;
/// - un glissement ou un redimensionnement en cours n'est qu'un APERÇU
///   (appliqué au dessin) : il devient UNE commande à la fin du geste ;
/// - sauvegarde automatique [delai] après la dernière modification.
class EditeurToile extends ChangeNotifier {
  new({
    required this._toile,
    required this.enregistrer,
    this.delai = const Duration(seconds: 2),
  });

  final EnregistreurToile enregistrer;
  final Duration delai;
  final HistoriqueToile historique = HistoriqueToile();

  Toile _toile;
  Toile get toile => _toile;

  Set<String> _selection = <String>{};
  Set<String> get selection => _selection;

  bool _grille = false;

  /// Grille magnétique : positions et tailles arrondies au pas de 20.
  bool get grille => _grille;
  set grille(bool v) {
    _grille = v;
    notifyListeners();
  }

  // --- Index spatial (reconstruit quand la toile change) ---------------
  Quadtree<String>? _index;
  Toile? _indexDe;

  Quadtree<String> get index {
    if (_index == null || !identical(_indexDe, _toile)) {
      _index = Quadtree<String>(<(String, Rect)>[
        for (final ElementToile e in _toile.elements)
          (e.id, GeometrieToile.rect(e)),
      ]);
      _indexDe = _toile;
    }
    return _index!;
  }

  Map<String, ElementToile>? _parId;
  Toile? _parIdDe;

  ElementToile? element(String id) {
    if (_parId == null || !identical(_parIdDe, _toile)) {
      _parId = <String, ElementToile>{
        for (final ElementToile e in _toile.elements) e.id: e,
      };
      _parIdDe = _toile;
    }
    return _parId![id];
  }

  // --- Sélection -------------------------------------------------------

  /// Élément sous le point [monde] : une carte de préférence (au-dessus),
  /// sinon un groupe.
  String? elementSous(Offset monde) {
    final List<String> ids = index.sous(monde);
    for (final String id in ids) {
      if (element(id) is! ElementGroupe) return id;
    }
    return ids.isEmpty ? null : ids.first;
  }

  void selectionner(String id, {bool basculer = false}) {
    _selection = basculer
        ? (Set<String>.of(_selection)..toggle(id))
        : <String>{id};
    notifyListeners();
  }

  void toutSelectionner() {
    _selection = <String>{for (final ElementToile e in _toile.elements) e.id};
    notifyListeners();
  }

  void deselectionner() {
    if (_selection.isEmpty) return;
    _selection = <String>{};
    notifyListeners();
  }

  List<ElementToile> get elementsSelectionnes => <ElementToile>[
    for (final ElementToile e in _toile.elements)
      if (_selection.contains(e.id)) e,
  ];

  // --- Gestes en cours (aperçu) ----------------------------------------
  GesteToile _geste = GesteToile.aucun;
  GesteToile get geste => _geste;

  Set<String> _glisses = <String>{};
  Offset _delta = Offset.zero;
  ElementToile? _redim;
  Offset? _lassoDebut;
  Rect? _lasso;

  /// Rectangle du lasso en cours (monde), ou `null`.
  Rect? get lasso => _lasso;

  /// Ids des éléments qui bougent pendant le geste en cours.
  Set<String> get enMouvement => switch (_geste) {
    GesteToile.glissement => _glisses,
    GesteToile.redimensionnement => <String>{?_redim?.id},
    _ => const <String>{},
  };

  /// Rectangle à DESSINER pour [e] (aperçu du geste en cours compris).
  Rect rectAffiche(ElementToile e) {
    if (_geste == GesteToile.glissement && _glisses.contains(e.id)) {
      return GeometrieToile.rect(e).shift(_deltaAffiche);
    }
    final ElementToile? r = _redim;
    if (_geste == GesteToile.redimensionnement && r != null && r.id == e.id) {
      return GeometrieToile.rect(r);
    }
    return GeometrieToile.rect(e);
  }

  /// Déplacement affiché des éléments en cours de glissement.
  Offset get deltaGlissement =>
      _geste == GesteToile.glissement ? _deltaAffiche : Offset.zero;

  Offset get _deltaAffiche => _grille
      ? Offset(
          GeometrieToile.arrondir(_delta.dx, grille: true).toDouble(),
          GeometrieToile.arrondir(_delta.dy, grille: true).toDouble(),
        )
      : _delta;

  /// Commence à faire glisser la sélection (les éléments contenus dans
  /// un groupe déplacé suivent leur groupe).
  void commencerGlissement() {
    final Set<String> ids = <String>{..._selection};
    for (final ElementToile e in elementsSelectionnes) {
      if (e is ElementGroupe) {
        ids.addAll(
          GeometrieToile.contenus(
            e,
            _toile.elements,
          ).map((ElementToile x) => x.id),
        );
      }
    }
    _glisses = ids;
    _delta = Offset.zero;
    _geste = GesteToile.glissement;
    notifyListeners();
  }

  /// [delta] : déplacement total depuis le début du geste (monde).
  void glisser(Offset delta) {
    _delta = delta;
    notifyListeners();
  }

  void finirGlissement() {
    final Offset d = _deltaAffiche;
    _geste = GesteToile.aucun;
    if (d != Offset.zero && _glisses.isNotEmpty) {
      final List<ElementToile> avant = <ElementToile>[
        for (final ElementToile e in _toile.elements)
          if (_glisses.contains(e.id)) e,
      ];
      _executer(
        ModifierElements(
          avant: avant,
          apres: GeometrieToile.deplacer(avant, d),
        ),
      );
    } else {
      notifyListeners();
    }
    _glisses = <String>{};
    _delta = Offset.zero;
  }

  void commencerRedimensionnement(String id) {
    _redim = element(id);
    if (_redim == null) return;
    _geste = GesteToile.redimensionnement;
    notifyListeners();
  }

  /// [coin] : nouvelle position du coin bas-droit (monde).
  void redimensionner(Offset coin) {
    final ElementToile? e = element(_redim?.id ?? '');
    if (e == null) return;
    _redim = GeometrieToile.redimensionner(e, coin, grille: _grille);
    notifyListeners();
  }

  void finirRedimensionnement() {
    final ElementToile? r = _redim;
    _geste = GesteToile.aucun;
    _redim = null;
    final ElementToile? avant = r == null ? null : element(r.id);
    if (r != null &&
        avant != null &&
        GeometrieToile.rect(r) != GeometrieToile.rect(avant)) {
      _executer(
        ModifierElements(
          avant: <ElementToile>[avant],
          apres: <ElementToile>[r],
        ),
      );
    } else {
      notifyListeners();
    }
  }

  void commencerLasso(Offset monde) {
    _lassoDebut = monde;
    _lasso = Rect.fromPoints(monde, monde);
    _geste = GesteToile.lasso;
    notifyListeners();
  }

  void etendreLasso(Offset monde) {
    final Offset? d = _lassoDebut;
    if (d == null) return;
    _lasso = Rect.fromPoints(d, monde);
    notifyListeners();
  }

  /// Sélectionne les éléments ENTIÈREMENT dans le lasso.
  void finirLasso({bool ajouter = false}) {
    final Rect? l = _lasso;
    _geste = GesteToile.aucun;
    _lasso = null;
    _lassoDebut = null;
    if (l != null) {
      final Set<String> pris = <String>{
        for (final String id in index.chercher(l))
          if (element(id) case final ElementToile e
              when l.contains(GeometrieToile.rect(e).topLeft) &&
                  l.contains(GeometrieToile.rect(e).bottomRight))
            id,
      };
      _selection = ajouter ? <String>{..._selection, ...pris} : pris;
    }
    notifyListeners();
  }

  // --- Commandes ------------------------------------------------------

  void aligner(Alignement a) {
    final List<ElementToile> avant = elementsSelectionnes;
    if (avant.length < 2) return;
    _executer(
      ModifierElements(avant: avant, apres: GeometrieToile.aligner(avant, a)),
    );
  }

  /// Déplace la sélection (flèches du clavier).
  void decaler(Offset delta) {
    final List<ElementToile> avant = elementsSelectionnes;
    if (avant.isEmpty) return;
    _executer(
      ModifierElements(
        avant: avant,
        apres: GeometrieToile.deplacer(avant, delta),
      ),
    );
  }

  void supprimerSelection() {
    if (_selection.isEmpty) return;
    _executer(SupprimerContenu.depuis(_toile, _selection));
    _selection = <String>{};
    notifyListeners();
  }

  /// Copie décalée de la sélection (et de ses flèches internes).
  void dupliquer() {
    final List<ElementToile> sel = elementsSelectionnes;
    if (sel.isEmpty) return;
    final (List<ElementToile> e, List<ConnexionToile> c) =
        GeometrieToile.copier(sel, _toile.connexions, const Offset(40, 40));
    _executer(AjouterContenu(elements: e, connexions: c));
    _selection = <String>{for (final ElementToile x in e) x.id};
    notifyListeners();
  }

  /// La sélection en fragment JSON Canvas (pour le presse-papiers) :
  /// `{"nodes": [...], "edges": [...]}`.
  String? copier() {
    final List<ElementToile> sel = elementsSelectionnes;
    if (sel.isEmpty) return null;
    final Set<String> ids = _selection;
    return jsonEncode(
      SerialiseurToile.versJson(
        Toile(
          elements: sel,
          connexions: <ConnexionToile>[
            for (final ConnexionToile c in _toile.connexions)
              if (ids.contains(c.de) && ids.contains(c.vers)) c,
          ],
        ),
      ),
    );
  }

  /// Colle [texte] centré sur [centre] (monde) : un fragment JSON Canvas
  /// redevient des cartes (nouveaux ids) ; tout autre texte devient une
  /// carte texte. Renvoie le nombre d'éléments ajoutés.
  int coller(String texte, Offset centre) {
    final String t = texte.trim();
    if (t.isEmpty) return 0;
    Toile? fragment;
    if (t.startsWith('{')) {
      fragment = SerialiseurToile.lire(
        t,
        chemin: 'presse-papiers',
      ).valeurOuNull;
    }
    if (fragment == null || fragment.elements.isEmpty) {
      ajouterTexte(centre, texte: t);
      return 1;
    }
    final Rect b = GeometrieToile.bornes(fragment.elements)!;
    final (
      List<ElementToile> e,
      List<ConnexionToile> c,
    ) = GeometrieToile.copier(
      fragment.elements,
      fragment.connexions,
      centre - b.center,
    );
    _executer(AjouterContenu(elements: e, connexions: c));
    _selection = <String>{for (final ElementToile x in e) x.id};
    notifyListeners();
    return e.length;
  }

  /// Nouvelle carte texte centrée sur [centre] ; renvoie son id.
  String ajouterTexte(Offset centre, {String texte = ''}) {
    const int l = 260;
    const int h = 120;
    final ElementTexte e = ElementTexte(
      id: GeometrieToile.nouvelId(),
      x: GeometrieToile.arrondir(centre.dx - l / 2, grille: _grille),
      y: GeometrieToile.arrondir(centre.dy - h / 2, grille: _grille),
      largeur: l,
      hauteur: h,
      texte: texte,
    );
    _executer(AjouterContenu(elements: <ElementToile>[e]));
    _selection = <String>{e.id};
    notifyListeners();
    return e.id;
  }

  void annuler() {
    if (!historique.peutAnnuler) return;
    _changer(historique.annuler(_toile));
  }

  void retablir() {
    if (!historique.peutRetablir) return;
    _changer(historique.retablir(_toile));
  }

  void _executer(CommandeToile c) => _changer(historique.executer(_toile, c));

  void _changer(Toile t) {
    _toile = t;
    // La sélection ne garde que des éléments existants.
    _selection = <String>{
      for (final String id in _selection)
        if (element(id) != null) id,
    };
    _modifiee = true;
    _planifier();
    notifyListeners();
  }

  /// Remplace la toile (relue après une modification hors de l'appli).
  /// Sans effet si des modifications attendent d'être enregistrées.
  bool remplacer(Toile t) {
    if (_modifiee) return false;
    _toile = t;
    historique.vider();
    _selection = <String>{
      for (final String id in _selection)
        if (element(id) != null) id,
    };
    notifyListeners();
    return true;
  }

  // --- Sauvegarde automatique ------------------------------------------
  bool _modifiee = false;
  bool get modifiee => _modifiee;
  Timer? _minuteur;
  bool _ferme = false;

  EtatSauvegardeToile _etat = EtatSauvegardeToile.aJour;
  EtatSauvegardeToile get etatSauvegarde => _etat;
  Failure? _echec;
  Failure? get echec => _echec;

  void _planifier() {
    _minuteur?.cancel();
    _etat = EtatSauvegardeToile.enAttente;
    _minuteur = Timer(delai, () => unawaited(enregistrerMaintenant()));
  }

  Future<void> enregistrerMaintenant() async {
    _minuteur?.cancel();
    if (!_modifiee) return;
    final Toile envoyee = _toile;
    _etat = EtatSauvegardeToile.enCours;
    if (!_ferme) notifyListeners();
    final Result<Toile> r = await enregistrer(envoyee);
    switch (r) {
      case Succes<Toile>(:final Toile valeur):
        _echec = null;
        if (identical(envoyee, _toile)) {
          // Version écrite = nouvelle référence (les ids sont les mêmes).
          _toile = valeur;
          _modifiee = false;
          _etat = EtatSauvegardeToile.aJour;
        } else {
          // Des changements pendant l'écriture : on réessaiera.
          _planifier();
        }
      case Echec<Toile>(:final Failure failure):
        _echec = failure;
        _etat = EtatSauvegardeToile.echec;
    }
    if (!_ferme) notifyListeners();
  }

  @override
  void dispose() {
    _ferme = true;
    _minuteur?.cancel();
    // Modifications en attente : écrites avant de partir.
    if (_modifiee) unawaited(enregistrerMaintenant());
    super.dispose();
  }
}

extension on Set<String> {
  void toggle(String v) {
    if (!remove(v)) add(v);
  }
}
