import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/domain/relations_natives.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';

/// Une relation typée, écrite dans le front-matter :
///
/// ```yaml
/// relations:
///   - { type: allie_de, cible: "[[Roronoa Zoro]]" }
///   - { type: mentor_de, cible: "[[Nami]]", libelle: "depuis l'enfance" }
/// ```
@immutable
class RelationFiche {
  const new({required this.type, required this.cible, this.libelle});

  /// Code du type de relation (`allie_de`…).
  final String type;

  /// Cible telle qu'écrite (`[[Nom]]`).
  final String cible;

  /// Précision libre.
  final String? libelle;

  /// Nom de la fiche visée, sans crochets.
  String get nomCible => Wikilien.cible(cible);

  /// Lit une entrée de la liste `relations` ; `null` si incomplète.
  static RelationFiche? depuisYaml(Object? brut) {
    if (brut is! Map<String, Object?>) return null;
    final Object? type = brut['type'];
    final Object? cible = brut['cible'];
    final Object? libelle = brut['libelle'];
    if (type is! String || type.trim().isEmpty) return null;
    if (cible is! String || Wikilien.cible(cible).isEmpty) return null;
    return RelationFiche(
      type: type.trim(),
      cible: cible.trim(),
      libelle: libelle is String && libelle.trim().isNotEmpty
          ? libelle.trim()
          : null,
    );
  }

  Map<String, Object?> versYaml() => <String, Object?>{
    'type': type,
    'cible': Wikilien.envelopper(cible),
    if (libelle != null) 'libelle': libelle,
  };

  @override
  bool operator ==(Object other) =>
      other is RelationFiche &&
      other.type == type &&
      other.cible == cible &&
      other.libelle == libelle;

  @override
  int get hashCode => Object.hash(type, cible, libelle);
}

/// Type de relation du catalogue.
@immutable
class TypeRelation {
  const new({required this.code, required this.inverse, this.libelle});

  final String code;

  /// Code de l'inverse (lui-même pour une relation symétrique).
  final String inverse;

  /// Libellé d'un type personnalisé ; `null` pour un type natif (libellé
  /// traduit dans les ARB, message `relationLibelle`).
  final String? libelle;

  bool get estPersonnalise => libelle != null;
  bool get estSymetrique => inverse == code;

  @override
  bool operator ==(Object other) =>
      other is TypeRelation &&
      other.code == code &&
      other.inverse == inverse &&
      other.libelle == libelle;

  @override
  int get hashCode => Object.hash(code, inverse, libelle);
}

/// Catalogue des types de relation d'un coffre : natifs, puis
/// personnalisés (`config.json`, clé `typesRelation`).
@immutable
class CatalogueRelations {
  new depuisConfig(List<Object?> personnalises)
    : types = List<TypeRelation>.unmodifiable(_construire(personnalises));

  factory natif() => CatalogueRelations.depuisConfig(const <Object?>[]);

  final List<TypeRelation> types;

  TypeRelation? type(String code) {
    for (final TypeRelation t in types) {
      if (t.code == code) return t;
    }
    return null;
  }

  /// Code de l'inverse de [code] ; une relation inconnue est son propre
  /// inverse (affichée telle quelle des deux côtés).
  String inverseDe(String code) => type(code)?.inverse ?? code;

  /// Entrées JSON à ajouter à `config.json` pour un nouveau type
  /// [libelle] (et son inverse [libelleInverse], absent si symétrique).
  /// `null` si le code est pris ou invalide.
  List<Map<String, Object?>>? nouveauType(
    String libelle, {
    String? libelleInverse,
  }) {
    final String code = DefinitionChamp.cleDepuisLibelle(libelle);
    if (code.isEmpty || type(code) != null) return null;
    final String inv = libelleInverse == null || libelleInverse.trim().isEmpty
        ? code
        : DefinitionChamp.cleDepuisLibelle(libelleInverse);
    if (inv.isEmpty || (inv != code && type(inv) != null)) return null;
    return <Map<String, Object?>>[
      <String, Object?>{
        'code': code,
        'libelle': libelle.trim(),
        'inverse': inv,
      },
      if (inv != code)
        <String, Object?>{
          'code': inv,
          'libelle': libelleInverse!.trim(),
          'inverse': code,
        },
    ];
  }

  static List<TypeRelation> _construire(List<Object?> personnalises) {
    final List<TypeRelation> liste = <TypeRelation>[
      for (final (String code, String _, String inverse) in relationsNatives)
        TypeRelation(code: code, inverse: inverse),
    ];
    for (final Object? brut in personnalises) {
      if (brut is! Map<String, Object?>) continue;
      final Object? code = brut['code'];
      final Object? libelle = brut['libelle'];
      final Object? inverse = brut['inverse'];
      if (code is! String || !DefinitionChamp.formeCle.hasMatch(code)) continue;
      if (liste.any((TypeRelation t) => t.code == code)) continue;
      liste.add(
        TypeRelation(
          code: code,
          libelle: libelle is String && libelle.trim().isNotEmpty
              ? libelle.trim()
              : code,
          inverse:
              inverse is String && DefinitionChamp.formeCle.hasMatch(inverse)
              ? inverse
              : code,
        ),
      );
    }
    return liste;
  }
}
