import 'package:drift/drift.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';

/// Construit le graphe à partir de l'index : nœuds = fiches, arêtes =
/// liens et relations dont la cible existe.
class GrapheRepository {
  const new(this.index);

  final IndexCoffre index;

  Future<GrapheDonnees> charger(List<ResumeFiche> fiches) async {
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
    return GrapheDonnees.construire(
      noeuds: <NoeudGraphe>[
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
      ],
      relations: <(String, String, String)>[
        for (final QueryRow r in relations)
          (r.read<String>('s'), r.read<String>('c'), r.read<String>('t')),
      ],
    );
  }
}
