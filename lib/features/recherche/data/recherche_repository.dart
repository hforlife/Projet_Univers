import 'package:drift/drift.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/recherche/domain/resultat_recherche.dart';

/// Recherche plein texte dans l'index (table FTS5 `recherche`).
class RechercheRepository {
  const new(this.index);

  final IndexCoffre index;

  /// Poids bm25 des colonnes (entite_id, titre, contenu, champs) : un mot
  /// trouvé dans le titre compte bien plus que dans le texte.
  static const String _poids = '0.0, 10.0, 1.0, 3.0';

  /// Type des résultats qui sont des toiles.
  static const String typeToile = 'toile';

  /// Nombre de mots autour des termes dans un extrait.
  static const int _motsExtrait = 14;

  /// Fiches qui contiennent tous les mots de [saisie] (en préfixe), les
  /// plus pertinentes d'abord.
  Future<List<ResultatRecherche>> rechercher(
    String saisie, {
    int limite = 50,
  }) async {
    final String? requete = RequeteFts.depuisSaisie(saisie);
    if (requete == null) return const <ResultatRecherche>[];
    const String d = Surlignage.debut;
    const String f = Surlignage.fin;
    const String t = IndexCoffre.tableRecherche;
    // 1. Les meilleurs scores seulement (calcul léger) ; 2. extraits et
    //    surlignage pour CES fiches uniquement : snippet() est coûteux, et
    //    un mot courant correspond à des centaines de fiches.
    final List<QueryRow> lignes = await index
        .customSelect(
          'WITH meilleurs AS ('
          '  SELECT rowid AS r, bm25($t, $_poids) AS score FROM $t'
          '  WHERE $t MATCH ?1 ORDER BY score LIMIT ?2 '
          ') '
          // Une fiche (jointe à `entites`) ou une toile (« toile:<chemin> »).
          'SELECT COALESCE(e.id, $t.entite_id) AS id, '
          'COALESCE(e.titre, $t.titre) AS titre, '
          'COALESCE(e.chemin, substr($t.entite_id, 7)) AS chemin, '
          "COALESCE(e.type, '$typeToile') AS type, m.score AS score, "
          "highlight($t, 1, '$d', '$f') AS titre_hl, "
          "snippet($t, 2, '$d', '$f', '…', $_motsExtrait) AS extrait, "
          "snippet($t, 3, '$d', '$f', '…', $_motsExtrait) AS extrait_champs "
          'FROM meilleurs m '
          'JOIN $t ON $t.rowid = m.r '
          'LEFT JOIN entites e ON e.id = $t.entite_id '
          'WHERE $t MATCH ?1 '
          "AND (e.id IS NOT NULL OR $t.entite_id LIKE 'toile:%') "
          'ORDER BY m.score',
          variables: <Variable<Object>>[
            Variable<String>(requete),
            Variable<int>(limite),
          ],
          readsFrom: <ResultSetImplementation<Object, Object?>>{index.entites},
        )
        .get();
    return <ResultatRecherche>[
      for (final QueryRow r in lignes)
        ResultatRecherche(
          id: r.read<String>('id'),
          titre: r.read<String>('titre'),
          chemin: r.read<String>('chemin'),
          type: r.read<String>('type'),
          titreSurligne: r.read<String>('titre_hl'),
          extrait: _meilleurExtrait(
            r.readNullable<String>('extrait') ?? '',
            r.readNullable<String>('extrait_champs') ?? '',
          ),
          score: r.read<double>('score'),
        ),
    ];
  }

  /// L'extrait du texte s'il contient un terme, sinon celui des champs,
  /// sinon rien (seul le titre correspond).
  static String _meilleurExtrait(String texte, String champs) {
    if (texte.contains(Surlignage.debut)) return texte;
    if (champs.contains(Surlignage.debut)) return champs;
    return '';
  }
}
