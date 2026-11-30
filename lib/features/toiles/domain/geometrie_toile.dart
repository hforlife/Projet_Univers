import 'dart:math' as math;
import 'dart:ui';

import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';

/// Façons d'aligner une sélection.
enum Alignement { gauche, centreHorizontal, droite, haut, milieu, bas }

/// Calculs géométriques sur les éléments d'une toile.
abstract final class GeometrieToile {
  /// Pas de la grille magnétique (pixels du monde).
  static const double pasGrille = 20;

  /// Taille minimale d'un élément redimensionné.
  static const double largeurMin = 60;
  static const double hauteurMin = 40;

  /// Hauteur d'une carte de fiche ajustée à son contenu : en-tête, titre
  /// et [champs] lignes, plus l'image s'il y en a une.
  static int hauteurCarteFiche({required int champs, bool image = false}) =>
      14 + 22 + 32 + champs * 21 + 18 + (image ? 150 : 0);

  static Rect rect(ElementToile e) => Rect.fromLTWH(
    e.x.toDouble(),
    e.y.toDouble(),
    e.largeur.toDouble(),
    e.hauteur.toDouble(),
  );

  /// Rectangle englobant, ou `null` si [elements] est vide.
  static Rect? bornes(Iterable<ElementToile> elements) {
    Rect? r;
    for (final ElementToile e in elements) {
      r = r == null ? rect(e) : r.expandToInclude(rect(e));
    }
    return r;
  }

  /// Arrondi à l'entier (JSON Canvas : coordonnées entières) et, si
  /// [grille], au pas de la grille.
  static int arrondir(double v, {bool grille = false}) =>
      grille ? ((v / pasGrille).round() * pasGrille).round() : v.round();

  /// Éléments déplacés de [delta].
  static List<ElementToile> deplacer(
    Iterable<ElementToile> elements,
    Offset delta, {
    bool grille = false,
  }) => <ElementToile>[
    for (final ElementToile e in elements)
      e.avecGeometrie(
        x: arrondir(e.x + delta.dx, grille: grille),
        y: arrondir(e.y + delta.dy, grille: grille),
      ),
  ];

  /// Élément redimensionné pour que son coin bas-droit soit en [coin].
  static ElementToile redimensionner(
    ElementToile e,
    Offset coin, {
    bool grille = false,
  }) => e.avecGeometrie(
    largeur: math
        .max(largeurMin, arrondir(coin.dx - e.x, grille: grille).toDouble())
        .round(),
    hauteur: math
        .max(hauteurMin, arrondir(coin.dy - e.y, grille: grille).toDouble())
        .round(),
  );

  /// Aligne les éléments sur le bord (ou le centre) de leur ensemble.
  static List<ElementToile> aligner(List<ElementToile> elements, Alignement a) {
    final Rect? b = bornes(elements);
    if (b == null || elements.length < 2) return elements;
    return <ElementToile>[
      for (final ElementToile e in elements)
        switch (a) {
          Alignement.gauche => e.avecGeometrie(x: b.left.round()),
          Alignement.droite => e.avecGeometrie(
            x: (b.right - e.largeur).round(),
          ),
          Alignement.centreHorizontal => e.avecGeometrie(
            x: (b.center.dx - e.largeur / 2).round(),
          ),
          Alignement.haut => e.avecGeometrie(y: b.top.round()),
          Alignement.bas => e.avecGeometrie(y: (b.bottom - e.hauteur).round()),
          Alignement.milieu => e.avecGeometrie(
            y: (b.center.dy - e.hauteur / 2).round(),
          ),
        },
    ];
  }

  /// Éléments contenus dans le groupe [g] (entièrement à l'intérieur).
  static Iterable<ElementToile> contenus(
    ElementGroupe g,
    Iterable<ElementToile> elements,
  ) {
    final Rect r = rect(g);
    return elements.where(
      (ElementToile e) =>
          e.id != g.id &&
          r.contains(rect(e).topLeft) &&
          r.contains(rect(e).bottomRight),
    );
  }

  static final math.Random _hasard = math.Random();

  /// Identifiant de nœud à la manière d'Obsidian : 16 chiffres hexa.
  static String nouvelId() => <String>[
    for (int i = 0; i < 16; i++) _hasard.nextInt(16).toRadixString(16),
  ].join();

