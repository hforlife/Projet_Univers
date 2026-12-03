import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Un tampon d'un pack : une image PNG et sa taille sur la carte.
class AssetTampon {
  const new({
    required this.id,
    required this.nom,
    required this.categorie,
    required this.fichier,
    required this.largeur,
    required this.hauteur,
  });

  final String id;
  final String nom;

  /// `montagnes`, `arbres`, `sahel`…
  final String categorie;

  /// Chemin de l'image, relatif au pack (`images/baobab-1.png`).
  final String fichier;

  /// Taille sur la carte à l'échelle 1, en pixels de la carte.
  final double largeur;
  final double hauteur;

  static AssetTampon? depuisJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final Object? id = j['id'];
    final Object? fichier = j['fichier'];
    final Object? l = j['largeur'];
    final Object? h = j['hauteur'];
    if (id is! String || fichier is! String || l is! num || h is! num) {
      return null;
    }
    // Pas de sortie du dossier du pack.
    if (fichier.contains('..') || p.posix.isAbsolute(fichier)) return null;
    return AssetTampon(
      id: id,
      nom: j['nom'] is String ? j['nom']! as String : id,
      categorie: j['categorie'] is String
          ? j['categorie']! as String
          : 'divers',
      fichier: fichier,
      largeur: l.toDouble(),
      hauteur: h.toDouble(),
    );
  }
}

/// Pack de tampons : `manifest.json` et ses images.
///
/// ```json
/// {
///   "format": 1, "id": "depart", "nom": "Pack de départ",
///   "auteur": "…", "licence": "CC0 1.0",
///   "tampons": [{"id": "baobab-1", "nom": "Baobab", "categorie": "sahel",
///                "fichier": "images/baobab-1.png",
///                "largeur": 80, "hauteur": 96}]
/// }
/// ```
class PackTampons {
  const new({
    required this.id,
    required this.nom,
    required this.tampons,
    required this.lire,
    this.auteur = '',
    this.licence = '',
  });

  /// Pack livré avec l'appli.
  static const String dossierDepart = 'assets/cartes/packs/depart';

  /// Packs ajoutés par l'utilisateur, dans le dossier de l'univers.
  static const String dossierUnivers = 'Cartes/Packs';

  final String id;
  final String nom;
  final String auteur;
  final String licence;
  final List<AssetTampon> tampons;

  /// Octets d'un fichier du pack.
  final Future<Uint8List> Function(String fichier) lire;

  /// Clé d'un tampon, unique entre les packs (`depart/baobab-1`).
  String cle(AssetTampon t) => '$id/${t.id}';

  List<String> get categories =>
      <String>{for (final AssetTampon t in tampons) t.categorie}.toList();

  static PackTampons? depuisManifest(
    String texte, {
    required Future<Uint8List> Function(String fichier) lire,
  }) {
    final Object? j;
    try {
      j = jsonDecode(texte);
    } on FormatException {
      return null;
    }
    if (j is! Map<String, Object?> || j['id'] is! String) return null;
    final Object? liste = j['tampons'];
    return PackTampons(
      id: j['id']! as String,
      nom: j['nom'] is String ? j['nom']! as String : j['id']! as String,
      auteur: j['auteur'] is String ? j['auteur']! as String : '',
      licence: j['licence'] is String ? j['licence']! as String : '',
      tampons: <AssetTampon>[
        if (liste is List<Object?>)
          for (final Object? t in liste) ?AssetTampon.depuisJson(t),
      ],
      lire: lire,
    );
  }
}

/// Tous les packs : celui de départ, puis ceux de `Cartes/Packs/*/` dans
/// l'univers [racine]. Un pack illisible est ignoré.
Future<List<PackTampons>> chargerPacks({
  required AssetBundle bundle,
  String? racine,
}) async {
  final List<PackTampons> packs = <PackTampons>[];
  try {
    final String m = await bundle.loadString(
      '${PackTampons.dossierDepart}/manifest.json',
    );
    final PackTampons? depart = PackTampons.depuisManifest(
      m,
      lire: (String f) async =>
          (await bundle.load('${PackTampons.dossierDepart}/$f')).buffer
              .asUint8List(),
    );
    if (depart != null) packs.add(depart);
  } on Object {
    // Appli construite sans le pack : rien à proposer.
  }
  if (racine == null) return packs;
  final Directory d = Directory(
    p.joinAll(<String>[racine, ...PackTampons.dossierUnivers.split('/')]),
  );
  if (!d.existsSync()) return packs;
  for (final FileSystemEntity e in d.listSync()) {
    if (e is! Directory) continue;
    final File m = File(p.join(e.path, 'manifest.json'));
    if (!m.existsSync()) continue;
    final PackTampons? pack = PackTampons.depuisManifest(
      await m.readAsString(),
      lire: (String f) => File(p.join(e.path, f)).readAsBytes(),
    );
    if (pack != null && packs.every((PackTampons x) => x.id != pack.id)) {
      packs.add(pack);
    }
  }
  return packs;
}
