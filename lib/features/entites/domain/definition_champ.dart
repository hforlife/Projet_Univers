import 'package:flutter/foundation.dart';

/// Nature d'un champ de fiche : décide du widget de saisie et de la forme
/// de la valeur dans le front-matter.
enum TypeChamp {
  /// Une ligne de texte → chaîne YAML.
  texte(code: 'texte'),

  /// Plusieurs lignes de texte → chaîne YAML.
  texteLong(code: 'texte_long'),

  /// Nombre entier ou décimal → nombre YAML.
  nombre(code: 'nombre'),

  /// Une valeur parmi [DefinitionChamp.options] → chaîne YAML.
  choix(code: 'choix'),

  /// Liste de textes libres → liste YAML.
  liste(code: 'liste'),

  /// Lien vers une fiche → `"[[Titre]]"`.
  lien(code: 'lien'),

  /// Liste de liens vers des fiches → liste de `"[[Titre]]"`.
  listeLiens(code: 'liste_liens'),

  /// Date d'un calendrier du coffre → table YAML (`DateUnivers`).
  date(code: 'date');

  new({required this.code});

  /// Valeur écrite dans `config.json` pour les champs personnalisés.
  final String code;

  /// Vrai si la valeur YAML est une liste.
  bool get estListe => this == liste || this == listeLiens;

  static TypeChamp? depuisCode(Object? code) {
    for (final TypeChamp t in TypeChamp.values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

/// Champ d'un type de fiche (schéma déclaratif).
///
/// Pour un champ natif, [libelle] est `null` : le libellé traduit vient
/// des fichiers ARB (message `champLibelle`). Un champ personnalisé porte
/// son propre libellé, saisi par l'auteur.
@immutable
class DefinitionChamp {
  const new({
    required this.cle,
    required this.type,
    this.options = const <String>[],
    this.libelle,
  });

  /// Clé YAML du champ dans le front-matter (`statut`, `age`…).
  final String cle;
  final TypeChamp type;

  /// Valeurs possibles d'un champ [TypeChamp.choix].
  final List<String> options;

  /// Libellé d'un champ personnalisé ; `null` pour un champ natif.
  final String? libelle;

  bool get estPersonnalise => libelle != null;

  /// Clés interdites pour un champ : elles sont gérées à part.
  static const Set<String> clesReservees = <String>{
    'id',
    'type',
    'titre',
    'alias',
    'aliases',
    'tags',
    'relations',
    'image',
    'galerie',
  };

  /// Forme valide d'une clé : minuscules, chiffres et `_`, commence par
  /// une lettre (portable en YAML et lisible dans Obsidian).
  static final RegExp formeCle = RegExp(r'^[a-z][a-z0-9_]*$');

  /// Clé YAML dérivée d'un libellé : « Totem sacré » → `totem_sacre`.
  /// Chaîne vide si rien d'utilisable ne reste.
  static String cleDepuisLibelle(String libelle) {
    const String avec = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
    const List<String> sans = <String>[
      'a', 'a', 'a', 'a', 'a', 'a', 'c', 'e', 'e', 'e', 'e', 'i', 'i', //
      'i', 'i', 'n', 'o', 'o', 'o', 'o', 'o', 'u', 'u', 'u', 'u', 'y', 'y',
      'oe', 'ae',
    ];
    final StringBuffer b = StringBuffer();
    for (final String c in libelle.toLowerCase().split('')) {
      final int i = avec.indexOf(c);
      b.write(i >= 0 ? sans[i] : c);
    }
    return b
        .toString()
        .replaceAll(RegExp('[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^[_0-9]+|_+$'), '');
  }

  /// Lit un champ personnalisé de `config.json` ; `null` si invalide.
  static DefinitionChamp? depuisJson(Object? brut) {
    if (brut is! Map<String, Object?>) return null;
    final Object? cle = brut['cle'];
    final Object? libelle = brut['libelle'];
    final TypeChamp? type = TypeChamp.depuisCode(brut['type']);
    if (cle is! String || !formeCle.hasMatch(cle) || type == null) return null;
    if (clesReservees.contains(cle)) return null;
    final Object? options = brut['options'];
    return DefinitionChamp(
      cle: cle,
      type: type,
      libelle: libelle is String && libelle.trim().isNotEmpty ? libelle : cle,
      options: options is List<Object?>
          ? <String>[for (final Object? o in options) ?(o is String ? o : null)]
          : const <String>[],
    );
  }

  Map<String, Object?> versJson() => <String, Object?>{
    'cle': cle,
    'libelle': libelle ?? cle,
    'type': type.code,
    if (options.isNotEmpty) 'options': options,
  };

  @override
  bool operator ==(Object other) =>
      other is DefinitionChamp &&
      other.cle == cle &&
      other.type == type &&
      other.libelle == libelle &&
      listEquals(other.options, options);

  @override
  int get hashCode => Object.hash(cle, type, libelle, Object.hashAll(options));
}
