import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/entites/domain/relation.dart';

/// Clés du front-matter gérées à part du schéma des types.
abstract final class ClesFiche {
  static const String id = 'id';
  static const String type = 'type';
  static const String titre = 'titre';
  static const String alias = 'alias';

  /// Clé standard d'Obsidian, respectée si la fiche l'utilise déjà.
  static const String aliasObsidian = 'aliases';
  static const String tags = 'tags';
  static const String relations = 'relations';
  static const String image = 'image';
  static const String galerie = 'galerie';

  /// Ordre des clés d'une NOUVELLE fiche ; les autres suivent, puis
  /// [finales].
  static const List<String> premieres = <String>[id, type, titre, alias];
  static const List<String> finales = <String>[image, galerie, tags];
}

/// Version d'origine d'une fiche lue sur le disque, pour réécrire le
/// fichier sans perte (voir `SerialiseurFiche`).
@immutable
class SourceFiche {
  const new({
    required this.texte,
    required this.donnees,
    required this.corps,
    this.frontMatter,
  });

  /// Texte complet du fichier, tel que lu.
  final String texte;

  /// Front-matter brut (entre les `---`), `null` s'il n'y en avait pas.
  final String? frontMatter;

  /// Front-matter lu, en valeurs Dart simples.
  final Map<String, Object?> donnees;

  /// Corps Markdown d'origine.
  final String corps;
}

/// Une fiche : front-matter YAML + corps Markdown.
///
/// [donnees] contient TOUT le front-matter (clés connues, champs du
/// schéma, clés inconnues ajoutées dans Obsidian…) dans l'ordre du
/// fichier. Les accesseurs typés ([titre], [alias], [tags]…) ne font que
/// lire et écrire dans cette table : rien n'est jamais perdu.
@immutable
class Entite {
  const new({required this.donnees, this.corps = '', this.chemin, this.source});

  static const DeepCollectionEquality _egalite = DeepCollectionEquality();

  /// Front-matter, en valeurs Dart simples (String, num, bool, null,
  /// List, `Map<String, Object?>`).
  final Map<String, Object?> donnees;

  /// Corps Markdown (après le front-matter).
  final String corps;

  /// Chemin relatif à la racine du coffre (séparateurs `/`), `null` tant
  /// que la fiche n'a pas été enregistrée.
  final String? chemin;

  /// Version lue sur le disque, `null` pour une fiche neuve.
  final SourceFiche? source;

  String? get id => _texte(donnees[ClesFiche.id]);

  /// Code de type tel qu'écrit (`null` si absent : fiche Obsidian).
  String? get codeType => _texte(donnees[ClesFiche.type]);

  /// Titre : champ `titre`, sinon nom du fichier (fiche Obsidian).
  String get titre => _texte(donnees[ClesFiche.titre]) ?? titreDuFichier ?? '';

  String? get titreDuFichier {
    final String? c = chemin;
    return c == null ? null : p.posix.basenameWithoutExtension(c);
  }

  /// Clé utilisée pour les alias : `aliases` si la fiche l'emploie déjà
  /// (convention Obsidian), sinon `alias`.
  String get cleAlias =>
      donnees.containsKey(ClesFiche.aliasObsidian) &&
          !donnees.containsKey(ClesFiche.alias)
      ? ClesFiche.aliasObsidian
      : ClesFiche.alias;

  List<String> get alias => _liste(donnees[cleAlias]);

  /// Tags sans `#`. Accepte une liste ou une chaîne « a, b » / « a b »
  /// (deux formes rencontrées dans les coffres Obsidian).
  List<String> get tags => <String>[
    for (final String t in _liste(donnees[ClesFiche.tags], separateurs: true))
      if (t.replaceFirst(RegExp('^#'), '') case final String n
          when n.isNotEmpty)
        n,
  ];

  /// Image principale, chemin relatif au coffre.
  String? get image => _texte(donnees[ClesFiche.image]);

  List<String> get galerie => _liste(donnees[ClesFiche.galerie]);

  /// Relations typées (clé `relations`). Les entrées incomplètes sont
  /// ignorées ici mais conservées dans le fichier.
  List<RelationFiche> get relations {
    final Object? brut = donnees[ClesFiche.relations];
    if (brut is! List<Object?>) return const <RelationFiche>[];
    return <RelationFiche>[
      for (final Object? e in brut) ?RelationFiche.depuisYaml(e),
    ];
  }

  /// Remplace les relations. Les entrées illisibles d'origine (écrites à
  /// la main) sont gardées en fin de liste : rien n'est perdu.
  Entite avecRelations(List<RelationFiche> nouvelles) {
    final Object? brut = donnees[ClesFiche.relations];
    final List<Object?> illisibles = <Object?>[
      if (brut is List<Object?>)
        for (final Object? e in brut)
          if (RelationFiche.depuisYaml(e) == null) e,
    ];
    final List<Object?> valeur = <Object?>[
      for (final RelationFiche r in nouvelles) r.versYaml(),
      ...illisibles,
    ];
    final List<RelationFiche> actuelles = relations;
    if (listEquals(actuelles, nouvelles)) return this;
    return avecValeur(ClesFiche.relations, valeur);
  }

