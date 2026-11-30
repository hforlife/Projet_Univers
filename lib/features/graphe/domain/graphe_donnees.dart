import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/tags/domain/arbre_tags.dart';

/// Nature d'une arête : wikilink dans le texte, ou relation typée.
enum GenreArete { lien, relation }

/// Une fiche dans le graphe.
@immutable
class NoeudGraphe {
  const new({
    required this.id,
    required this.titre,
    required this.type,
    required this.chemin,
    this.tags = const <String>[],
  });

  final String id;
  final String titre;
  final String type;
  final String chemin;
  final List<String> tags;
}

/// Une arête entre deux fiches (indices dans [GrapheDonnees.noeuds]).
///
/// Plusieurs liens entre les deux mêmes fiches sont fusionnés en une
/// arête de [poids] plus grand ; une relation typée reste distincte d'un
/// simple lien (style différent).
@immutable
class AreteGraphe {
  const new({
    required this.source,
    required this.cible,
    required this.genre,
    this.typeRelation,
    this.poids = 1,
  });

  final int source;
  final int cible;
  final GenreArete genre;

  /// Code de la relation (`allie_de`…) pour [GenreArete.relation].
  final String? typeRelation;
  final int poids;

  /// Clé de style : `lien`, ou le code de la relation.
  String get style => typeRelation ?? 'lien';
}

/// Filtres du graphe. Un ensemble vide signifie « tout ».
@immutable
class FiltreGraphe {
  const new({
    this.types = const <String>{},
    this.tags = const <String>{},
    this.relations = const <String>{},
    this.liens = true,
  });

  final Set<String> types;

  /// Tags retenus (un tag retient aussi ses sous-tags).
  final Set<String> tags;

  /// Types de relation retenus.
  final Set<String> relations;

  /// Afficher les simples wikilinks.
  final bool liens;

  bool get estVide =>
      types.isEmpty && tags.isEmpty && relations.isEmpty && liens;

  FiltreGraphe copyWith({
    Set<String>? types,
    Set<String>? tags,
    Set<String>? relations,
    bool? liens,
  }) => FiltreGraphe(
    types: types ?? this.types,
    tags: tags ?? this.tags,
    relations: relations ?? this.relations,
    liens: liens ?? this.liens,
  );

  @override
  bool operator ==(Object other) =>
      other is FiltreGraphe &&
      setEquals(other.types, types) &&
      setEquals(other.tags, tags) &&
      setEquals(other.relations, relations) &&
      other.liens == liens;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(types),
    Object.hashAllUnordered(tags),
    Object.hashAllUnordered(relations),
    liens,
  );
}

/// Graphe des fiches : nœuds, arêtes et degré de chaque nœud.
@immutable
class GrapheDonnees {
  new brut({
    required List<NoeudGraphe> noeuds,
    required List<AreteGraphe> aretes,
  }) : noeuds = List<NoeudGraphe>.unmodifiable(noeuds),
       aretes = List<AreteGraphe>.unmodifiable(aretes),
       degres = _degres(noeuds.length, aretes),
       _indices = <String, int>{
         for (int i = 0; i < noeuds.length; i++) noeuds[i].id: i,
       };

  /// Construit le graphe à partir de paires (id source, id cible) :
  /// boucles retirées, doublons fusionnés, arêtes vers des fiches absentes
  /// ignorées.
  factory construire({
    required List<NoeudGraphe> noeuds,
    required List<(String, String)> liens,
    required List<(String, String, String)> relations,
  }) {
    final Map<String, int> indices = <String, int>{
      for (int i = 0; i < noeuds.length; i++) noeuds[i].id: i,
    };
    // Clé non orientée : (min, max, style).
    final Map<(int, int, String), int> poids = <(int, int, String), int>{};
    void ajouter(String a, String b, String style) {
      final int? ia = indices[a];
      final int? ib = indices[b];
      if (ia == null || ib == null || ia == ib) return;
      final (int, int, String) cle = ia < ib
          ? (ia, ib, style)
          : (ib, ia, style);
      poids[cle] = (poids[cle] ?? 0) + 1;
    }

    for (final (String a, String b) in liens) {
      ajouter(a, b, 'lien');
    }
    for (final (String a, String b, String type) in relations) {
      ajouter(a, b, 'r:$type');
    }
    return GrapheDonnees.brut(
      noeuds: noeuds,
      aretes: <AreteGraphe>[
        for (final MapEntry<(int, int, String), int> e in poids.entries)
          AreteGraphe(
            source: e.key.$1,
            cible: e.key.$2,
            genre: e.key.$3 == 'lien' ? GenreArete.lien : GenreArete.relation,
            typeRelation: e.key.$3 == 'lien' ? null : e.key.$3.substring(2),
            poids: e.value,
          ),
      ],
    );
  }

