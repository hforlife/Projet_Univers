import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show QueryRow, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:yaml/yaml.dart';

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late EntiteService service;
  final RegistreTypes registre = RegistreTypes.natif();
  final TypeFiche personnage = registre.type('personnage')!;

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('fiches_');
    index = IndexCoffre.memoire();
    service = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, registre),
    );
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  File fichier(String relatif) =>
      File(p.joinAll(<String>[coffre.path, ...p.posix.split(relatif)]));

  Future<List<String>> requete(
    String sql, [
    List<Object> args = const <Object>[],
  ]) async => <String>[
    for (final QueryRow r
        in await index
            .customSelect(
              sql,
              variables: <Variable<Object>>[
                for (final Object a in args) Variable<Object>(a),
              ],
            )
            .get())
      '${r.data.values.first}',
  ];

  group('Lecture immédiate', () {
    test('petite fiche : lue sans attendre, comme lire()', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Soundiata Keïta',
      )).valeurOuNull!;
      final Entite? immediate = service.lireImmediat(f.chemin!);
      expect(immediate, isNotNull);
      final Entite lue = (await service.lire(f.chemin!)).valeurOuNull!;
      expect(immediate!.id, lue.id);
      expect(immediate.titre, lue.titre);
      expect(immediate.corps, lue.corps);
      expect(immediate.estModifiee, isFalse);
    });

    test('absente ou trop grosse : null, lire() prend le relais', () {
      expect(service.lireImmediat('Personnages/Absente.md'), isNull);
      fichier('Notes/Grosse.md')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          '---\nid: 01JD3Q8Z5K7M2N4P6R8T0V2X99\ntype: note\ntitre: G\n'
          '---\n${'x' * (EntiteRepository.tailleLectureImmediate + 1)}',
        );
      expect(service.lireImmediat('Notes/Grosse.md'), isNull);
    });
  });

  group('CRUD et indexation', () {
    test('créer écrit Personnages/Titre.md et indexe la fiche', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Soundiata Keïta',
      )).valeurOuNull!;

      expect(f.chemin, 'Personnages/Soundiata Keïta.md');
      expect(fichier(f.chemin!).existsSync(), isTrue);
      expect(RegExp(r'^[0-9A-HJKMNP-TV-Z]{26}$').hasMatch(f.id!), isTrue);
      expect(
        await requete('SELECT titre FROM entites WHERE id = ?', <Object>[
          f.id!,
        ]),
        <String>['Soundiata Keïta'],
      );
    });

    test('deux fiches de même titre ont deux fichiers', () async {
      await service.creer(type: personnage, titre: 'Jumeau');
      final Entite b = (await service.creer(
        type: personnage,
        titre: 'Jumeau',
      )).valeurOuNull!;
      expect(b.chemin, 'Personnages/Jumeau (2).md');
    });

    test('un titre vide est refusé', () async {
      final Failure? f = (await service.creer(
        type: personnage,
        titre: '  ',
      )).failureOuNull;
      expect(f, isA<EchecValidation>());
    });

    test('enregistrer met à jour alias, tags et recherche', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Soundiata',
      )).valeurOuNull!;
      final Entite modifiee = f
          .avecAlias(<String>['Mari Djata', 'Lion du Mandé'])
          .avecTags(<String>['empire/mali', 'heros'])
          .avecValeur('statut', 'mort')
          .avecCorps('Fondateur de l’empire, vainqueur à [[Kirina]].');
      final Entite relue = (await service.enregistrer(modifiee)).valeurOuNull!;
      expect(relue.estModifiee, isFalse);

      expect(await requete('SELECT alias FROM alias ORDER BY alias'), <String>[
        'Lion du Mandé',
        'Mari Djata',
      ]);
      expect(await requete('SELECT chemin FROM tags ORDER BY chemin'), <String>[
        'empire/mali',
        'heros',
      ]);
      expect(
        await requete(
          "SELECT entite_id FROM recherche WHERE recherche MATCH 'vainqueur'",
        ),
        <String>[f.id!],
      );
      final String champs = (await requete('SELECT champs FROM entites'))
          .single;
      expect(jsonDecode(champs), containsPair('statut', 'mort'));

      // Retirer un tag : le tag orphelin disparaît de l'index.
      await service.enregistrer(relue.avecTags(<String>['heros']));
      expect(await requete('SELECT chemin FROM tags'), <String>['heros']);
    });

    test('supprimer retire le fichier et l’index', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Éphémère',
      )).valeurOuNull!;
      expect((await service.supprimer(f)).estSucces, isTrue);
      expect(fichier(f.chemin!).existsSync(), isFalse);
      expect(await requete('SELECT id FROM entites'), isEmpty);
      expect(await requete('SELECT entite_id FROM recherche'), isEmpty);
    });

    test('déplacer change le chemin du fichier et de l’index', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Nomade',
      )).valeurOuNull!;
      final Entite d = (await service.deplacer(f, 'Notes')).valeurOuNull!;
      expect(d.chemin, 'Notes/Nomade.md');
      expect(fichier('Personnages/Nomade.md').existsSync(), isFalse);
      expect(fichier('Notes/Nomade.md').existsSync(), isTrue);
      expect(await requete('SELECT chemin FROM entites'), <String>[
        'Notes/Nomade.md',
      ]);
      // Le type reste celui du front-matter, pas celui du dossier.
      expect(await requete('SELECT type FROM entites'), <String>['personnage']);
    });

    test('importer une image dans Medias/ sans écraser', () async {
      final File source = File(p.join(coffre.path, 'Photo.PNG'))
        ..writeAsBytesSync(<int>[1, 2, 3]);
      final String a = (await service.importerMedia(source.path)).valeurOuNull!;
      final String b = (await service.importerMedia(source.path)).valeurOuNull!;
      expect(a, 'Medias/Photo.png');
      expect(b, 'Medias/Photo-2.png');
      expect(fichier(b).readAsBytesSync(), <int>[1, 2, 3]);
    });
  });

  group('Synchronisation avec les fichiers', () {
    test('prend en compte les modifications faites hors de l’appli', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Kankou Moussa',
      )).valeurOuNull!;
      // Modifié dans Obsidian.
      final File fic = fichier(f.chemin!);
      fic.writeAsStringSync(
        fic.readAsStringSync().replaceFirst(
          'titre: Kankou Moussa',
          'titre: Mansa Moussa',
        ),
      );
      // Créé dans Obsidian, avec un id.
      fichier('Lieux/Niani.md')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          '---\nid: 01JD3Q8Z5K7M2N4P6R8T0V2X5C\n---\nCapitale.\n',
        );
      // Créé dans Obsidian, sans id.
      fichier('Notes/Brouillon.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('Idée.\n');
      // Fichiers cachés ignorés.
      fichier('.obsidian/workspace.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('---\nid: X\n---\n');

      final BilanSynchronisation b =
          (await service.synchroniser()).valeurOuNull!;
      expect(b.indexees, 2);
      expect(b.sansIdentifiant, 1);
      expect(
        await requete('SELECT titre FROM entites ORDER BY titre'),
        <String>['Mansa Moussa', 'Niani'],
      );
      // Type déduit du dossier pour la fiche Obsidian sans `type:`.
      expect(
        await requete("SELECT type FROM entites WHERE titre = 'Niani'"),
        <String>['lieu'],
      );

      // Rien n'a changé : tout est « inchangé ».
      final BilanSynchronisation b2 =
          (await service.synchroniser()).valeurOuNull!;
      expect(b2.indexees, 0);
      expect(b2.inchangees, 2);

      // Fichier supprimé hors de l'appli : retiré de l'index.
      fichier('Lieux/Niani.md').deleteSync();
      final BilanSynchronisation b3 =
          (await service.synchroniser()).valeurOuNull!;
      expect(b3.retirees, 1);
      expect(await requete('SELECT titre FROM entites'), <String>[
        'Mansa Moussa',
      ]);
    });
  });

  group('Critère de réception du lot 2', () {
    test(
      'une fiche Personnage créée dans l’appli est un fichier Obsidian valide',
      () async {
        final Entite f = (await service.creer(
          type: personnage,
          titre: 'Roronoa Zoro',
        )).valeurOuNull!;
        final Entite remplie = f
            .avecAlias(<String>['Zoro'])
            .avecValeur('statut', 'vivant')
            .avecValeur('affiliation', <String>[
              '[[Équipage du Chapeau de paille]]',
            ])
            .avecValeur('apparence', 'Cheveux verts.\nTrois sabres.')
            .avecTags(<String>['equipage/sabreur'])
            .avecCorps('Bras droit de [[Monkey D. Luffy]].\n');
        await service.enregistrer(remplie);

        final String texte = fichier(f.chemin!).readAsStringSync();
        // Structure attendue par Obsidian : en-tête YAML entre deux `---`.
        expect(texte, startsWith('---\n'));
        final List<String> parties = texte.split(
          RegExp(r'^---$', multiLine: true),
        );
        expect(parties.length, greaterThanOrEqualTo(3));
        final YamlMap yaml = loadYaml(parties[1]) as YamlMap;
        expect(yaml['id'], f.id);
        expect(yaml['type'], 'personnage');
        expect(yaml['titre'], 'Roronoa Zoro');
        expect(yaml['alias'], <String>['Zoro']);
        expect(yaml['affiliation'], <String>[
          '[[Équipage du Chapeau de paille]]',
        ]);
        expect(yaml['apparence'], 'Cheveux verts.\nTrois sabres.');
        expect(yaml['tags'], <String>['equipage/sabreur']);
        // Les wikilinks du corps sont intacts.
        expect(texte, endsWith('---\nBras droit de [[Monkey D. Luffy]].\n'));
      },
    );

    test('une fiche modifiée dans Obsidian se relit sans perte', () async {
      final Entite f = (await service.creer(
        type: personnage,
        titre: 'Nami',
      )).valeurOuNull!;
      await service.enregistrer(f.avecValeur('statut', 'vivant'));

      // Édition à la main dans Obsidian : commentaire, clé de plugin,
      // liste en flux, propriété Obsidian `aliases`, corps modifié.
      final File fic = fichier(f.chemin!);
      final String edite = fic
          .readAsStringSync()
          .replaceFirst(
            'statut: vivant\n',
            'statut: vivant # vérifié\n'
                'cssclasses: [carte]\n'
                'publish: true\n'
                'aliases: [La Chatte voleuse]\n',
          )
          .replaceFirst(
            RegExp(r'---\n$'),
            '---\n# Nami\n\nNavigatrice de génie.\n',
          );
      fic.writeAsStringSync(edite);

      // 1. Relecture fidèle.
      final Entite relue = (await service.lire(f.chemin!)).valeurOuNull!;
      expect(relue.valeur('cssclasses'), <Object?>['carte']);
      expect(relue.valeur('publish'), true);
      expect(relue.valeur('aliases'), <Object?>['La Chatte voleuse']);
      expect(relue.corps, '# Nami\n\nNavigatrice de génie.\n');

      // 2. Enregistrer sans rien changer ne modifie pas le fichier.
      await service.enregistrer(relue);
      expect(fic.readAsStringSync(), edite);

      // 3. Une modification dans l'appli garde tout le reste, y compris le
      //    commentaire écrit dans Obsidian.
      await service.enregistrer(relue.avecValeur('age', 20));
      final String apres = fic.readAsStringSync();
      expect(apres, contains('statut: vivant # vérifié'));
      expect(apres, contains('cssclasses: [carte]'));
      expect(apres, contains('publish: true'));
      expect(apres, contains('age: 20'));
      expect(apres, endsWith('# Nami\n\nNavigatrice de génie.\n'));
    });
  });
}
