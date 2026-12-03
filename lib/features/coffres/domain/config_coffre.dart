import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/genre_univers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';

/// Clés du fichier `.univers/config.json`.
abstract final class ClesConfig {
  static const String format = 'format';
  static const String versionSchema = 'versionSchema';
  static const String nom = 'nom';
  static const String description = 'description';
  static const String couverture = 'couverture';
  static const String modeleDepart = 'modeleDepart';
  static const String genre = 'genre';
  static const String creeLe = 'creeLe';
  static const String typesPersonnalises = 'typesPersonnalises';
  static const String champsPersonnalises = 'champsPersonnalises';
  static const String typesRelation = 'typesRelation';
  static const String calendriers = 'calendriers';

  /// Clés connues, dans l'ordre d'écriture.
  static const List<String> connues = <String>[
    format,
    versionSchema,
    nom,
    description,
    couverture,
    modeleDepart,
    genre,
    creeLe,
    typesPersonnalises,
    champsPersonnalises,
    typesRelation,
    calendriers,
  ];
}

/// Contenu de `.univers/config.json`.
///
/// Les clés inconnues (ajoutées par une version plus récente ou à la
/// main) sont conservées dans [autres] et réécrites telles quelles.
@immutable
class ConfigCoffre {
  const new({
    required this.nom,
    this.description = '',
    this.couverture,
    this.versionSchema = versionSchemaActuelle,
    this.modeleDepart,
    this.genre,
    this.creeLe,
    this.typesPersonnalises = const <Object?>[],
    this.champsPersonnalises = const <String, Object?>{},
    this.typesRelation = const <Object?>[],
    this.calendriers = const <Object?>[],
    this.autres = const <String, Object?>{},
  });

  /// Identifiant du format, pour reconnaître nos fichiers.
  static const String identifiantFormat = 'projet-univers';

  /// Version du format de coffre écrite par cette version de l'appli.
  static const int versionSchemaActuelle = 1;

  final String nom;
  final String description;

  /// Chemin de l'image de couverture, RELATIF à la racine du coffre et
  /// toujours avec des `/` (portable entre systèmes), ou `null`.
  final String? couverture;

  final int versionSchema;
  final ModeleDepart? modeleDepart;

  /// Genre choisi à la création (facultatif).
  final GenreUnivers? genre;
  final DateTime? creeLe;

  /// Types personnalisés, en JSON brut : `RegistreTypes` les interprète
  /// et ignore les entrées invalides sans les supprimer du fichier.
  final List<Object?> typesPersonnalises;

  /// Champs personnalisés par code de type, en JSON brut.
  final Map<String, Object?> champsPersonnalises;

  /// Types de relation personnalisés, en JSON brut :
  /// `[{"code": "mentor_de", "libelle": "Mentor de", "inverse": "eleve_de"}]`.
  final List<Object?> typesRelation;

  /// Calendriers inventés, en JSON brut (V2) : `CatalogueCalendriers`
  /// les interprète ; le grégorien est toujours fourni.
  final List<Object?> calendriers;

  /// Clés inconnues, conservées sans perte.
  final Map<String, Object?> autres;

