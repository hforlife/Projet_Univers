import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';

/// Icônes de repère, d'après la catégorie d'un lieu.
enum IconeRepere {
  royaume,
  region,
  ville,
  village,
  batiment,
  nature,
  autre;

  static IconeRepere depuisCode(Object? code) =>
      values.asNameMap()['$code'] ?? autre;
}

/// Repère : un point de la carte relié à une fiche (par son id, stable
/// quand la fiche est renommée), avec une sous-carte facultative.
@immutable
class Repere {
  const new({
    required this.id,
    required this.position,
    this.ficheId,
    this.libelle = '',
    this.icone = IconeRepere.autre,
    this.sousCarte,
  });

  final String id;

  /// Position en pixels de l'image d'origine.
  final Offset position;
  final String? ficheId;

  /// Nom affiché (titre de la fiche au moment de la pose, ou texte libre).
  final String libelle;
  final IconeRepere icone;

  /// Chemin d'une autre carte (`Cartes/Alabasta.carte`), ouverte depuis
  /// le repère.
  final String? sousCarte;

  Repere copier({
    Offset? position,
    String? libelle,
    IconeRepere? icone,
    String? Function()? sousCarte,
  }) => Repere(
    id: id,
    position: position ?? this.position,
    ficheId: ficheId,
    libelle: libelle ?? this.libelle,
    icone: icone ?? this.icone,
    sousCarte: sousCarte == null ? this.sousCarte : sousCarte(),
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'x': position.dx,
    'y': position.dy,
    'entite_id': ?ficheId,
    if (libelle.isNotEmpty) 'libelle': libelle,
    'icone': icone.name,
    'sous_carte': ?sousCarte,
  };

  static Repere? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? x = j['x'];
    final Object? y = j['y'];
    if (x is! num || y is! num) return null;
    return Repere(
      id: '${j['id'] ?? '${x}_$y'}',
      position: Offset(x.toDouble(), y.toDouble()),
      ficheId: j['entite_id'] as String?,
      libelle: '${j['libelle'] ?? ''}',
      icone: IconeRepere.depuisCode(j['icone']),
      sousCarte: j['sous_carte'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Repere &&
      other.id == id &&
      other.position == position &&
      other.ficheId == ficheId &&
      other.libelle == libelle &&
      other.icone == icone &&
      other.sousCarte == sousCarte;

  @override
  int get hashCode =>
      Object.hash(id, position, ficheId, libelle, icone, sousCarte);
}

/// Zone (polygone coloré) ou trajet (ligne fléchée, avec une durée).
@immutable
class Trace {
  const new({
    required this.id,
    required this.points,
    this.libelle = '',
    this.couleur = const Color(0xFFE0A030),
    this.duree = '',
  });

  final String id;
  final List<Offset> points;
  final String libelle;
  final Color couleur;

  /// Trajets seulement : « 3 jours à cheval »…
  final String duree;

  Trace copier({
    List<Offset>? points,
    String? libelle,
    Color? couleur,
    String? duree,
  }) => Trace(
    id: id,
    points: points ?? this.points,
    libelle: libelle ?? this.libelle,
    couleur: couleur ?? this.couleur,
    duree: duree ?? this.duree,
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'points': <List<double>>[
      for (final Offset p in points) <double>[p.dx, p.dy],
    ],
    if (libelle.isNotEmpty) 'libelle': libelle,
    'couleur':
        '#${couleur.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
    if (duree.isNotEmpty) 'duree': duree,
  };

  static Trace? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? pts = j['points'];
    if (pts is! List<Object?>) return null;
    final List<Offset> points = <Offset>[
      for (final Object? p in pts)
        if (p case [final num x, final num y])
          Offset(x.toDouble(), y.toDouble()),
    ];
    if (points.length < 2) return null;
    return Trace(
      id: '${j['id'] ?? points.hashCode}',
      points: points,
      libelle: '${j['libelle'] ?? ''}',
      couleur: couleurDepuis(j['couleur']) ?? const Color(0xFFE0A030),
      duree: '${j['duree'] ?? ''}',
    );
  }

  /// `#rrggbb` → couleur opaque.
  static Color? couleurDepuis(Object? v) {
    if (v is! String) return null;
    final String h = v.replaceFirst('#', '');
    final int? n = int.tryParse(h, radix: 16);
    if (n == null || h.length != 6) return null;
    return Color(0xFF000000 | n);
  }

  @override
  bool operator ==(Object other) =>
      other is Trace &&
      other.id == id &&
      listEquals(other.points, points) &&
      other.libelle == libelle &&
      other.couleur == couleur &&
      other.duree == duree;

  @override
  int get hashCode =>
      Object.hash(id, Object.hashAll(points), libelle, couleur, duree);
}

/// Autre fond de la même carte, à une époque donnée (« le royaume avant
/// la guerre »). Les repères restent ceux de la carte.
@immutable
class VersionCarte {
  const new({
    required this.id,
    required this.epoque,
    required this.tuiles,
    this.libelle = '',
  });

