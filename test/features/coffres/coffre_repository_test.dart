import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/genre_univers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';

void main() {
  const CoffreRepository depot = CoffreRepository();
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('coffres_'));
  tearDown(() => temp.deleteSync(recursive: true));

  DemandeCreationCoffre demande(
    String nom, {
    ModeleDepart modele = ModeleDepart.vide,
    String? image,
  }) => (
    dossierParent: temp.path,
    nom: nom,
    description: '  Une description.  ',
    modele: modele,
    imageCouverture: image,
    genre: GenreUnivers.mythes,
  );

  group('nomDeDossier', () {
    test('retire les caractères interdits et les points finaux', () {
      expect(
        CoffreRepository.nomDeDossier('  Mon / Univers: ? '),
        'Mon - Univers- -',
      );
      expect(CoffreRepository.nomDeDossier('Fin...'), 'Fin');
      expect(CoffreRepository.nomDeDossier('.cache'), 'cache');
      expect(CoffreRepository.nomDeDossier('   '), '');
      expect(CoffreRepository.nomDeDossier('CON'), 'CON-');
      expect(
        CoffreRepository.nomDeDossier('Royaume de Kaabu'),
        'Royaume de Kaabu',
      );
    });
  });

  group('creer', () {
    test("génère l'arborescence standard et config.json", () async {
      final Result<Coffre> r = await depot.creer(
        demande('Royaume de Kaabu'),
        maintenant: DateTime.utc(2026, 11, 27),
      );
      final Coffre coffre = r.valeurOuNull!;
      expect(coffre.racine, p.join(temp.path, 'Royaume de Kaabu'));
      for (final String d in StructureCoffre.dossiersStandard) {
        expect(
          Directory(p.join(coffre.racine, d)).existsSync(),
          isTrue,
          reason: d,
        );
      }
      expect(
        Directory(StructureCoffre.cheminSauvegardes(coffre.racine))
            .existsSync(),
        isTrue,
      );
      final ConfigCoffre relue = ConfigCoffre.depuisJson(
        File(StructureCoffre.cheminConfig(coffre.racine)).readAsStringSync(),
      ).valeurOuNull!;
      expect(relue, coffre.config);
      expect(relue.modeleDepart, ModeleDepart.vide);
      expect(relue.genre, GenreUnivers.mythes);
      expect(relue.modeleDepart, ModeleDepart.vide);
    });

    test('le modèle « vide » ne crée aucune note', () async {
      final Coffre c = (await depot.creer(demande('Vide'))).valeurOuNull!;
      expect(Directory(p.join(c.racine, 'Notes')).listSync(), isEmpty);
    });

    test('« mon univers » dépose deux notes au format fiche', () async {
      final Coffre c = (await depot.creer(
        demande('Original', modele: ModeleDepart.monUnivers),
      )).valeurOuNull!;
      final List<File> notes = Directory(p.join(c.racine, 'Notes'))
          .listSync()
          .whereType<File>()
          .toList();
      expect(notes, hasLength(2));
      for (final File note in notes) {
        final String texte = note.readAsStringSync();
        expect(texte, startsWith('---\nid: '));
        expect(texte, contains('type: note\n'));
        expect(RegExp(r'id: [0-9A-HJKMNP-TV-Z]{26}\n').hasMatch(texte), isTrue);
      }
    });

    test('« univers existant » dépose la note de l’œuvre d’origine', () async {
      final Coffre c = (await depot.creer(
        demande('Fan', modele: ModeleDepart.universExistant),
      )).valeurOuNull!;
      expect(
        File(p.join(c.racine, 'Notes', 'Œuvre d’origine.md')).existsSync(),
        isTrue,
      );
    });

    test('copie la couverture dans Medias/', () async {
      final File image = File(p.join(temp.path, 'Photo.PNG'))
        ..writeAsBytesSync(<int>[137, 80, 78, 71]);
      final Coffre c = (await depot.creer(
        demande('Illustré', image: image.path),
      )).valeurOuNull!;
      expect(c.config.couverture, 'Medias/couverture.png');
      expect(File(c.cheminCouverture!).readAsBytesSync(), <int>[
        137,
        80,
        78,
        71,
      ]);
    });

    test('refuse un nom vide', () async {
      final Failure? f = (await depot.creer(demande(' / '))).failureOuNull;
      // « / » devient « - » : le nom n'est pas vide pour autant.
      expect(f, isNull);
      final Failure? vide = (await depot.creer(demande('   '))).failureOuNull;
      expect(vide, isA<EchecValidation>());
    });

    test('refuse un dossier existant non vide, sans le toucher', () async {
      final Directory existant = Directory(p.join(temp.path, 'Pris'))
        ..createSync();
      File(p.join(existant.path, 'perso.txt')).writeAsStringSync('à moi');

      final Failure? f = (await depot.creer(demande('Pris'))).failureOuNull;
      expect(f, isA<EchecValidation>());
      expect((f! as EchecValidation).champ, 'nom');
      expect(existant.listSync(), hasLength(1));
    });

    test('accepte un dossier existant vide', () async {
      Directory(p.join(temp.path, 'Vide')).createSync();
      expect((await depot.creer(demande('Vide'))).estSucces, isTrue);
    });

    test('une couverture introuvable donne un EchecFichier', () async {
      final Failure? f = (await depot.creer(
        demande('X', image: p.join(temp.path, 'absente.png')),
      )).failureOuNull;
      expect(f, isA<EchecFichier>());
      expect(Directory(p.join(temp.path, 'X')).existsSync(), isFalse);
    });
  });

  group('ouvrir', () {
    test('relit un coffre créé', () async {
      final Coffre cree = (await depot.creer(demande('Relu'))).valeurOuNull!;
      final Coffre ouvert = (await depot.ouvrir(cree.racine)).valeurOuNull!;
      expect(ouvert, cree);
    });

    test('initialise un coffre Obsidian sans toucher à ses fichiers', () async {
      final Directory obsidian = Directory(p.join(temp.path, 'MonVault'))
        ..createSync();
      Directory(p.join(obsidian.path, '.obsidian')).createSync();
      final File note = File(p.join(obsidian.path, 'Personnages', 'Luffy.md'))
        ..createSync(recursive: true)
        ..writeAsStringSync('---\ntags: [pirate]\n---\nAmi de [[Zoro]].\n');
      final DateTime modifiee = note.lastModifiedSync();

      final Coffre c = (await depot.ouvrir(obsidian.path)).valeurOuNull!;

      expect(c.nom, 'MonVault');
      expect(depot.estCoffre(obsidian.path), isTrue);
      expect(
        Directory(StructureCoffre.cheminSauvegardes(obsidian.path))
            .existsSync(),
        isTrue,
      );
      expect(
        note.readAsStringSync(),
        '---\ntags: [pirate]\n---\nAmi de [[Zoro]].\n',
      );
      expect(note.lastModifiedSync(), modifiee);
      // Pas de dossiers standard ajoutés dans un vault existant.
      expect(Directory(p.join(obsidian.path, 'Lieux')).existsSync(), isFalse);
    });

    test('un dossier introuvable donne un EchecFichier', () async {
      final Failure? f = (await depot.ouvrir(p.join(temp.path, 'nulle-part')))
          .failureOuNull;
      expect(f, isA<EchecFichier>());
    });

    test('un config.json corrompu donne un EchecFormat', () async {
      final Coffre c = (await depot.creer(demande('Abîmé'))).valeurOuNull!;
      File(StructureCoffre.cheminConfig(c.racine)).writeAsStringSync('{oups');
      expect((await depot.ouvrir(c.racine)).failureOuNull, isA<EchecFormat>());
    });
  });

  test('listerCoffres ne garde que les vrais coffres, triés', () async {
    await depot.creer(demande('Zeta'));
    await depot.creer(demande('Alpha'));
    Directory(p.join(temp.path, 'PasUnCoffre')).createSync();
    expect(depot.listerCoffres(temp.path).map(p.basename), <String>[
      'Alpha',
      'Zeta',
    ]);
  });
}
