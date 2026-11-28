import 'package:drift/drift.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';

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
