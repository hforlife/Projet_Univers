import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/sauvegardes/data/sauvegardes_repository.dart';
import 'package:projet_univers/features/sauvegardes/domain/sauvegarde.dart';

void main() {
  late Directory coffre;
  late DateTime maintenant;
  late SauvegardesRepository depot;

  String absolu(String rel) =>
      p.joinAll(<String>[coffre.path, ...rel.split('/')]);
  void ecrire(String rel, String texte) => File(absolu(rel))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(texte);
  String lire(String rel) => File(absolu(rel)).readAsStringSync();

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('sauvegardes_');
    ecrire('.univers/config.json', '{"nom": "Wagadu"}');
    ecrire('.univers/index.sqlite', 'index');
    ecrire('Personnages/Dinga.md', 'Dinga v1');
    ecrire('Lieux/Koumbi.md', 'Koumbi v1');
    ecrire('.obsidian/app.json', '{}');
    maintenant = DateTime(2026, 11, 28, 14, 30, 5);
    depot = SauvegardesRepository(
      coffre.path,
      horloge: () => maintenant,
      dansIsolate: false,
    );
  });
  tearDown(() => coffre.deleteSync(recursive: true));

  group('Noms de fichier', () {
    test('aller-retour, motifs, numéro de départage', () {
      final DateTime d = DateTime(2026, 1, 2, 3, 4, 5);
      expect(
        Sauvegarde.nomFichier(d, MotifSauvegarde.automatique),
        '2026-01-02_03-04-05.zip',
      );
      expect(
        Sauvegarde.nomFichier(d, MotifSauvegarde.avantRestauration, numero: 2),
        '2026-01-02_03-04-05-2_avant-restauration.zip',
      );
      expect(Sauvegarde.analyser('2026-01-02_03-04-05_manuelle.zip'), (
        d,
        MotifSauvegarde.manuelle,
      ));
      expect(Sauvegarde.analyser('notes.zip'), isNull);
    });
  });

  test('création : ZIP horodaté, sans index ni sauvegardes', () async {
    final Sauvegarde s = (await depot.creer()).valeurOuNull!;
    expect(p.dirname(s.chemin), StructureCoffre.cheminSauvegardes(coffre.path));
    expect(p.basename(s.chemin), '2026-11-28_14-30-05_manuelle.zip');
    expect(s.taille, greaterThan(0));
    // Deuxième sauvegarde, même seconde : départagée.
    final Sauvegarde s2 = (await depot.creer()).valeurOuNull!;
    expect(p.basename(s2.chemin), '2026-11-28_14-30-05-2_manuelle.zip');

    final Archive zip = ZipDecoder().decodeBytes(
      File(s2.chemin).readAsBytesSync(),
    );
    final Set<String> noms = <String>{
      for (final ArchiveFile f in zip)
        if (f.isFile) f.name.substring(f.name.indexOf('/') + 1),
    };
    expect(noms, <String>{
      '.univers/config.json',
      'Personnages/Dinga.md',
      'Lieux/Koumbi.md',
      '.obsidian/app.json',
    });
  });

  test('l’export ZIP exclut aussi les sauvegardes', () async {
    await depot.creer();
    final String zip = p.join(Directory.systemTemp.path, 'export_test.zip');
    addTearDown(() => File(zip).deleteSync());
    await const ArchiveCoffre().exporter(racine: coffre.path, destination: zip);
    final Archive a = ZipDecoder().decodeBytes(File(zip).readAsBytesSync());
    // Chemins sans le dossier de premier niveau (nom du coffre).
    final List<String> noms = <String>[
      for (final ArchiveFile f in a)
        if (f.isFile) f.name.substring(f.name.indexOf('/') + 1),
    ];
    expect(noms, isNotEmpty);
    expect(
      noms.where((String n) => n.startsWith('.univers/sauvegardes')),
      isEmpty,
    );
  });

  test('élagage : les 10 plus récentes sont gardées', () async {
    for (int i = 0; i < 12; i++) {
      maintenant = DateTime(2026, 11, 28, 10, i);
      await depot.creer(motif: MotifSauvegarde.automatique);
    }
    final List<Sauvegarde> liste = depot.lister();
    expect(liste, hasLength(10));
    expect(liste.first.date, DateTime(2026, 11, 28, 10, 11));
    expect(liste.last.date, DateTime(2026, 11, 28, 10, 2));
  });

  test('automatique : seulement si le coffre a changé', () async {
    final SauvegardesRepository reel = SauvegardesRepository(
      coffre.path,
      dansIsolate: false,
    );
    final Sauvegarde? premiere =
        (await reel.sauvegarderSiModifie()).valeurOuNull;
    expect(premiere, isNotNull, reason: 'aucune sauvegarde : on en fait une');
    // La sauvegarde porte l'instant de son début.
    final DateTime debut = File(premiere!.chemin).lastModifiedSync();
    expect(reel.modifieDepuis(debut), isFalse);

    // L'index ne compte pas.
    final DateTime apres = debut.add(const Duration(seconds: 2));
    File(absolu('.univers/index.sqlite')).setLastModifiedSync(apres);
    expect((await reel.sauvegarderSiModifie()).valeurOuNull, isNull);

    // Une note modifiée…
    File(absolu('Lieux/Koumbi.md')).setLastModifiedSync(apres);
    expect(reel.modifieDepuis(debut), isTrue);
    File(absolu('Lieux/Koumbi.md')).setLastModifiedSync(debut);
    expect(reel.modifieDepuis(debut), isFalse);
    // … ou supprimée (son dossier change).
    await Future<void>.delayed(const Duration(milliseconds: 20));
    File(absolu('Personnages/Dinga.md')).deleteSync();
    expect(reel.modifieDepuis(debut), isTrue);
    final Sauvegarde? deuxieme =
        (await reel.sauvegarderSiModifie()).valeurOuNull;
    expect(deuxieme, isNotNull);
    expect(deuxieme!.motif, MotifSauvegarde.automatique);
  });

  test('restauration : état exact, et retour arrière possible', () async {
    final Sauvegarde v1 = (await depot.creer()).valeurOuNull!;

    maintenant = maintenant.add(const Duration(minutes: 5));
    ecrire('Personnages/Dinga.md', 'Dinga v2');
    File(absolu('Lieux/Koumbi.md')).deleteSync();
    ecrire('Notes/Nouvelle.md', 'nouvelle');
    ecrire('.univers/config.json', '{"nom": "Autre"}');

    final Result<Sauvegarde> r = await depot.restaurer(v1);
    final Sauvegarde avant = r.valeurOuNull!;
    expect(avant.motif, MotifSauvegarde.avantRestauration);

    expect(lire('Personnages/Dinga.md'), 'Dinga v1');
    expect(lire('Lieux/Koumbi.md'), 'Koumbi v1');
    expect(File(absolu('Notes/Nouvelle.md')).existsSync(), isFalse);
    expect(lire('.univers/config.json'), '{"nom": "Wagadu"}');
    // L'index n'est pas touché ; aucun dossier temporaire ne reste.
    expect(lire('.univers/index.sqlite'), 'index');
    expect(
      Directory(absolu('.univers'))
          .listSync()
          .map((FileSystemEntity e) => p.basename(e.path)),
      unorderedEquals(<String>['config.json', 'index.sqlite', 'sauvegardes']),
    );

    // Annuler la restauration : restaurer la sauvegarde « avant ».
    await depot.restaurer(avant);
    expect(lire('Personnages/Dinga.md'), 'Dinga v2');
    expect(lire('Notes/Nouvelle.md'), 'nouvelle');
    expect(File(absolu('Lieux/Koumbi.md')).existsSync(), isFalse);
  });

  test('archive corrompue : rien n’est touché', () async {
    final Sauvegarde v1 = (await depot.creer()).valeurOuNull!;
    File(v1.chemin).writeAsStringSync('pas un zip');
    ecrire('Personnages/Dinga.md', 'Dinga v2');
    final Result<Sauvegarde> r = await depot.restaurer(v1);
    expect(r.failureOuNull, isNotNull);
    expect(lire('Personnages/Dinga.md'), 'Dinga v2');
  });

  test('dans un isolate (comme dans l’appli)', () async {
    final Sauvegarde s = (await SauvegardesRepository(
      coffre.path,
    ).creer()).valeurOuNull!;
    expect(File(s.chemin).existsSync(), isTrue);
  });
}
