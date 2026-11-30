import 'package:flutter/foundation.dart';

/// Clés du format JSON Canvas (https://jsoncanvas.org), et nos clés
/// propres, toujours préfixées `univers_`.
abstract final class ClesCanvas {
  static const String noeuds = 'nodes';
  static const String connexions = 'edges';
  static const String id = 'id';
  static const String type = 'type';
  static const String x = 'x';
  static const String y = 'y';
  static const String largeur = 'width';
  static const String hauteur = 'height';
  static const String couleur = 'color';
  static const String texte = 'text';
  static const String fichier = 'file';
  static const String sousChemin = 'subpath';
  static const String url = 'url';
  static const String libelle = 'label';
  static const String fond = 'background';
  static const String styleFond = 'backgroundStyle';
  static const String de = 'fromNode';
  static const String coteDe = 'fromSide';
  static const String extremiteDe = 'fromEnd';
  static const String vers = 'toNode';
  static const String coteVers = 'toSide';
  static const String extremiteVers = 'toEnd';

  /// Préfixe de nos champs propres (ignorés par Obsidian).
  static const String prefixeUnivers = 'univers_';

  /// ULID de la fiche visée par une carte-fichier.
  static const String entiteId = 'univers_entite_id';

  /// Code du type de relation représenté par une flèche.
  static const String relation = 'univers_relation';

  /// Tracé d'une flèche (`droit` ; absent : courbe, comme Obsidian).
  static const String trace = 'univers_trace';
}

/// Types de nœuds JSON Canvas.
enum TypeNoeud {
  texte(code: 'text'),
  fichier(code: 'file'),
  lien(code: 'link'),
  groupe(code: 'group');

  new({required this.code});

  final String code;