  factory vide() => GrapheDonnees.brut(
    noeuds: const <NoeudGraphe>[],
    aretes: const <AreteGraphe>[],
  );

  final List<NoeudGraphe> noeuds;
  final List<AreteGraphe> aretes;

  /// Nombre d'arêtes de chaque nœud.
  final List<int> degres;

  final Map<String, int> _indices;

  int? indiceDe(String id) => _indices[id];

  /// Types de relation présents (pour la légende et les filtres).
  Set<String> get typesRelation => <String>{
    for (final AreteGraphe a in aretes) ?a.typeRelation,
  };

  static List<int> _degres(int n, List<AreteGraphe> aretes) {
    final List<int> d = List<int>.filled(n, 0);
    for (final AreteGraphe a in aretes) {
      d[a.source]++;
      d[a.cible]++;
    }
    return List<int>.unmodifiable(d);
  }

  /// Sous-graphe des nœuds retenus par [garder] (indices renumérotés).
  GrapheDonnees _sous(
    bool Function(int i) garder, {
    bool Function(AreteGraphe a)? areteGardee,
  }) {
    final List<int> nouveaux = List<int>.filled(noeuds.length, -1);
    final List<NoeudGraphe> retenus = <NoeudGraphe>[];
    for (int i = 0; i < noeuds.length; i++) {
      if (garder(i)) {
        nouveaux[i] = retenus.length;
        retenus.add(noeuds[i]);
      }
    }
    return GrapheDonnees.brut(
      noeuds: retenus,
      aretes: <AreteGraphe>[
        for (final AreteGraphe a in aretes)
          if (nouveaux[a.source] >= 0 &&
              nouveaux[a.cible] >= 0 &&
              (areteGardee?.call(a) ?? true))
            AreteGraphe(
              source: nouveaux[a.source],
              cible: nouveaux[a.cible],
              genre: a.genre,
              typeRelation: a.typeRelation,
              poids: a.poids,
            ),
      ],
    );
  }

  /// Applique [filtre] : nœuds par type et tag, arêtes par genre et type.
  GrapheDonnees filtrer(FiltreGraphe filtre) {
    if (filtre.estVide) return this;
    bool areteOk(AreteGraphe a) => switch (a.genre) {
      GenreArete.lien => filtre.liens,
      GenreArete.relation =>
        filtre.relations.isEmpty || filtre.relations.contains(a.typeRelation),
    };
    return _sous((int i) {
      final NoeudGraphe n = noeuds[i];
      if (filtre.types.isNotEmpty && !filtre.types.contains(n.type)) {
        return false;
      }
      if (filtre.tags.isNotEmpty &&
          !n.tags.any(
            (String t) =>
                filtre.tags.any((String f) => ArbreTags.correspond(t, f)),
          )) {
        return false;
      }
      return true;
    }, areteGardee: areteOk);
  }

