import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';

/// Construit le graphe à partir de l'index : nœuds = fiches, arêtes =
/// liens et relations dont la cible existe.
class GrapheRepository {
  const new(this.index);

  final IndexCoffre index;

  /// Type des nœuds qui sont des toiles (option « toiles dans le
  /// graphe »), et préfixe de leur id.
  static const String typeToile = 'toile';
  static const String prefixeToile = 'toile:';

  /// Voisinage de la fiche [id] jusqu'à [profondeur] (1 ou 2) : la
  /// fiche, ses voisines, et (profondeur 2) les voisines de celles-ci,
  /// avec toutes les arêtes des voisines directes (pour leur degré).
  ///
  /// Ne lit que quelques lignes par les index : le graphe miniature d'une
  /// fiche n'a pas à charger les 30 000 liens d'un grand coffre (lot V3-1).
  Future<GrapheDonnees> chargerVoisinage(
    String id, {
    int profondeur = 2,
  }) async {
    final List<String> niveau1 = <String>[
      for (final QueryRow r
          in await index
              .customSelect(
                'SELECT cible_id AS v FROM liens WHERE source_id = ?1 '
                'AND cible_id IS NOT NULL '
                'UNION SELECT source_id FROM liens WHERE cible_id = ?1 '
                'UNION SELECT cible_id FROM relations WHERE source_id = ?1 '
                'AND cible_id IS NOT NULL '
                'UNION SELECT source_id FROM relations WHERE cible_id = ?1',
                variables: <Variable<Object>>[Variable<String>(id)],
              )
              .get())
        r.read<String>('v'),
    ];
    // Arêtes qui touchent la fiche ou (profondeur 2) une voisine.
    final List<String> bords = <String>[id, if (profondeur >= 2) ...niveau1];
    final List<(String, String)> liens = <(String, String)>[];
    final List<(String, String, String)> relations =
        <(String, String, String)>[];
    for (int debut = 0; debut < bords.length; debut += _lot) {
      final List<String> lot = bords.sublist(
        debut,
        math.min(debut + _lot, bords.length),
      );
      final String places = List<String>.filled(lot.length, '?').join(',');
      final List<Variable<Object>> v = <Variable<Object>>[
        for (final String x in <String>[...lot, ...lot]) Variable<String>(x),
      ];
      for (final QueryRow r
          in await index
              .customSelect(
                'SELECT DISTINCT source_id AS s, cible_id AS c FROM liens '
                'WHERE cible_id IS NOT NULL '
                'AND (source_id IN ($places) OR cible_id IN ($places))',
                variables: v,
              )
              .get()) {
        liens.add((r.read<String>('s'), r.read<String>('c')));
      }
      for (final QueryRow r
          in await index
              .customSelect(
                'SELECT source_id AS s, cible_id AS c, type_relation AS t '
                'FROM relations WHERE cible_id IS NOT NULL '
                'AND (source_id IN ($places) OR cible_id IN ($places))',
                variables: v,
              )
              .get()) {
        relations.add((
          r.read<String>('s'),
          r.read<String>('c'),
          r.read<String>('t'),
        ));
      }
    }
    // Un lien entre deux voisines est vu depuis chacune : dédoublonner.
    final Set<(String, String)> liensUniques = liens.toSet();
    final Set<(String, String, String)> relationsUniques = relations.toSet();
    final Set<String> ids = <String>{
      id,
      ...niveau1,
      if (profondeur >= 2)
        for (final (String a, String b) in liensUniques) ...<String>[a, b],
      if (profondeur >= 2)
        for (final (String a, String b, String _)
            in relationsUniques) ...<String>[a, b],
    };
    final List<String> tous = ids.toList();
    final List<NoeudGraphe> noeuds = <NoeudGraphe>[];
    for (int debut = 0; debut < tous.length; debut += _lot) {
      final List<String> lot = tous.sublist(
        debut,
        math.min(debut + _lot, tous.length),
      );
      for (final QueryRow r
          in await index
              .customSelect(
                'SELECT id, titre, type, chemin FROM entites WHERE id IN '
                '(${List<String>.filled(lot.length, '?').join(',')})',
                variables: <Variable<Object>>[
                  for (final String x in lot) Variable<String>(x),
                ],
              )
              .get()) {
        noeuds.add(
          NoeudGraphe(
            id: r.read<String>('id'),
            titre: r.read<String>('titre'),
            type: r.read<String>('type'),
            chemin: r.read<String>('chemin'),
          ),
        );
      }
    }
    return GrapheDonnees.construire(
      noeuds: noeuds,
      liens: liensUniques.toList(),
      relations: relationsUniques.toList(),
    );
  }

  /// Identifiants par requête (`IN (…)`), sous la limite de SQLite.
  static const int _lot = 400;

  /// [avecToiles] : chaque toile devient un nœud, relié aux fiches qu'elle
  /// contient et aux fiches qui la citent (`[[Nom de la toile]]`).
  Future<GrapheDonnees> charger(
    List<ResumeFiche> fiches, {
    bool avecToiles = false,
  }) async {
    final List<QueryRow> liens = await index
        .customSelect(
          'SELECT DISTINCT source_id AS s, cible_id AS c FROM liens '
          'WHERE cible_id IS NOT NULL',
        )
        .get();
    final List<QueryRow> relations = await index
        .customSelect(
          'SELECT source_id AS s, cible_id AS c, type_relation AS t '
          'FROM relations WHERE cible_id IS NOT NULL',
        )
        .get();
    final List<QueryRow> toiles = avecToiles
        ? await index.customSelect('SELECT titre, chemin FROM toiles').get()
        : const <QueryRow>[];
    final List<QueryRow> cartes = avecToiles
        ? await index
              .customSelect(
                'SELECT DISTINCT t.chemin AS t, e.entite_id AS c '
                'FROM toile_elements e JOIN toiles t ON t.id = e.toile_id '
                'WHERE e.entite_id IS NOT NULL',
              )
              .get()
        : const <QueryRow>[];
    final List<QueryRow> citations = avecToiles
        ? await index
              .customSelect(
                'SELECT DISTINCT l.source_id AS s, t.chemin AS t '
                'FROM liens l JOIN toiles t ON l.cible_id IS NULL AND '
                '(lower(l.cible_texte) = lower(t.titre) OR '
                "lower(l.cible_texte) = lower(t.titre) || '.canvas')",
              )
              .get()
        : const <QueryRow>[];
    return GrapheDonnees.construire(
      noeuds: <NoeudGraphe>[
        for (final QueryRow t in toiles)
          NoeudGraphe(
            id: '$prefixeToile${t.read<String>('chemin')}',
            titre: t.read<String>('titre'),
            type: typeToile,
            chemin: t.read<String>('chemin'),
          ),
        for (final ResumeFiche f in fiches)
          NoeudGraphe(
            id: f.id,
            titre: f.titre,
            type: f.type,
            chemin: f.chemin,
            tags: f.tags,
          ),
      ],
      liens: <(String, String)>[
        for (final QueryRow r in liens)
          (r.read<String>('s'), r.read<String>('c')),
        for (final QueryRow r in cartes)
          ('$prefixeToile${r.read<String>('t')}', r.read<String>('c')),
        for (final QueryRow r in citations)
          (r.read<String>('s'), '$prefixeToile${r.read<String>('t')}'),
      ],
      relations: <(String, String, String)>[
        for (final QueryRow r in relations)
          (r.read<String>('s'), r.read<String>('c'), r.read<String>('t')),
      ],
    );
  }
}
