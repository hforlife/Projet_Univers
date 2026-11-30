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
  static ElementToile avecId(ElementToile e, String id) {
    final Map<String, Object?> brut = <String, Object?>{...e.brut}
      ..remove('id');
    return switch (e) {
      ElementTexte() => ElementTexte(
        id: id,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        texte: e.texte,
        couleur: e.couleur,
        brut: brut,
        invalides: e.invalides,
      ),
      ElementFichier() => ElementFichier(
        id: id,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        fichier: e.fichier,
        sousChemin: e.sousChemin,
        entiteId: e.entiteId,
        couleur: e.couleur,
        brut: brut,
        invalides: e.invalides,
      ),
      ElementImage() => ElementImage(
        id: id,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        fichier: e.fichier,
        couleur: e.couleur,
        brut: brut,
        invalides: e.invalides,
      ),
      ElementLien() => ElementLien(
        id: id,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        url: e.url,
        couleur: e.couleur,
        brut: brut,
        invalides: e.invalides,
      ),
      ElementGroupe() => ElementGroupe(
        id: id,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        libelle: e.libelle,
        fond: e.fond,
        styleFond: e.styleFond,
        couleur: e.couleur,
        brut: brut,
        invalides: e.invalides,
      ),
      ElementInconnu() => ElementInconnu(
        id: id,
        x: e.x,
        y: e.y,
        largeur: e.largeur,
        hauteur: e.hauteur,
        codeType: e.codeType,
        couleur: e.couleur,
        brut: brut,
        invalides: e.invalides,
      ),
    };
  }
}
