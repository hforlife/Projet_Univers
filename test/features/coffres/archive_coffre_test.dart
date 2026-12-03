import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';

void main() {
  const ArchiveCoffre archive = ArchiveCoffre();
  const CoffreRepository depot = CoffreRepository();
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('archive_'));
  tearDown(() => temp.deleteSync(recursive: true));

  Future<Coffre> creerCoffre(String nom) async => (await depot.creer((
    dossierParent: temp.path,
    nom: nom,
    description: '',
    modele: ModeleDepart.monUnivers,
    imageCouverture: null,
    genre: null,
  ))).valeurOuNull!;

  /// Fichiers d'un dossier (chemins relatifs posix → contenu).
  Map<String, String> instantane(String racine) => <String, String>{
    for (final File f in Directory(
      racine,
    ).listSync(recursive: true).whereType<File>())
      p.split(p.relative(f.path, from: racine)).join('/'): f.readAsStringSync(),
  };

  File zipManuel(String nom, Map<String, String> entrees) {
    final Archive a = Archive();
    entrees.forEach((String chemin, String contenu) {
      a.addFile(ArchiveFile.string(chemin, contenu));
    });
    final File f = File(p.join(temp.path, nom))
      ..writeAsBytesSync(ZipEncoder().encode(a));
    return f;
  }

  test('export puis import : mêmes fichiers, sans l’index', () async {
    final Coffre c = await creerCoffre('Mandé');
    File(StructureCoffre.cheminIndex(c.racine)).writeAsStringSync('sqlite');
    final String zip = p.join(temp.path, 'Mandé.zip');

    expect(
      (await archive.exporter(racine: c.racine, destination: zip)).valeurOuNull,
      zip,
    );

    final Directory cible = Directory(p.join(temp.path, 'appareil'))
      ..createSync();
    final String importe = (await archive.importer(
      zip: zip,
      dossierParent: cible.path,
    )).valeurOuNull!;

    expect(p.basename(importe), 'Mandé');
    final Map<String, String> attendu = instantane(c.racine)
      ..remove('.univers/index.sqlite');
    expect(instantane(importe), attendu);
    // Aucun reste de l'extraction.
    expect(cible.listSync(), hasLength(1));
  });

  test('un nom déjà pris reçoit un suffixe', () async {
    final Coffre c = await creerCoffre('Doublon');
    final String zip = p.join(temp.path, 'd.zip');
    await archive.exporter(racine: c.racine, destination: zip);
    final String importe = (await archive.importer(
      zip: zip,
      dossierParent: temp.path,
    )).valeurOuNull!;
    expect(p.basename(importe), 'Doublon (2)');
  });

  test('accepte un ZIP de vault Obsidian à plat', () async {
    final File zip = zipManuel('Mon Vault.zip', <String, String>{
      'Luffy.md': 'Ami de [[Zoro]]',
      'Lieux/Wano.md': 'Pays',
      '__MACOSX/._Luffy.md': 'bruit',
    });
    final String importe = (await archive.importer(
      zip: zip.path,
      dossierParent: temp.path,
    )).valeurOuNull!;
    expect(p.basename(importe), 'Mon Vault');
    expect(instantane(importe), <String, String>{
      'Luffy.md': 'Ami de [[Zoro]]',
      'Lieux/Wano.md': 'Pays',
    });
  });

  test('refuse un chemin qui sort du dossier (zip slip)', () async {
    final File zip = zipManuel('piege.zip', <String, String>{
      'ok.md': 'ok',
      '../evade.md': 'non',
    });
    final Failure? f = (await archive.importer(
      zip: zip.path,
      dossierParent: p.join(temp.path),
    )).failureOuNull;
    expect(f, isA<EchecFormat>());
    expect(
      File(p.join(p.dirname(temp.path), 'evade.md')).existsSync(),
      isFalse,
    );
    // Le dossier d'extraction temporaire a été nettoyé.
    expect(
      temp.listSync().map((FileSystemEntity e) => p.basename(e.path)),
      <String>['piege.zip'],
    );
  });

  test('un fichier qui n’est pas un ZIP donne un échec typé', () async {
    final File faux = File(p.join(temp.path, 'faux.zip'))
      ..writeAsStringSync('pas un zip');
    final Result<String> r = await archive.importer(
      zip: faux.path,
      dossierParent: temp.path,
    );
    expect(r.failureOuNull, isA<Failure>());
  });
}
