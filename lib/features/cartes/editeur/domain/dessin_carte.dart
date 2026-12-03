import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Terrains peints. L'ordre est celui des canaux des masques : 0 à 3 dans
/// l'image A (RVBA), 4 à 7 dans l'image B.
enum TerrainCarte {
  eau,
  terre,
  sable,
  herbe,
  foret,
  desert,
  neige,
  roche;

  /// Terrains proposés en Mode Simple.
  static const List<TerrainCarte> simples = <TerrainCarte>[
    eau,
    sable,
    herbe,
    foret,
  ];

  static TerrainCarte depuisCode(Object? code) =>
      values.asNameMap()['$code'] ?? terre;
}

/// Style graphique d'une carte : couleurs des terrains, du papier et de
/// l'encre.
enum StyleCarte {
  parchemin,
  couleur,
  nuit,
  sahel;

  static StyleCarte depuisCode(Object? code) =>
      values.asNameMap()['$code'] ?? parchemin;

  /// Couleur de chaque terrain, dans l'ordre de [TerrainCarte].
  List<Color> get terrains => switch (this) {
    parchemin => const <Color>[
      Color(0xFFB9C4B0), // eau
      Color(0xFFE2D2AE), // terre
      Color(0xFFEBDDB8), // sable
      Color(0xFFCFD2A2), // herbe
      Color(0xFFA9B486), // forêt
      Color(0xFFE6CB99), // désert
      Color(0xFFF4F0E6), // neige
      Color(0xFFBFB197), // roche
    ],
    couleur => const <Color>[
      Color(0xFF4F8FC0),
      Color(0xFFA7B865),
      Color(0xFFE9D9A1),
      Color(0xFF7FB65A),
      Color(0xFF3F7D3B),
      Color(0xFFE2B866),
      Color(0xFFF2F5F7),
      Color(0xFF8E8A80),
    ],
    nuit => const <Color>[
      Color(0xFF14213A),
      Color(0xFF34404F),
      Color(0xFF4C5566),
      Color(0xFF2E4A44),
      Color(0xFF213731),
      Color(0xFF5A5246),
      Color(0xFFB7C3D6),
      Color(0xFF3F4450),
    ],
    sahel => const <Color>[
      Color(0xFF5E9BA8), // fleuve et lacs
      Color(0xFFD7B47A), // latérite
      Color(0xFFEBD3A0), // sable
      Color(0xFFC2B563), // savane
      Color(0xFF7E9450), // galerie forestière
      Color(0xFFE7C58A), // erg
      Color(0xFFF1E7D2), // sel
      Color(0xFFA86F45), // falaise
    ],
  };

  /// Fond (au-delà de la carte, papier du vieillissement).
  Color get papier => switch (this) {
    parchemin => const Color(0xFFEFE3C6),
    couleur => const Color(0xFFF3EEE2),
    nuit => const Color(0xFF0B1220),
    sahel => const Color(0xFFF2E2C0),
  };

  /// Encre : contour des côtes, textes, grilles.
  Color get encre => switch (this) {
    parchemin => const Color(0xFF4A3A28),
    couleur => const Color(0xFF263238),
    nuit => const Color(0xFFD8E2F0),
    sahel => const Color(0xFF5A3418),
  };
}

/// Point de départ d'une nouvelle carte.
enum DepartCarte { vide, ile, continent }

/// Nature d'un calque.
enum TypeCalque {
  terrain,
  tampons,
  textes,
  reperes,
  effets;

  static TypeCalque depuisCode(Object? code) =>
      values.asNameMap()['$code'] ?? tampons;
}

@immutable
class CalqueCarte {
  const new({
    required this.id,
    required this.type,
    this.nom = '',
    this.visible = true,
    this.verrouille = false,
    this.opacite = 1,
  });

  final String id;
  final TypeCalque type;
  final String nom;
  final bool visible;
  final bool verrouille;
  final double opacite;

