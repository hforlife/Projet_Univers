import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/graphe/data/graphe_repository.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';

void main() {
  late IndexCoffre index;

  setUp(() async {
    index = IndexCoffre.memoire();
    for (final String id in <String>['a', 'b', 'c', 'd', 'e', 'f']) {
      await index.customStatement(
        'INSERT INTO entites (id, type, titre, chemin, champs, cree_le, '
        "modifie_le, hash_contenu) VALUES (?, 'personnage', ?, ?, '{}', 0, "
        "0, '')",
        <Object?>[id, id.toUpperCase(), 'Personnages/$id.md'],
      );
    }
    // a → b, b → d, d → e, c → a (deux fois), lien cassé depuis a.
    for (final (String s, String? c, int pos) in <(String, String?, int)>[
      ('a', 'b', 1),
      ('b', 'd', 1),
      ('d', 'e', 1),
      ('c', 'a', 1),
      ('c', 'a', 2),
      ('a', null, 2),
    ]) {
      await index.customStatement(
        'INSERT INTO liens (source_id, cible_id, cible_texte, position) '
        'VALUES (?, ?, ?, ?)',
        <Object?>[s, c, c ?? 'absente', pos],
      );
    }
    await index.customStatement(
      'INSERT INTO relations (id, source_id, cible_id, cible_texte, '
      "type_relation) VALUES ('r1', 'a', 'c', 'C', 'allie_de')",
    );
  });

  tearDown(() => index.close());

  Set<String> ids(GrapheDonnees g) => <String>{
    for (final NoeudGraphe n in g.noeuds) n.id,
  };

  Set<String> paires(GrapheDonnees g) => <String>{
    for (final AreteGraphe a in g.aretes)
      (<String>[
            g.noeuds[a.source].id,
            g.noeuds[a.cible].id,
          ]..sort()).join('-') +
          (a.genre == GenreArete.relation ? ':${a.typeRelation}' : ''),
  };

  test('profondeur 1 : la fiche et ses voisines directes', () async {
    final GrapheDonnees g = await GrapheRepository(index)
        .chargerVoisinage('a', profondeur: 1);
    expect(ids(g), <String>{'a', 'b', 'c'});
    expect(paires(g), <String>{'a-b', 'a-c', 'a-c:allie_de'});
    // Les deux liens c → a : une seule arête (comme le graphe complet).
    expect(
      g.aretes
          .singleWhere(
            (AreteGraphe a) =>
                a.genre == GenreArete.lien &&
                <String>{
                  g.noeuds[a.source].id,
                  g.noeuds[a.cible].id,
                }.contains('c'),
          )
          .poids,
      1,
    );
  });

  test('profondeur 2 : plus les voisines des voisines, pas au-delà', () async {
    final GrapheDonnees g = await GrapheRepository(index).chargerVoisinage('a');
    expect(ids(g), <String>{'a', 'b', 'c', 'd'});
    expect(paires(g), contains('b-d'));
    expect(ids(g), isNot(contains('e')));
  });

  test('fiche isolée ou inconnue', () async {
    expect(ids(await GrapheRepository(index).chargerVoisinage('f')), <String>{
      'f',
    });
    expect(
      (await GrapheRepository(index).chargerVoisinage('zz')).noeuds,
      isEmpty,
    );
  });
}