  /// Voisinage de [centre] jusqu'à [profondeur] sauts (arêtes non
  /// orientées). Graphe vide si le centre est absent.
  GrapheDonnees local(String centre, int profondeur) {
    final int? depart = indiceDe(centre);
    if (depart == null) return GrapheDonnees.vide();
    final List<List<int>> voisins = <List<int>>[
      for (int i = 0; i < noeuds.length; i++) <int>[],
    ];
    for (final AreteGraphe a in aretes) {
      voisins[a.source].add(a.cible);
      voisins[a.cible].add(a.source);
    }
    final List<int> distance = List<int>.filled(noeuds.length, -1);
    distance[depart] = 0;
    final Queue<int> file = Queue<int>()..add(depart);
    while (file.isNotEmpty) {
      final int i = file.removeFirst();
      if (distance[i] >= profondeur) continue;
      for (final int v in voisins[i]) {
        if (distance[v] < 0) {
          distance[v] = distance[i] + 1;
          file.add(v);
        }
      }
    }
    return _sous((int i) => distance[i] >= 0);
  }

  /// Garde au plus [maximum] nœuds : [centre] (s'il est donné) puis les
  /// plus connectés. Un graphe plus petit est renvoyé tel quel.
  GrapheDonnees plafonner(int maximum, {String? centre}) {
    if (noeuds.length <= maximum) return this;
    final List<int> ordre = <int>[for (int i = 0; i < noeuds.length; i++) i]
      ..sort((int a, int b) {
        final int c = degres[b].compareTo(degres[a]);
        return c != 0 ? c : a.compareTo(b);
      });
    final int? ic = centre == null ? null : indiceDe(centre);
    final Set<int> gardes = <int>{
      ?ic,
      ...ordre.take(ic == null ? maximum : maximum - 1),
    };
    return _sous(gardes.contains);
  }

  /// Sans les fiches qui n'ont aucun lien.
  GrapheDonnees sansOrphelins() => _sous((int i) => degres[i] > 0);

  /// Seulement les fiches dont l'id est dans [ids].
  GrapheDonnees garder(Set<String> ids) =>
      _sous((int i) => ids.contains(noeuds[i].id));

  List<List<int>> _voisins() {
    final List<List<int>> v = <List<int>>[
      for (int i = 0; i < noeuds.length; i++) <int>[],
    ];
    for (final AreteGraphe a in aretes) {
      v[a.source].add(a.cible);
      v[a.cible].add(a.source);
    }
    return v;
  }

  /// Plus court chemin (en nombre de liens, sans tenir compte du sens)
  /// de [de] à [vers] : la suite des indices, ou `null` s'ils ne sont
  /// pas reliés.
  List<int>? cheminLePlusCourt(int de, int vers) {
    if (de == vers) return <int>[de];
    final List<List<int>> voisins = _voisins();
    final List<int> precedent = List<int>.filled(noeuds.length, -1);
    precedent[de] = de;
    final Queue<int> file = Queue<int>()..add(de);
    while (file.isNotEmpty) {
      final int i = file.removeFirst();
      for (final int v in voisins[i]) {
        if (precedent[v] >= 0) continue;
        precedent[v] = i;
        if (v == vers) {
          final List<int> chemin = <int>[v];
          int x = v;
          while (x != de) {
            x = precedent[x];
            chemin.add(x);
          }
          return chemin.reversed.toList();
        }
        file.add(v);
      }
    }
    return null;
  }

  /// Groupes « faction » : chaque nœud d'un type de [typesGroupes] avec
  /// ses voisins d'autres types (ses membres), du plus grand au plus
  /// petit. Une fiche liée à plusieurs groupes va au plus grand.
  List<(int, List<int>)> groupes(Set<String> typesGroupes) {
    final List<List<int>> voisins = _voisins();
    final List<(int, List<int>)> brut =
        <(int, List<int>)>[
          for (int i = 0; i < noeuds.length; i++)
            if (typesGroupes.contains(noeuds[i].type))
              (
                i,
                <int>[
                  for (final int v in voisins[i].toSet())
                    if (!typesGroupes.contains(noeuds[v].type)) v,
                ],
              ),
        ]..sort(
          ((int, List<int>) a, (int, List<int>) b) =>
              b.$2.length.compareTo(a.$2.length),
        );
    final Set<int> pris = <int>{};
    return <(int, List<int>)>[
      for (final (int f, List<int> membres) in brut)
        (
          f,
          <int>[
            for (final int m in membres)
              if (pris.add(m)) m,
          ],
        ),
    ];
  }
}