  CalqueCarte copier({
    String? nom,
    bool? visible,
    bool? verrouille,
    double? opacite,
  }) => CalqueCarte(
    id: id,
    type: type,
    nom: nom ?? this.nom,
    visible: visible ?? this.visible,
    verrouille: verrouille ?? this.verrouille,
    opacite: opacite ?? this.opacite,
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'type': type.name,
    if (nom.isNotEmpty) 'nom': nom,
    if (!visible) 'visible': false,
    if (verrouille) 'verrouille': true,
    if (opacite != 1) 'opacite': opacite,
  };

  static CalqueCarte? depuisJson(Object? j) {
    if (j is! Map<String, Object?> || j['id'] is! String) return null;
    return CalqueCarte(
      id: j['id']! as String,
      type: TypeCalque.depuisCode(j['type']),
      nom: j['nom'] is String ? j['nom']! as String : '',
      visible: j['visible'] != false,
      verrouille: j['verrouille'] == true,
      opacite: _reel(j['opacite'], 1).clamp(0, 1),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CalqueCarte &&
      other.id == id &&
      other.type == type &&
      other.nom == nom &&
      other.visible == visible &&
      other.verrouille == verrouille &&
      other.opacite == opacite;

  @override
  int get hashCode => Object.hash(id, type, nom, visible, verrouille, opacite);
}

/// Un tampon posé : image d'un pack, position (pixels de la carte),
/// rotation (radians), échelle, miroir.
@immutable
class TamponPose {
  const new({
    required this.id,
    required this.calque,
    required this.asset,
    required this.position,
    this.rotation = 0,
    this.echelle = 1,
    this.miroir = false,
  });

  final String id;
  final String calque;

  /// `pack/tampon` (`depart/baobab-3`).
  final String asset;
  final Offset position;
  final double rotation;
  final double echelle;
  final bool miroir;

  TamponPose copier({
    String? calque,
    Offset? position,
    double? rotation,
    double? echelle,
    bool? miroir,
  }) => TamponPose(
    id: id,
    calque: calque ?? this.calque,
    asset: asset,
    position: position ?? this.position,
    rotation: rotation ?? this.rotation,
    echelle: echelle ?? this.echelle,
    miroir: miroir ?? this.miroir,
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'calque': calque,
    'asset': asset,
    'x': _arrondi(position.dx),
    'y': _arrondi(position.dy),
    if (rotation != 0) 'rotation': _arrondi(rotation, 1000),
    if (echelle != 1) 'echelle': _arrondi(echelle, 1000),
    if (miroir) 'miroir': true,
  };

  static TamponPose? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? id = j['id'];
    final Object? asset = j['asset'];
    final Object? x = j['x'];
    final Object? y = j['y'];
    if (id is! String || asset is! String || x is! num || y is! num) {
      return null;
    }
    return TamponPose(
      id: id,
      calque: j['calque'] is String ? j['calque']! as String : '',
      asset: asset,
      position: Offset(x.toDouble(), y.toDouble()),
      rotation: _reel(j['rotation'], 0),
      echelle: _reel(j['echelle'], 1).clamp(0.05, 20),
      miroir: j['miroir'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TamponPose &&
      other.id == id &&
      other.calque == calque &&
      other.asset == asset &&
      other.position == position &&
      other.rotation == rotation &&
      other.echelle == echelle &&
      other.miroir == miroir;

  @override
  int get hashCode =>
      Object.hash(id, calque, asset, position, rotation, echelle, miroir);
}

/// Police d'un texte de carte.
enum PoliceCarte {
  /// Grands noms (royaumes, mers) : Noto Serif Display, capitales.
  titre,

  /// Noms de lieux : Noto Serif italique.
  carte;

  static PoliceCarte depuisCode(Object? code) =>
      values.asNameMap()['$code'] ?? carte;

  String get famille => switch (this) {
    titre => 'NotoSerifDisplay',
    carte => 'NotoSerifCarte',
  };
}

/// Texte posé sur une ligne (2 points) ou sur une courbe de Bézier
/// (3 points : quadratique, 4 : cubique).
@immutable
class TexteCarte {
  const new({
    required this.id,
    required this.calque,
    required this.texte,
    required this.points,
    this.police = PoliceCarte.carte,
    this.taille = 32,
    this.couleur,
    this.contour = true,
    this.ombre = false,
  });

  final String id;
  final String calque;
  final String texte;
  final List<Offset> points;
  final PoliceCarte police;

  /// Taille en pixels de la carte.
  final double taille;

  /// `null` : l'encre du style.
  final Color? couleur;
  final bool contour;
  final bool ombre;

  /// Chemin du texte (pixels de la carte).
  Path get chemin {
    final Path p = Path()..moveTo(points.first.dx, points.first.dy);
    switch (points.length) {
      case 3:
        p.quadraticBezierTo(
          points[1].dx,
          points[1].dy,
          points[2].dx,
          points[2].dy,
        );
      case >= 4:
        p.cubicTo(
          points[1].dx,
          points[1].dy,
          points[2].dx,
          points[2].dy,
          points[3].dx,
          points[3].dy,
        );
      default:
        final Offset fin = points.length > 1
            ? points.last
            : points.first + const Offset(1, 0);
        p.lineTo(fin.dx, fin.dy);
    }
    return p;
  }

  /// Le même texte posé sur une courbe (4 points), la forme gardée.
  TexteCarte courbe() {
    if (points.length >= 4) return this;
    final Offset a = points.first;
    final Offset b = points.length > 1 ? points.last : a + const Offset(1, 0);
    final Offset d = b - a;
    // Arc léger vers le haut.
    final Offset n = Offset(d.dy, -d.dx) * 0.18;
    return copier(points: <Offset>[a, a + d / 3 - n, a + d * 2 / 3 - n, b]);
  }

  TexteCarte copier({
    String? texte,
    List<Offset>? points,
    PoliceCarte? police,
    double? taille,
    Color? Function()? couleur,
    bool? contour,
    bool? ombre,
    String? calque,
  }) => TexteCarte(
    id: id,
    calque: calque ?? this.calque,
    texte: texte ?? this.texte,
    points: points ?? this.points,
    police: police ?? this.police,
    taille: taille ?? this.taille,
    couleur: couleur == null ? this.couleur : couleur(),
    contour: contour ?? this.contour,
    ombre: ombre ?? this.ombre,
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'calque': calque,
    'texte': texte,
    'points': <List<double>>[
      for (final Offset p in points) <double>[_arrondi(p.dx), _arrondi(p.dy)],
    ],
    'police': police.name,
    'taille': _arrondi(taille),
    if (couleur case final Color c) 'couleur': couleurVersTexte(c),
    if (!contour) 'contour': false,
    if (ombre) 'ombre': true,
  };

  static TexteCarte? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? id = j['id'];
    final Object? texte = j['texte'];
    final Object? pts = j['points'];
    if (id is! String || texte is! String || pts is! List<Object?>) {
      return null;
    }
    final List<Offset> points = <Offset>[
      for (final Object? p in pts)
        if (p is List<Object?> && p.length == 2 && p[0] is num && p[1] is num)
          Offset((p[0]! as num).toDouble(), (p[1]! as num).toDouble()),
    ];
    if (points.isEmpty) return null;
    return TexteCarte(
      id: id,
      calque: j['calque'] is String ? j['calque']! as String : '',
      texte: texte,
      points: points.take(4).toList(),
      police: PoliceCarte.depuisCode(j['police']),
      taille: _reel(j['taille'], 32).clamp(4, 2000),
      couleur: couleurDepuisTexte(j['couleur']),
      contour: j['contour'] != false,
      ombre: j['ombre'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TexteCarte &&
      other.id == id &&
      other.calque == calque &&
      other.texte == texte &&
      listEquals(other.points, points) &&
      other.police == police &&
      other.taille == taille &&
      other.couleur == couleur &&
      other.contour == contour &&
      other.ombre == ombre;

  @override
  int get hashCode => Object.hash(
    id,
    calque,
    texte,
    Object.hashAll(points),
    police,
    taille,
    couleur,
    contour,
    ombre,
  );
}

enum GrilleCarte {
  aucune,
  carree,
  hexagonale;

  static GrilleCarte depuisCode(Object? code) =>
      values.asNameMap()['$code'] ?? aucune;
}

/// Effets d'ensemble de la carte.
@immutable
class EffetsCarte {
  const new({
    this.contourCote = true,
    this.ombres = true,
    this.vieillissement = 0,
    this.grille = GrilleCarte.aucune,
    this.pasGrille = 256,
    this.rose,
    this.echelle,
    this.libelleEchelle = '100 lieues',
  });

  factory depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return const EffetsCarte();
    return EffetsCarte(
      contourCote: j['contour_cote'] != false,
      ombres: j['ombres'] != false,
      vieillissement: _reel(j['vieillissement'], 0).clamp(0, 1),
      grille: GrilleCarte.depuisCode(j['grille']),
      pasGrille: _reel(j['pas_grille'], 256).clamp(16, 4096),
      rose: _point(j['rose']),
      echelle: _point(j['echelle']),
      libelleEchelle: j['libelle_echelle'] is String
          ? j['libelle_echelle']! as String
          : '100 lieues',
    );
  }
  final bool contourCote;

  /// Ombre portée des tampons.
  final bool ombres;

  /// 0 (neuf) à 1 (très vieilli).
  final double vieillissement;
  final GrilleCarte grille;

  /// Pas de la grille, en pixels de la carte.
  final double pasGrille;

  /// Position de la rose des vents ; `null` : pas de rose.
  final Offset? rose;

  /// Position de l'échelle graphique ; `null` : pas d'échelle.
  final Offset? echelle;
  final String libelleEchelle;

  EffetsCarte copier({
    bool? contourCote,
    bool? ombres,
    double? vieillissement,
    GrilleCarte? grille,
    double? pasGrille,
    Offset? Function()? rose,
    Offset? Function()? echelle,
    String? libelleEchelle,
  }) => EffetsCarte(
    contourCote: contourCote ?? this.contourCote,
    ombres: ombres ?? this.ombres,
    vieillissement: vieillissement ?? this.vieillissement,
    grille: grille ?? this.grille,
    pasGrille: pasGrille ?? this.pasGrille,
    rose: rose == null ? this.rose : rose(),
    echelle: echelle == null ? this.echelle : echelle(),
    libelleEchelle: libelleEchelle ?? this.libelleEchelle,
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'contour_cote': contourCote,
    'ombres': ombres,
    'vieillissement': _arrondi(vieillissement, 100),
    'grille': grille.name,
    'pas_grille': _arrondi(pasGrille),
    if (rose case final Offset r) 'rose': <double>[r.dx, r.dy],
    if (echelle case final Offset e) 'echelle': <double>[e.dx, e.dy],
    'libelle_echelle': libelleEchelle,
  };

  @override
  bool operator ==(Object other) =>
      other is EffetsCarte &&
      other.contourCote == contourCote &&
      other.ombres == ombres &&
      other.vieillissement == vieillissement &&
      other.grille == grille &&
      other.pasGrille == pasGrille &&
      other.rose == rose &&
      other.echelle == echelle &&
      other.libelleEchelle == libelleEchelle;

  @override
  int get hashCode => Object.hash(
    contourCote,
    ombres,
    vieillissement,
    grille,
    pasGrille,
    rose,
    echelle,
    libelleEchelle,
  );
}

/// Carte dessinée dans l'éditeur : taille, style, calques, tampons,
/// textes et effets. Le terrain (masques) est rangé à part, en tuiles,
/// dans le dossier `terrain/` de la carte.
@immutable
class DessinCarte {
  const new({
    required this.largeur,
    required this.hauteur,
    this.style = StyleCarte.parchemin,
    this.calques = calquesParDefaut,
    this.tampons = const <TamponPose>[],
    this.textes = const <TexteCarte>[],
    this.effets = const EffetsCarte(),
  });

  /// Tailles proposées.
  static const List<(int, int)> tailles = <(int, int)>[
    (2048, 1152),
    (4096, 2304),
    (8192, 4608),
  ];

  static const List<CalqueCarte> calquesParDefaut = <CalqueCarte>[
    CalqueCarte(id: 'terrain', type: TypeCalque.terrain),
    CalqueCarte(id: 'tampons', type: TypeCalque.tampons),
    CalqueCarte(id: 'textes', type: TypeCalque.textes),
    CalqueCarte(id: 'effets', type: TypeCalque.effets),
    CalqueCarte(id: 'reperes', type: TypeCalque.reperes),
  ];

  final int largeur;
  final int hauteur;
  final StyleCarte style;

  /// Du bas vers le haut.
  final List<CalqueCarte> calques;
  final List<TamponPose> tampons;
  final List<TexteCarte> textes;
  final EffetsCarte effets;

  Size get taille => Size(largeur.toDouble(), hauteur.toDouble());

  CalqueCarte? calque(String id) {
    for (final CalqueCarte c in calques) {
      if (c.id == id) return c;
    }
    return null;
  }

  DessinCarte copier({
    StyleCarte? style,
    List<CalqueCarte>? calques,
    List<TamponPose>? tampons,
    List<TexteCarte>? textes,
    EffetsCarte? effets,
  }) => DessinCarte(
    largeur: largeur,
    hauteur: hauteur,
    style: style ?? this.style,
    calques: calques ?? this.calques,
    tampons: tampons ?? this.tampons,
    textes: textes ?? this.textes,
    effets: effets ?? this.effets,
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'largeur': largeur,
    'hauteur': hauteur,
    'style': style.name,
    'calques': <Object?>[for (final CalqueCarte c in calques) c.versJson()],
    'tampons': <Object?>[for (final TamponPose t in tampons) t.versJson()],
    'textes': <Object?>[for (final TexteCarte t in textes) t.versJson()],
    'effets': effets.versJson(),
  };

  static DessinCarte? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? l = j['largeur'];
    final Object? h = j['hauteur'];
    if (l is! int || h is! int || l <= 0 || h <= 0) return null;
    List<T> liste<T>(Object? v, T? Function(Object?) lire) => <T>[
      if (v is List<Object?>)
        for (final Object? x in v) ?lire(x),
    ];
    final List<CalqueCarte> calques = liste(
      j['calques'],
      CalqueCarte.depuisJson,
    );
    return DessinCarte(
      largeur: l,
      hauteur: h,
      style: StyleCarte.depuisCode(j['style']),
      calques: calques.isEmpty ? calquesParDefaut : calques,
      tampons: liste(j['tampons'], TamponPose.depuisJson),
      textes: liste(j['textes'], TexteCarte.depuisJson),
      effets: EffetsCarte.depuisJson(j['effets']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DessinCarte &&
      other.largeur == largeur &&
      other.hauteur == hauteur &&
      other.style == style &&
      listEquals(other.calques, calques) &&
      listEquals(other.tampons, tampons) &&
      listEquals(other.textes, textes) &&
      other.effets == effets;

  @override
  int get hashCode => Object.hash(
    largeur,
    hauteur,
    style,
    Object.hashAll(calques),
    tampons.length,
    textes.length,
    effets,
  );
}

double _reel(Object? v, double defaut) => v is num ? v.toDouble() : defaut;

double _arrondi(double v, [double precision = 10]) =>
    (v * precision).roundToDouble() / precision;

Offset? _point(Object? v) =>
    v is List<Object?> && v.length == 2 && v[0] is num && v[1] is num
    ? Offset((v[0]! as num).toDouble(), (v[1]! as num).toDouble())
    : null;

/// `#rrggbb`.
String couleurVersTexte(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';

Color? couleurDepuisTexte(Object? v) {
  if (v is! String) return null;
  final int? n = int.tryParse(v.replaceFirst('#', ''), radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}