  static TypeNoeud? depuisCode(Object? code) {
    for (final TypeNoeud t in values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

/// Côté d'un nœud où s'accroche une flèche.
enum CoteToile {
  haut(code: 'top'),
  droite(code: 'right'),
  bas(code: 'bottom'),
  gauche(code: 'left');

  new({required this.code});

  final String code;

  static CoteToile? depuisCode(Object? code) {
    for (final CoteToile c in values) {
      if (c.code == code) return c;
    }
    return null;
  }
}

/// Forme d'une extrémité de flèche.
enum ExtremiteToile {
  aucune(code: 'none'),
  fleche(code: 'arrow');

  new({required this.code});

  final String code;

  static ExtremiteToile? depuisCode(Object? code) {
    for (final ExtremiteToile e in values) {
      if (e.code == code) return e;
    }
    return null;
  }
}

/// Tracé d'une flèche.
enum TraceFleche {
  courbe(code: 'courbe'),
  droit(code: 'droit');

  new({required this.code});

  final String code;

  static TraceFleche? depuisCode(Object? code) {
    for (final TraceFleche t in values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

/// Rendu de l'image de fond d'un groupe.
enum StyleFondGroupe {
  couvrir(code: 'cover'),
  ratio(code: 'ratio'),
  repeter(code: 'repeat');

  new({required this.code});

  final String code;

  static StyleFondGroupe? depuisCode(Object? code) {
    for (final StyleFondGroupe s in values) {
      if (s.code == code) return s;
    }
    return null;
  }
}

/// Couleur JSON Canvas : une des six couleurs prédéfinies (`"1"` à `"6"` :
/// rouge, orange, jaune, vert, cyan, violet) ou une couleur `#RRGGBB`.
@immutable
class CouleurToile {
  const new(this.valeur);

  /// Valeur telle qu'écrite dans le fichier.
  final String valeur;

  /// 1 à 6 pour une couleur prédéfinie, sinon `null`.
  int? get prefinie {
    final int? n = int.tryParse(valeur);
    return n != null && n >= 1 && n <= 6 ? n : null;
  }

  /// Couleur `0xAARRGGBB` d'une valeur `#RRGGBB`, sinon `null`.
  int? get argb {
    final RegExpMatch? m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(valeur);
    return m == null ? null : 0xFF000000 | int.parse(m[1]!, radix: 16);
  }

  @override
  bool operator ==(Object other) =>
      other is CouleurToile && other.valeur == valeur;

  @override
  int get hashCode => valeur.hashCode;

  @override
  String toString() => 'CouleurToile($valeur)';
}

/// Extensions de fichiers affichés comme des images (carte image).
const Set<String> extensionsImages = <String>{
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
  'svg',
  'avif',
};

/// Un élément (nœud) d'une toile.
///
/// SANS PERTE : chaque élément garde le nœud JSON d'origine ([brut]). À
/// l'écriture, seules les clés connues sont mises à jour, à leur place ;
/// les champs inconnus (extensions d'Obsidian, d'autres outils, nos
/// futurs `univers_*`) sont conservés tels quels.
@immutable
sealed class ElementToile {
  const new({
    required this.id,
    required this.x,
    required this.y,
    required this.largeur,
    required this.hauteur,
    this.couleur,
    this.brut = const <String, Object?>{},
    this.invalides = const <String>{},
  });

  final String id;
  final num x;
  final num y;
  final num largeur;
  final num hauteur;
  final CouleurToile? couleur;

  /// Nœud JSON tel que lu (vide pour un élément neuf).
  final Map<String, Object?> brut;

  /// Clés connues dont la valeur lue était invalide : elles sont réécrites
  /// telles quelles tant que l'élément ne les modifie pas.
  final Set<String> invalides;

  /// Valeur de `type` dans le fichier.
  String get codeType;

  /// Champs que l'appli ne connaît pas (ni JSON Canvas, ni les nôtres).
  Map<String, Object?> get autres => <String, Object?>{
    for (final MapEntry<String, Object?> e in brut.entries)
      if (!_clesConnues.contains(e.key)) e.key: e.value,
  };

  static const Set<String> _clesConnues = <String>{
    ClesCanvas.id,
    ClesCanvas.type,
    ClesCanvas.x,
    ClesCanvas.y,
    ClesCanvas.largeur,
    ClesCanvas.hauteur,
    ClesCanvas.couleur,
    ClesCanvas.texte,
    ClesCanvas.fichier,
    ClesCanvas.sousChemin,
    ClesCanvas.url,
    ClesCanvas.libelle,
    ClesCanvas.fond,
    ClesCanvas.styleFond,
    ClesCanvas.entiteId,
  };

  /// Copie déplacée ou redimensionnée.
  ElementToile avecGeometrie({num? x, num? y, num? largeur, num? hauteur});

  /// Rectangle (gauche, haut, droite, bas).
  (num, num, num, num) get rectangle => (x, y, x + largeur, y + hauteur);

  /// Clés invalides restantes après la modification de [modifiees].
  Set<String> sansInvalides(Iterable<String> modifiees) =>
      invalides.difference(modifiees.toSet());
}

/// Les quatre clés de géométrie, modifiées ensemble par un déplacement.
const List<String> _clesGeometrie = <String>[
  ClesCanvas.x,
  ClesCanvas.y,
  ClesCanvas.largeur,
  ClesCanvas.hauteur,
];

/// Carte texte (Markdown, avec des `[[liens]]`).
final class ElementTexte extends ElementToile {
  const new({
    required super.id,
    required super.x,
    required super.y,
    required super.largeur,
    required super.hauteur,
    required this.texte,
    super.couleur,
    super.brut,
    super.invalides,
  });

  final String texte;

  @override
  String get codeType => TypeNoeud.texte.code;

  ElementTexte avecTexte(String nouveau) => ElementTexte(
    id: id,
    x: x,
    y: y,
    largeur: largeur,
    hauteur: hauteur,
    texte: nouveau,
    couleur: couleur,
    brut: brut,
    invalides: sansInvalides(<String>[ClesCanvas.texte]),
  );

  @override
  ElementTexte avecGeometrie({num? x, num? y, num? largeur, num? hauteur}) =>
      ElementTexte(
        id: id,
        x: x ?? this.x,
        y: y ?? this.y,
        largeur: largeur ?? this.largeur,
        hauteur: hauteur ?? this.hauteur,
        texte: texte,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(_clesGeometrie),
      );
}

/// Carte pointant vers un fichier du coffre : une fiche `.md` (ou toute
/// autre note). [entiteId] (`univers_entite_id`) retrouve la fiche même
/// si le chemin a changé hors de l'appli.
final class ElementFichier extends ElementToile {
  const new({
    required super.id,
    required super.x,
    required super.y,
    required super.largeur,
    required super.hauteur,
    required this.fichier,
    this.sousChemin,
    this.entiteId,
    super.couleur,
    super.brut,
    super.invalides,
  });

  /// Chemin relatif au coffre, avec `/`.
  final String fichier;

  /// `#Section` ou `#^bloc` visé dans le fichier.
  final String? sousChemin;
  final String? entiteId;

  @override
  String get codeType => TypeNoeud.fichier.code;

  ElementFichier avecFichier(String nouveau, {String? entiteId}) =>
      ElementFichier(
        id: id,
        x: x,
        y: y,
        largeur: largeur,
        hauteur: hauteur,
        fichier: nouveau,
        sousChemin: sousChemin,
        entiteId: entiteId ?? this.entiteId,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(<String>[
          ClesCanvas.fichier,
          ClesCanvas.entiteId,
        ]),
      );

  @override
  ElementFichier avecGeometrie({num? x, num? y, num? largeur, num? hauteur}) =>
      ElementFichier(
        id: id,
        x: x ?? this.x,
        y: y ?? this.y,
        largeur: largeur ?? this.largeur,
        hauteur: hauteur ?? this.hauteur,
        fichier: fichier,
        sousChemin: sousChemin,
        entiteId: entiteId,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(_clesGeometrie),
      );
}

/// Carte image : un nœud `file` dont le fichier est une image.
final class ElementImage extends ElementToile {
  const new({
    required super.id,
    required super.x,
    required super.y,
    required super.largeur,
    required super.hauteur,
    required this.fichier,
    super.couleur,
    super.brut,
    super.invalides,
  });

  final String fichier;

  @override
  String get codeType => TypeNoeud.fichier.code;

  ElementImage avecFichier(String nouveau) => ElementImage(
    id: id,
    x: x,
    y: y,
    largeur: largeur,
    hauteur: hauteur,
    fichier: nouveau,
    couleur: couleur,
    brut: brut,
    invalides: sansInvalides(<String>[ClesCanvas.fichier]),
  );

  @override
  ElementImage avecGeometrie({num? x, num? y, num? largeur, num? hauteur}) =>
      ElementImage(
        id: id,
        x: x ?? this.x,
        y: y ?? this.y,
        largeur: largeur ?? this.largeur,
        hauteur: hauteur ?? this.hauteur,
        fichier: fichier,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(_clesGeometrie),
      );
}

/// Carte lien web.
final class ElementLien extends ElementToile {
  const new({
    required super.id,
    required super.x,
    required super.y,
    required super.largeur,
    required super.hauteur,
    required this.url,
    super.couleur,
    super.brut,
    super.invalides,
  });

  final String url;

  @override
  String get codeType => TypeNoeud.lien.code;

  @override
  ElementLien avecGeometrie({num? x, num? y, num? largeur, num? hauteur}) =>
      ElementLien(
        id: id,
        x: x ?? this.x,
        y: y ?? this.y,
        largeur: largeur ?? this.largeur,
        hauteur: hauteur ?? this.hauteur,
        url: url,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(_clesGeometrie),
      );
}

/// Groupe : cadre titré qui contient visuellement d'autres éléments.
final class ElementGroupe extends ElementToile {
  const new({
    required super.id,
    required super.x,
    required super.y,
    required super.largeur,
    required super.hauteur,
    this.libelle,
    this.fond,
    this.styleFond,
    super.couleur,
    super.brut,
    super.invalides,
  });

  final String? libelle;

  /// Image de fond (chemin relatif au coffre).
  final String? fond;
  final StyleFondGroupe? styleFond;

  @override
  String get codeType => TypeNoeud.groupe.code;

  @override
  ElementGroupe avecGeometrie({num? x, num? y, num? largeur, num? hauteur}) =>
      ElementGroupe(
        id: id,
        x: x ?? this.x,
        y: y ?? this.y,
        largeur: largeur ?? this.largeur,
        hauteur: hauteur ?? this.hauteur,
        libelle: libelle,
        fond: fond,
        styleFond: styleFond,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(_clesGeometrie),
      );
}

/// Nœud d'un type inconnu (extension d'un autre outil, version future
/// du format) : conservé tel quel, seulement déplaçable.
final class ElementInconnu extends ElementToile {
  const new({
    required super.id,
    required super.x,
    required super.y,
    required super.largeur,
    required super.hauteur,
    required this.codeType,
    super.couleur,
    super.brut,
    super.invalides,
  });

  @override
  final String codeType;

  @override
  ElementInconnu avecGeometrie({num? x, num? y, num? largeur, num? hauteur}) =>
      ElementInconnu(
        id: id,
        x: x ?? this.x,
        y: y ?? this.y,
        largeur: largeur ?? this.largeur,
        hauteur: hauteur ?? this.hauteur,
        codeType: codeType,
        couleur: couleur,
        brut: brut,
        invalides: sansInvalides(_clesGeometrie),
      );
}