  /// Valeur brute d'un champ.
  Object? valeur(String cle) => donnees[cle];

  /// Copie où [cle] vaut [valeur]. Une valeur vide (`null`, chaîne
  /// blanche, liste vide) RETIRE la clé : pas de champs vides parasites.
  /// Une clé existante garde sa place dans le front-matter.
  Entite avecValeur(String cle, Object? valeur) {
    final Map<String, Object?> copie = <String, Object?>{...donnees};
    if (_estVide(valeur)) {
      copie.remove(cle);
    } else {
      copie[cle] = valeur;
    }
    return _avecDonnees(copie);
  }

  /// Titre ; n'ajoute pas de clé `titre` s'il est égal au nom du fichier
  /// et que la fiche n'en avait pas (fiche Obsidian intacte).
  Entite avecTitre(String nouveau) {
    final String t = nouveau.trim();
    if (!donnees.containsKey(ClesFiche.titre) && t == titreDuFichier) {
      return this;
    }
    return avecValeur(ClesFiche.titre, t);
  }

  Entite avecAlias(List<String> valeurs) =>
      _siDifferent(cleAlias, alias, _nettoyer(valeurs));

  Entite avecTags(List<String> valeurs) => _siDifferent(
    ClesFiche.tags,
    tags,
    _nettoyer(<String>[
      for (final String v in valeurs) v.replaceFirst('#', ''),
    ]),
  );

  Entite avecImage(String? chemin) => avecValeur(ClesFiche.image, chemin);

  Entite avecGalerie(List<String> chemins) =>
      _siDifferent(ClesFiche.galerie, galerie, _nettoyer(chemins));

  Entite avecCorps(String nouveau) =>
      Entite(donnees: donnees, corps: nouveau, chemin: chemin, source: source);

  Entite avecChemin(String? nouveau) =>
      Entite(donnees: donnees, corps: corps, chemin: nouveau, source: source);

  Entite avecSource(SourceFiche? nouvelle) =>
      Entite(donnees: donnees, corps: corps, chemin: chemin, source: nouvelle);

  /// Vrai si la fiche diffère de sa version sur le disque.
  bool get estModifiee {
    final SourceFiche? s = source;
    return s == null ||
        s.corps != corps ||
        !_egalite.equals(s.donnees, donnees);
  }

  /// Valeurs égales au sens « contenu » (listes, maps imbriquées).
  static bool valeursEgales(Object? a, Object? b) => _egalite.equals(a, b);

  /// Copie avec un front-matter entièrement remplacé (annulation d'une
  /// modification groupée) ; le texte est gardé.
  Entite avecDonnees(Map<String, Object?> nouvelles) =>
      _avecDonnees(<String, Object?>{...nouvelles});

  Entite _avecDonnees(Map<String, Object?> nouvelles) =>
      Entite(donnees: nouvelles, corps: corps, chemin: chemin, source: source);

  /// N'écrit la clé que si la valeur LUE change : une forme originale
  /// (chaîne « a, b » pour les tags) est conservée si rien ne change.
  Entite _siDifferent(String cle, List<String> actuel, List<String> nouveau) {
    if (listEquals(actuel, nouveau)) return this;
    return avecValeur(cle, nouveau);
  }

  static List<String> _nettoyer(List<String> valeurs) {
    final Set<String> vus = <String>{};
    return <String>[
      for (final String v in valeurs)
        if (v.trim() case final String t when t.isNotEmpty && vus.add(t)) t,
    ];
  }

  static bool _estVide(Object? v) => switch (v) {
    null => true,
    final String s => s.trim().isEmpty,
    final List<Object?> l => l.isEmpty,
    final Map<Object?, Object?> m => m.isEmpty,
    _ => false,
  };

  static String? _texte(Object? v) => switch (v) {
    null => null,
    final String s when s.trim().isEmpty => null,
    final String s => s.trim(),
    // Un titre ou un id numérique écrit à la main reste utilisable.
    final num n => '$n',
    _ => null,
  };

  static List<String> _liste(Object? v, {bool separateurs = false}) =>
      switch (v) {
        null => const <String>[],
        final List<Object?> l => <String>[
          for (final Object? e in l)
            if (_texte(e) case final String t) t,
        ],
        final String s =>
          separateurs
              ? s
                    .split(RegExp(r'[,\s]+'))
                    .where((String t) => t.isNotEmpty)
                    .toList()
              : <String>[if (s.trim().isNotEmpty) s.trim()],
        _ => const <String>[],
      };

  @override
  bool operator ==(Object other) =>
      other is Entite &&
      other.corps == corps &&
      other.chemin == chemin &&
      _egalite.equals(other.donnees, donnees);

  @override
  int get hashCode => Object.hash(corps, chemin, _egalite.hash(donnees));

  @override
  String toString() => 'Entite($titre, $chemin)';
}
