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
