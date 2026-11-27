import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/schemas_natifs.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Tous les types de fiches d'un coffre : les huit natifs, enrichis des
/// champs personnalisés, puis les types personnalisés.
///
/// Construit à partir des valeurs brutes de `config.json` :
///
/// ```json
/// "typesPersonnalises": [
///   {"code": "dynastie", "libelle": "Dynastie", "dossier": "Dynasties",
///    "champs": [{"cle": "fondateur", "libelle": "Fondateur", "type": "lien"}]}
/// ],
/// "champsPersonnalises": {
///   "personnage": [{"cle": "totem", "libelle": "Totem", "type": "texte"}]
/// }
/// ```
///
/// Les entrées invalides sont ignorées (jamais supprimées du fichier).
@immutable
class RegistreTypes {
  new depuisConfig({
    List<Object?> typesPersonnalises = const <Object?>[],
    Map<String, Object?> champsPersonnalises = const <String, Object?>{},
  }) : types = List<TypeFiche>.unmodifiable(
         _construire(typesPersonnalises, champsPersonnalises),
       );

  /// Registre sans personnalisation.
  factory natif() => RegistreTypes.depuisConfig();

  final List<TypeFiche> types;

  /// Type de code [code], ou `null` s'il est inconnu.
  TypeFiche? type(String code) {
    for (final TypeFiche t in types) {
      if (t.code == code) return t;
    }
    return null;
  }

  /// Type d'une fiche : son code s'il est connu, sinon le type natif dont
  /// le dossier correspond (fiche Obsidian sans `type:`), sinon note.
  TypeFiche typePourFiche({String? code, String? cheminRelatif}) {
    final TypeFiche? connu = code == null ? null : type(code.trim());
    if (connu != null) return connu;
    final String premierDossier = (cheminRelatif ?? '').split('/').first;
    for (final TypeFiche t in types) {
      if (t.dossier == premierDossier) return t;
    }
    return type(TypeEntite.note.code)!;
  }

  static final RegExp _formeCodeType = RegExp(r'^[a-z][a-z0-9_]*$');

  /// Vrai si [code] peut servir de code pour un nouveau type.
  bool codeTypeDisponible(String code) =>
      _formeCodeType.hasMatch(code) && type(code) == null;

  static List<TypeFiche> _construire(
    List<Object?> typesPersonnalises,
    Map<String, Object?> champsPersonnalises,
  ) {
    List<DefinitionChamp> champsPerso(String code, Set<String> exclus) {
      final Object? brut = champsPersonnalises[code];
      if (brut is! List<Object?>) return const <DefinitionChamp>[];
      final Set<String> vus = <String>{...exclus};
      return <DefinitionChamp>[
        for (final Object? e in brut)
          if (DefinitionChamp.depuisJson(e) case final DefinitionChamp c
              when vus.add(c.cle))
            c,
      ];
    }

    final List<TypeFiche> resultat = <TypeFiche>[];
    for (final TypeFiche natif in SchemasNatifs.tous) {
      final Set<String> cles = <String>{
        for (final DefinitionChamp c in natif.champs) c.cle,
      };
      resultat.add(
        natif.avecChamps(<DefinitionChamp>[
          ...natif.champs,
          ...champsPerso(natif.code, cles),
        ]),
      );
    }

    for (final Object? brut in typesPersonnalises) {
      if (brut is! Map<String, Object?>) continue;
      final Object? code = brut['code'];
      final Object? libelle = brut['libelle'];
      final Object? dossier = brut['dossier'];
      if (code is! String || !_formeCodeType.hasMatch(code)) continue;
      if (resultat.any((TypeFiche t) => t.code == code)) continue;
      final Object? champsBruts = brut['champs'];
      final Set<String> vus = <String>{};
      final List<DefinitionChamp> champs = <DefinitionChamp>[
        if (champsBruts is List<Object?>)
          for (final Object? e in champsBruts)
            if (DefinitionChamp.depuisJson(e) case final DefinitionChamp c
                when vus.add(c.cle))
              c,
        ...champsPerso(code, vus),
      ];
      resultat.add(
        TypeFiche(
          code: code,
          libelle: libelle is String && libelle.trim().isNotEmpty
              ? libelle
              : code,
          dossier: dossier is String && dossier.trim().isNotEmpty
              ? dossier
              : code,
          champs: champs,
        ),
      );
    }
    return resultat;
  }
}