  final String id;

  /// Date au format des champs de fiche (`1524`, `{annee: 1524, …}`).
  final Object? epoque;

  /// Tuiles de cette version (relatives au dossier de la carte).
  final InfosTuiles tuiles;
  final String libelle;

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'epoque': epoque,
    if (libelle.isNotEmpty) 'libelle': libelle,
    'tuiles': tuiles.versJson(),
  };

  static VersionCarte? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final InfosTuiles? t = InfosTuiles.depuisJson(j['tuiles']);
    if (t == null) return null;
    return VersionCarte(
      id: '${j['id']}',
      epoque: j['epoque'],
      tuiles: t,
      libelle: '${j['libelle'] ?? ''}',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VersionCarte &&
      other.id == id &&
      other.epoque.toString() == epoque.toString() &&
      other.tuiles == tuiles &&
      other.libelle == libelle;

  @override
  int get hashCode => Object.hash(id, epoque.toString(), tuiles, libelle);
}

/// Pyramide de tuiles d'une image : niveau 0 = pleine résolution, chaque
/// niveau suivant est deux fois plus petit, jusqu'à tenir dans une tuile.
@immutable
class InfosTuiles {
  const new({
    required this.dossier,
    required this.largeur,
    required this.hauteur,
    this.taille = tailleParDefaut,
  });

  static const int tailleParDefaut = 512;

  /// Dossier des tuiles, relatif au dossier de la carte (`tuiles`).
  final String dossier;
  final int largeur;
  final int hauteur;
  final int taille;

  /// Nombre de niveaux (au moins 1).
  int get niveaux {
    int n = 1;
    int l = largeur;
    int h = hauteur;
    while (l > taille || h > taille) {
      l = (l + 1) ~/ 2;
      h = (h + 1) ~/ 2;
      n++;
    }
    return n;
  }

  /// Taille de l'image au niveau [z].
  (int, int) dimensions(int z) {
    int l = largeur;
    int h = hauteur;
    for (int i = 0; i < z; i++) {
      l = (l + 1) ~/ 2;
      h = (h + 1) ~/ 2;
    }
    return (l, h);
  }

  /// Colonnes et lignes de tuiles au niveau [z].
  (int, int) grille(int z) {
    final (int l, int h) = dimensions(z);
    return ((l + taille - 1) ~/ taille, (h + taille - 1) ~/ taille);
  }

  /// Chemin relatif d'une tuile.
  String tuile(int z, int x, int y) => '$dossier/$z/${x}_$y.png';

  Map<String, Object?> versJson() => <String, Object?>{
    'dossier': dossier,
    'largeur': largeur,
    'hauteur': hauteur,
    'taille': taille,
  };

  static InfosTuiles? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? l = j['largeur'];
    final Object? h = j['hauteur'];
    if (l is! int || h is! int || l <= 0 || h <= 0) return null;
    return InfosTuiles(
      dossier: '${j['dossier'] ?? 'tuiles'}',
      largeur: l,
      hauteur: h,
      taille: j['taille'] is int ? j['taille']! as int : tailleParDefaut,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is InfosTuiles &&
      other.dossier == dossier &&
      other.largeur == largeur &&
      other.hauteur == hauteur &&
      other.taille == taille;

  @override
  int get hashCode => Object.hash(dossier, largeur, hauteur, taille);
}

/// Une carte : un fond en tuiles et ses calques repères, zones, trajets.
/// Fichier `carte.json` dans le dossier `Cartes/<Titre>.carte/`.
@immutable
class Carte {
  const new({
    required this.titre,
    required this.tuiles,
    this.chemin = '',
    this.parent,
    this.reperes = const <Repere>[],
    this.zones = const <Trace>[],
    this.trajets = const <Trace>[],
    this.versions = const <VersionCarte>[],
    this.dessin,
    this.autres = const <String, Object?>{},
  });

  static const int formatVersion = 1;

  final String titre;

  /// Dossier de la carte, relatif à l'univers (`Cartes/Monde.carte`) ;
  /// pas écrit dans le JSON.
  final String chemin;
  final InfosTuiles tuiles;

  /// Carte parente (fil d'Ariane), chemin relatif.
  final String? parent;
  final List<Repere> reperes;
  final List<Trace> zones;
  final List<Trace> trajets;
  final List<VersionCarte> versions;

  /// Carte dessinée dans l'éditeur (lot 5) ; `null` : image importée.
  final DessinCarte? dessin;

