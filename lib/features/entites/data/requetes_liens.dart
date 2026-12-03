import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:projet_univers/features/coffres/data/index/flux_index.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';

/// Lectures de l'index pour les panneaux de liens et l'autocomplétion.
class RequetesLiens {
  const new(this.index);

  final IndexCoffre index;

  /// Fiches qui pointent vers [id] par des liens, avec leur nombre.
  /// Les liens d'une fiche vers elle-même sont exclus.
  Stream<List<Retrolien>> retroliens(String id) => index
      .customSelect(
        'SELECT e.id AS id, e.titre AS titre, e.chemin AS chemin, '
        'COUNT(*) AS nombre FROM liens l JOIN entites e ON e.id = l.source_id '
        'WHERE l.cible_id = ? AND l.source_id <> ? '
        'GROUP BY e.id ORDER BY e.titre COLLATE NOCASE',
        variables: <Variable<Object>>[
          Variable<String>(id),
          Variable<String>(id),
        ],
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.liens,
          index.entites,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> lignes) => <Retrolien>[
          for (final QueryRow r in lignes)
            Retrolien(
              sourceId: r.read<String>('id'),
              titre: r.read<String>('titre'),
              chemin: r.read<String>('chemin'),
              nombre: r.read<int>('nombre'),
            ),
        ],
      );

  /// Relations déclarées par d'autres fiches vers [id].
  Stream<List<RelationEntrante>> relationsEntrantes(String id) => index
      .customSelect(
        'SELECT e.id AS id, e.titre AS titre, e.chemin AS chemin, '
        'r.type_relation AS type, r.libelle AS libelle '
        'FROM relations r JOIN entites e ON e.id = r.source_id '
        'WHERE r.cible_id = ? AND r.source_id <> ? '
        'ORDER BY e.titre COLLATE NOCASE',
        variables: <Variable<Object>>[
          Variable<String>(id),
          Variable<String>(id),
        ],
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.relations,
          index.entites,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> lignes) => <RelationEntrante>[
          for (final QueryRow r in lignes)
            RelationEntrante(
              sourceId: r.read<String>('id'),
              titre: r.read<String>('titre'),
              chemin: r.read<String>('chemin'),
              type: r.read<String>('type'),
              libelle: r.readNullable<String>('libelle'),
            ),
        ],
      );

  /// Séparateur des tags dans `group_concat` (caractère de contrôle,
  /// jamais présent dans un tag).
  static const String _sep = '\u001F';

  /// Toutes les fiches indexées avec leurs tags, triées par titre.
  Stream<List<ResumeFiche>> fiches() => index
      .customSelect(
        'SELECT e.id AS id, e.type AS type, e.titre AS titre, '
        'e.chemin AS chemin, e.modifie_le AS modifie_le, '
        "group_concat(t.chemin, '$_sep') AS tags "
        'FROM entites e '
        'LEFT JOIN entite_tags et ON et.entite_id = e.id '
        'LEFT JOIN tags t ON t.id = et.tag_id '
        'GROUP BY e.id ORDER BY e.titre COLLATE NOCASE',
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.entites,
          index.entiteTags,
          index.tags,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> lignes) => <ResumeFiche>[
          for (final QueryRow r in lignes)
            ResumeFiche(
              id: r.read<String>('id'),
              type: r.read<String>('type'),
              titre: r.read<String>('titre'),
              chemin: r.read<String>('chemin'),
              modifieLe: r.read<DateTime>('modifie_le'),
              tags:
                  (r.readNullable<String>('tags') ?? '')
                      .split(_sep)
                      .where((String t) => t.isNotEmpty)
                      .toList()
                    ..sort(),
            ),
        ],
      );

  /// Toutes les fiches avec leurs champs, leur nombre de liens (dans
  /// les deux sens) et la taille de leur texte : la vue d'ensemble.
  Stream<List<FicheDetaillee>> fichesDetaillees() => index
      .customSelect(
        // Agrégats calculés UNE fois chacun (CTE matérialisées), puis
        // joints : des sous-requêtes par fiche relisaient toute la table
        // `recherche` (FTS5, `entite_id` non indexé) pour chaque fiche,
        // soit 88 s sur 10 000 fiches.
        'WITH '
        'tailles AS MATERIALIZED (SELECT entite_id AS id, '
        'length(contenu) AS taille FROM ${IndexCoffre.tableRecherche}), '
        'degres AS MATERIALIZED (SELECT id, SUM(n) AS n FROM ( '
        'SELECT source_id AS id, COUNT(*) AS n FROM liens '
        'WHERE cible_id IS NOT NULL AND cible_id <> source_id '
        'GROUP BY source_id '
        'UNION ALL SELECT cible_id, COUNT(*) FROM liens '
        'WHERE cible_id IS NOT NULL AND source_id <> cible_id '
        'GROUP BY cible_id '
        'UNION ALL SELECT source_id, COUNT(*) FROM relations '
        'WHERE cible_id IS NOT NULL GROUP BY source_id '
        'UNION ALL SELECT cible_id, COUNT(*) FROM relations '
        'WHERE cible_id IS NOT NULL GROUP BY cible_id '
        ') GROUP BY id), '
        'etiquettes AS MATERIALIZED (SELECT et.entite_id AS id, '
        "group_concat(t.chemin, '$_sep') AS tags FROM entite_tags et "
        'JOIN tags t ON t.id = et.tag_id GROUP BY et.entite_id) '
        'SELECT e.id AS id, e.type AS type, e.titre AS titre, '
        'e.chemin AS chemin, e.modifie_le AS modifie_le, e.champs AS champs, '
        'g.tags AS tags, COALESCE(d.n, 0) AS liens, ta.taille AS taille '
        'FROM entites e '
        'LEFT JOIN etiquettes g ON g.id = e.id '
        'LEFT JOIN degres d ON d.id = e.id '
        'LEFT JOIN tailles ta ON ta.id = e.id '
        'ORDER BY e.titre COLLATE NOCASE',
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.entites,
          index.entiteTags,
          index.tags,
          index.liens,
          index.relations,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> lignes) => <FicheDetaillee>[
          for (final QueryRow r in lignes)
            FicheDetaillee(
              resume: ResumeFiche(
                id: r.read<String>('id'),
                type: r.read<String>('type'),
                titre: r.read<String>('titre'),
                chemin: r.read<String>('chemin'),
                modifieLe: r.read<DateTime>('modifie_le'),
                tags:
                    (r.readNullable<String>('tags') ?? '')
                        .split(_sep)
                        .where((String t) => t.isNotEmpty)
                        .toList()
                      ..sort(),
              ),
              champs: switch (jsonDecode(r.read<String>('champs'))) {
                final Map<String, Object?> m => m,
                _ => const <String, Object?>{},
              },
              liens: r.read<int>('liens'),
              taille: r.readNullable<int>('taille') ?? 0,
            ),
        ],
      );

  /// Nombre de liens et de relations qui ne mènent à aucune fiche.
  Stream<int> liensCasses() => index
      .customSelect(
        // Un lien vers une toile ([[Alliances]], [[Alliances.canvas]])
        // n'est pas cassé.
        'SELECT (SELECT COUNT(*) FROM liens WHERE cible_id IS NULL '
        'AND lower(cible_texte) NOT IN (SELECT lower(titre) FROM toiles '
        "UNION SELECT lower(titre) || '.canvas' FROM toiles)) + "
        '(SELECT COUNT(*) FROM relations WHERE cible_id IS NULL) AS n',
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.liens,
          index.relations,
          index.toiles,
        },
      )
      .watchSingle()
      .sansPause()
      .map((QueryRow r) => r.read<int>('n'));

  /// Fiches qui contiennent au moins un lien ou une relation vers une
  /// fiche absente (panneau « Santé de l'univers »).
  Stream<Set<String>> fichesAvecLiensCasses() => index
      .customSelect(
        'SELECT source_id AS id FROM liens WHERE cible_id IS NULL '
        'AND lower(cible_texte) NOT IN (SELECT lower(titre) FROM toiles '
        "UNION SELECT lower(titre) || '.canvas' FROM toiles) "
        'UNION SELECT source_id FROM relations WHERE cible_id IS NULL',
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.liens,
          index.relations,
          index.toiles,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> l) => <String>{
          for (final QueryRow r in l) r.read<String>('id'),
        },
      );

  /// Titres et alias de toutes les fiches (autocomplétion, liens cassés).
  Stream<List<NomFiche>> noms() => index
      .customSelect(
        'SELECT e.titre AS nom, e.titre AS titre, e.chemin AS chemin, '
        '0 AS alias FROM entites e '
        'UNION ALL SELECT a.alias, e.titre, e.chemin, 1 '
        'FROM alias a JOIN entites e ON e.id = a.entite_id',
        readsFrom: <ResultSetImplementation<Object, Object?>>{
          index.entites,
          index.aliasEntites,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> lignes) => <NomFiche>[
          for (final QueryRow r in lignes)
            NomFiche(
              nom: r.read<String>('nom'),
              titre: r.read<String>('titre'),
              chemin: r.read<String>('chemin'),
              estAlias: r.read<int>('alias') == 1,
            ),
        ],
      );
}
