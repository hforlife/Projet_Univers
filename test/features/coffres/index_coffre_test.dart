import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/remote.dart' show DriftRemoteException;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';

void main() {
  group('IndexCoffre (en mémoire)', () {
    late IndexCoffre index;

    setUp(() => index = IndexCoffre.memoire());
    tearDown(() => index.close());

    Future<List<String>> objets(String type) async => <String>[
      for (final QueryRow r
          in await index
              .customSelect(
                'SELECT name FROM sqlite_master WHERE type = ? '
                "AND name NOT LIKE 'sqlite_%' ORDER BY name",
                variables: <Variable<Object>>[Variable<String>(type)],
              )
              .get())
        r.read<String>('name'),
    ];

    test('crée toutes les tables du schéma', () async {
      final List<String> tables = await objets('table');
      for (final String t in <String>[
        'entites',
        'alias',
        'liens',
        'relations',
        'types_relation',
        'tags',
        'entite_tags',
        'recherche',
      ]) {
        expect(tables, contains(t));
      }
    });

    test('crée les index secondaires', () async {
      expect(
        await objets('index'),
        containsAll(<String>[
          'idx_entites_type',
          'idx_liens_cible_id',
          'idx_relations_cible',
        ]),
      );
    });

    test(
      'remplit le catalogue des types de relation avec les inverses',
      () async {
        final List<TypeRelationIndexe> types = await index
            .select(index.typesRelation)
            .get();
        expect(types, hasLength(IndexCoffre.typesRelationInitiaux.length));
        final Map<String, String?> inverses = <String, String?>{
          for (final TypeRelationIndexe t in types) t.code: t.inverse,
        };
        // Chaque inverse existe et renvoie vers son origine.
        for (final MapEntry<String, String?> e in inverses.entries) {
          expect(inverses[e.value], e.key, reason: e.key);
        }
        expect(inverses['allie_de'], 'allie_de');
      },
    );

    test('FTS5 fonctionne et ignore les accents', () async {
      await index.customStatement(
        'INSERT INTO recherche (entite_id, titre, contenu, champs) '
        "VALUES ('01J', 'Bataille de Kirina', 'Un grand Événement.', '{}')",
      );
      final List<QueryRow> r = await index
          .customSelect(
            "SELECT entite_id FROM recherche WHERE recherche MATCH 'evenement'",
          )
          .get();
      expect(r.single.read<String>('entite_id'), '01J');
    });

    test('les clés étrangères suppriment en cascade', () async {
      final DateTime t = DateTime.utc(2026);
      await index
          .into(index.entites)
          .insert(
            EntitesCompanion.insert(
              id: 'A',
              type: 'personnage',
              titre: 'Soundiata',
              chemin: 'Personnages/Soundiata.md',
              creeLe: t,
              modifieLe: t,
              hashContenu: 'h',
            ),
          );
      await index
          .into(index.aliasEntites)
          .insert(
            AliasEntitesCompanion.insert(entiteId: 'A', alias: 'Mari Djata'),
          );
      await (index.delete(
        index.entites,
      )..where(($EntitesTable e) => e.id.equals('A'))).go();
      expect(await index.select(index.aliasEntites).get(), isEmpty);
    });
  });

  group('IndexCoffre (fichier)', () {
    late Directory temp;
    late File fichier;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('index_');
      fichier = File(p.join(temp.path, 'index.sqlite'));
    });
    tearDown(() => temp.deleteSync(recursive: true));

    test('les données et la version survivent à la fermeture', () async {
      final IndexCoffre premier = IndexCoffre.fichier(fichier);
      await premier.verifierOuverture();
      await premier
          .into(premier.tags)
          .insert(
            TagsCompanion.insert(chemin: 'arc/elbaph'),
          );
      await premier.close();

      final IndexCoffre second = IndexCoffre.fichier(fichier);
      await second.verifierOuverture();
      final List<TagIndexe> tags = await second.select(second.tags).get();
      expect(tags.single.chemin, 'arc/elbaph');
      final QueryRow version = await second
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 1);
      await second.close();
    });

    test('une base plus récente lève IndexTropRecent', () async {
      final IndexCoffre premier = IndexCoffre.fichier(fichier);
      await premier.verifierOuverture();
      await premier.customStatement('PRAGMA user_version = 99');
      await premier.close();

      final IndexCoffre second = IndexCoffre.fichier(fichier);
      await expectLater(
        second.verifierOuverture(),
        // L'index tourne dans un isolate : l'exception arrive enveloppée
        // dans une DriftRemoteException, avec sa description.
        throwsA(
          isA<DriftRemoteException>().having(
            (DriftRemoteException e) => e.toString(),
            'description',
            contains('IndexTropRecent'),
          ),
        ),
      );
      await second.close();
    });
  });
}