  /// Clés inconnues (calques d'une version plus récente, éditeur du
  /// lot 5) : gardées telles quelles.
  final Map<String, Object?> autres;

  Size get taille => Size(tuiles.largeur.toDouble(), tuiles.hauteur.toDouble());

  Carte copier({
    String? titre,
    String? chemin,
    String? Function()? parent,
    List<Repere>? reperes,
    List<Trace>? zones,
    List<Trace>? trajets,
    List<VersionCarte>? versions,
    DessinCarte? dessin,
  }) => Carte(
    titre: titre ?? this.titre,
    chemin: chemin ?? this.chemin,
    tuiles: tuiles,
    parent: parent == null ? this.parent : parent(),
    reperes: reperes ?? this.reperes,
    zones: zones ?? this.zones,
    trajets: trajets ?? this.trajets,
    versions: versions ?? this.versions,
    dessin: dessin ?? this.dessin,
    autres: autres,
  );

  static const Set<String> _connues = <String>{
    'version',
    'titre',
    'taille',
    'tuiles',
    'parent',
    'calques',
    'versions',
    'dessin',
  };

  Map<String, Object?> versJson() => <String, Object?>{
    'version': formatVersion,
    'titre': titre,
    'taille': <String, int>{
      'largeur': tuiles.largeur,
      'hauteur': tuiles.hauteur,
    },
    'tuiles': tuiles.versJson(),
    'parent': parent,
    'calques': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'zones',
        'type': 'zones',
        'visible': true,
        'elements': <Map<String, Object?>>[
          for (final Trace z in zones) z.versJson(),
        ],
      },
      <String, Object?>{
        'id': 'trajets',
        'type': 'trajets',
        'visible': true,
        'elements': <Map<String, Object?>>[
          for (final Trace t in trajets) t.versJson(),
        ],
      },
      <String, Object?>{
        'id': 'reperes',
        'type': 'reperes',
        'visible': true,
        'elements': <Map<String, Object?>>[
          for (final Repere r in reperes) r.versJson(),
        ],
      },
    ],
    if (versions.isNotEmpty)
      'versions': <Map<String, Object?>>[
        for (final VersionCarte v in versions) v.versJson(),
      ],
    if (dessin case final DessinCarte d) 'dessin': d.versJson(),
    ...autres,
  };

  String versTexteJson() =>
      '${const JsonEncoder.withIndent('  ').convert(versJson())}\n';

  /// Lit `carte.json` ; `null` si le texte n'est pas une carte lisible.
  static Carte? depuisJson(String texte, {String chemin = ''}) {
    final Object? j;
    try {
      j = jsonDecode(texte);
    } on FormatException {
      return null;
    }
    if (j is! Map<String, Object?>) return null;
    final Map<String, Object?> m = j;
    final InfosTuiles? tuiles = InfosTuiles.depuisJson(m['tuiles']);
    if (tuiles == null) return null;
    final List<Object?> calques =
        m['calques'] as List<Object?>? ?? const <Object?>[];
    List<Object?> elements(String type) {
      for (final Object? c in calques) {
        if (c is Map<String, Object?> && c['type'] == type) {
          return c['elements'] as List<Object?>? ?? const <Object?>[];
        }
      }
      return const <Object?>[];
    }

    return Carte(
      titre: '${j['titre'] ?? ''}',
      chemin: chemin,
      tuiles: tuiles,
      parent: j['parent'] as String?,
      reperes: <Repere>[
        for (final Object? e in elements('reperes')) ?Repere.depuisJson(e),
      ],
      zones: <Trace>[
        for (final Object? e in elements('zones')) ?Trace.depuisJson(e),
      ],
      trajets: <Trace>[
        for (final Object? e in elements('trajets')) ?Trace.depuisJson(e),
      ],
      versions: <VersionCarte>[
        for (final Object? e
            in m['versions'] as List<Object?>? ?? const <Object?>[])
          ?VersionCarte.depuisJson(e),
      ],
      dessin: DessinCarte.depuisJson(m['dessin']),
      autres: <String, Object?>{
        for (final MapEntry<String, Object?> e in j.entries)
          if (!_connues.contains(e.key)) e.key: e.value,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Carte &&
      other.titre == titre &&
      other.chemin == chemin &&
      other.tuiles == tuiles &&
      other.parent == parent &&
      listEquals(other.reperes, reperes) &&
      listEquals(other.zones, zones) &&
      listEquals(other.trajets, trajets) &&
      other.dessin == dessin &&
      listEquals(other.versions, versions);

  @override
  int get hashCode => Object.hash(
    titre,
    chemin,
    tuiles,
    parent,
    Object.hashAll(reperes),
    Object.hashAll(zones),
    Object.hashAll(trajets),
    Object.hashAll(versions),
  );
}