  /// Lit un `config.json`. [source] sert uniquement aux messages d'erreur.
  static Result<ConfigCoffre> depuisJson(String texte, {String? source}) {
    final Object? brut;
    try {
      brut = jsonDecode(texte);
    } on FormatException catch (erreur, pile) {
      return Echec<ConfigCoffre>(
        EchecFormat(
          message: 'config.json n’est pas un JSON valide.',
          source: source,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    if (brut is! Map<String, Object?>) {
      return Echec<ConfigCoffre>(
        EchecFormat(
          message: 'config.json doit contenir un objet JSON.',
          source: source,
        ),
      );
    }

    final Object? version = brut[ClesConfig.versionSchema];
    final Object? nom = brut[ClesConfig.nom];
    if (version is! int || version < 1) {
      return Echec<ConfigCoffre>(
        EchecFormat(
          message: 'Version de schéma absente ou invalide : $version.',
          source: source,
        ),
      );
    }
    if (version > versionSchemaActuelle) {
      return Echec<ConfigCoffre>(
        EchecFormat(
          message:
              'Coffre au format $version, plus récent que celui de cette '
              'version de l’appli ($versionSchemaActuelle). '
              'Mets l’appli à jour.',
          source: source,
        ),
      );
    }
    if (nom is! String || nom.trim().isEmpty) {
      return Echec<ConfigCoffre>(
        EchecFormat(message: 'Nom du coffre absent.', source: source),
      );
    }

    final Object? creeLe = brut[ClesConfig.creeLe];
    final Object? types = brut[ClesConfig.typesPersonnalises];
    final Object? champs = brut[ClesConfig.champsPersonnalises];
    final Object? relations = brut[ClesConfig.typesRelation];
    final Object? calendriers = brut[ClesConfig.calendriers];
    final Object? description = brut[ClesConfig.description];
    final Object? couverture = brut[ClesConfig.couverture];
    final Object? modele = brut[ClesConfig.modeleDepart];
    final Object? genre = brut[ClesConfig.genre];

    return Succes<ConfigCoffre>(
      ConfigCoffre(
        nom: nom,
        description: description is String ? description : '',
        couverture: couverture is String && couverture.isNotEmpty
            ? couverture
            : null,
        versionSchema: version,
        modeleDepart: ModeleDepart.depuisCode(modele is String ? modele : null),
        genre: GenreUnivers.depuisCode(genre is String ? genre : null),
        creeLe: creeLe is String ? DateTime.tryParse(creeLe)?.toUtc() : null,
        typesPersonnalises: types is List<Object?> ? types : const <Object?>[],
        champsPersonnalises: champs is Map<String, Object?>
            ? champs
            : const <String, Object?>{},
        typesRelation: relations is List<Object?>
            ? relations
            : const <Object?>[],
        calendriers: calendriers is List<Object?>
            ? calendriers
            : const <Object?>[],
        autres: <String, Object?>{
          for (final MapEntry<String, Object?> e in brut.entries)
            if (!ClesConfig.connues.contains(e.key)) e.key: e.value,
        },
      ),
    );
  }

  /// Objet JSON, clés connues d'abord (ordre stable), puis clés inconnues.
  Map<String, Object?> versJson() => <String, Object?>{
    ClesConfig.format: identifiantFormat,
    ClesConfig.versionSchema: versionSchema,
    ClesConfig.nom: nom,
    ClesConfig.description: description,
    ClesConfig.couverture: couverture,
    ClesConfig.modeleDepart: modeleDepart?.code,
    ClesConfig.genre: ?genre?.code,
    ClesConfig.creeLe: creeLe?.toUtc().toIso8601String(),
    ClesConfig.typesPersonnalises: typesPersonnalises,
    ClesConfig.champsPersonnalises: champsPersonnalises,
    ClesConfig.typesRelation: typesRelation,
    ClesConfig.calendriers: calendriers,
    ...autres,
  };

  /// Texte JSON indenté, lisible et stable (diffs propres sous git).
  String versTexteJson() =>
      '${const JsonEncoder.withIndent('  ').convert(versJson())}\n';

  ConfigCoffre copyWith({
    String? nom,
    String? description,
    List<Object?>? typesPersonnalises,
    Map<String, Object?>? champsPersonnalises,
    List<Object?>? typesRelation,
    List<Object?>? calendriers,
  }) => ConfigCoffre(
    nom: nom ?? this.nom,
    description: description ?? this.description,
    couverture: couverture,
    versionSchema: versionSchema,
    modeleDepart: modeleDepart,
    genre: genre,
    creeLe: creeLe,
    typesPersonnalises: typesPersonnalises ?? this.typesPersonnalises,
    champsPersonnalises: champsPersonnalises ?? this.champsPersonnalises,
    typesRelation: typesRelation ?? this.typesRelation,
    calendriers: calendriers ?? this.calendriers,
    autres: autres,
  );

  @override
  bool operator ==(Object other) =>
      other is ConfigCoffre &&
      other.nom == nom &&
      other.description == description &&
      other.couverture == couverture &&
      other.versionSchema == versionSchema &&
      other.modeleDepart == modeleDepart &&
      other.genre == genre &&
      other.creeLe == creeLe &&
      // Comparaison structurelle via le JSON : listes et maps imbriquées.
      jsonEncode(other.typesPersonnalises) == jsonEncode(typesPersonnalises) &&
      jsonEncode(other.champsPersonnalises) ==
          jsonEncode(champsPersonnalises) &&
      jsonEncode(other.typesRelation) == jsonEncode(typesRelation) &&
      jsonEncode(other.calendriers) == jsonEncode(calendriers) &&
      jsonEncode(other.autres) == jsonEncode(autres);

  @override
  int get hashCode => Object.hash(
    nom,
    description,
    couverture,
    versionSchema,
    modeleDepart,
    genre,
    creeLe,
    jsonEncode(typesPersonnalises),
    jsonEncode(champsPersonnalises),
    jsonEncode(typesRelation),
    jsonEncode(calendriers),
    jsonEncode(autres),
  );

  @override
  String toString() => 'ConfigCoffre($nom, v$versionSchema)';
}