  /// Copie d'éléments (et des flèches qui les relient entre eux) avec de
  /// nouveaux identifiants, décalée de [decalage].
  static (List<ElementToile>, List<ConnexionToile>) copier(
    List<ElementToile> elements,
    List<ConnexionToile> connexions,
    Offset decalage,
  ) {
    final Map<String, String> ids = <String, String>{
      for (final ElementToile e in elements) e.id: nouvelId(),
    };
    final List<ElementToile> copies = <ElementToile>[
      for (final ElementToile e in elements)
        avecId(e, ids[e.id]!).avecGeometrie(
          x: (e.x + decalage.dx).round(),
          y: (e.y + decalage.dy).round(),
        ),
    ];
    final List<ConnexionToile> fleches = <ConnexionToile>[
      for (final ConnexionToile c in connexions)
        if (ids.containsKey(c.de) && ids.containsKey(c.vers))
          ConnexionToile(
            id: nouvelId(),
            de: ids[c.de]!,
            vers: ids[c.vers]!,
            coteDe: c.coteDe,
            coteVers: c.coteVers,
            extremiteDe: c.extremiteDe,
            extremiteVers: c.extremiteVers,
            couleur: c.couleur,
            libelle: c.libelle,
            relation: c.relation,
            brut: <String, Object?>{...c.brut}..remove('id'),
          ),
    ];
    return (copies, fleches);
  }

  /// Même élément, autre identifiant (champs inconnus conservés).
  static ElementToile avecId(ElementToile e, String id) => _refaire(
    e,
    id: id,
    brut: <String, Object?>{...e.brut}..remove(ClesCanvas.id),
  );

  /// Même élément, marqué « ajouté à la main » (toile générée).
  static ElementToile marquerManuel(ElementToile e) =>
      _refaire(e, brut: <String, Object?>{...e.brut, 'univers_manuel': true});

  /// Même flèche, marquée « ajoutée à la main ».
  static ConnexionToile marquerManuelle(ConnexionToile c) => ConnexionToile(
    id: c.id,
    de: c.de,
    vers: c.vers,
    coteDe: c.coteDe,
    coteVers: c.coteVers,
    extremiteDe: c.extremiteDe,
    extremiteVers: c.extremiteVers,
    couleur: c.couleur,
    libelle: c.libelle,
    relation: c.relation,
    trace: c.trace,
    brut: <String, Object?>{...c.brut, 'univers_manuel': true},
    invalides: c.invalides,
  );

  /// Même élément, autre couleur (`null` : sans couleur).
  static ElementToile avecCouleur(ElementToile e, CouleurToile? couleur) =>
      _refaire(e, couleur: couleur, couleurChangee: true);

  /// Groupe renommé (`null` ou vide : sans libellé).
  static ElementGroupe avecLibelle(ElementGroupe g, String? libelle) =>
      _refaire(
        g,
        libelle: (libelle == null || libelle.trim().isEmpty)
            ? null
            : libelle.trim(),
        libelleChange: true,
      ) as ElementGroupe;

  static ElementToile _refaire(
    ElementToile e, {
    String? id,
    Map<String, Object?>? brut,
    CouleurToile? couleur,
    bool couleurChangee = false,
    String? libelle,
    bool libelleChange = false,
  }) {
    final String i = id ?? e.id;
    final Map<String, Object?> b = brut ?? e.brut;
    final CouleurToile? c = couleurChangee ? couleur : e.couleur;
    final Set<String> inv = e.invalides.difference(<String>{
      if (couleurChangee) ClesCanvas.couleur,
      if (libelleChange) ClesCanvas.libelle,
    });
    return switch (e) {
      ElementTexte() => ElementTexte(
        id: i,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        texte: e.texte,
        couleur: c,
        brut: b,
        invalides: inv,
      ),
      ElementFichier() => ElementFichier(
        id: i,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        fichier: e.fichier,
        sousChemin: e.sousChemin,
        entiteId: e.entiteId,
        couleur: c,
        brut: b,
        invalides: inv,
      ),
      ElementImage() => ElementImage(
        id: i,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        fichier: e.fichier,
        couleur: c,
        brut: b,
        invalides: inv,
      ),
      ElementLien() => ElementLien(
        id: i,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        url: e.url,
        couleur: c,
        brut: b,
        invalides: inv,
      ),
      ElementGroupe() => ElementGroupe(
        id: i,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        libelle: libelleChange ? libelle : e.libelle,
        fond: e.fond,
        styleFond: e.styleFond,
        couleur: c,
        brut: b,
        invalides: inv,
      ),
      ElementInconnu() => ElementInconnu(
        id: i,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        codeType: e.codeType,
        couleur: c,
        brut: b,
        invalides: inv,
      ),
    };
  }
}
