import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';

void main() {
  late Directory dossier;

  setUp(() => dossier = Directory.systemTemp.createTempSync('atomique_'));
  tearDown(() => dossier.deleteSync(recursive: true));

  List<String> contenuDossier() => <String>[
    for (final FileSystemEntity e in dossier.listSync()) p.basename(e.path),
  ];

  group('EcritureAtomique', () {
    test('crée le fichier et ne laisse aucun fichier temporaire', () async {
      final String chemin = p.join(dossier.path, 'fiche.md');
      await EcritureAtomique.ecrireTexte(chemin, 'Bonjour Ségou ✨');

      expect(File(chemin).readAsStringSync(), 'Bonjour Ségou ✨');
      expect(contenuDossier(), <String>['fiche.md']);
    });

    test('remplace un fichier existant en entier', () async {
      final String chemin = p.join(dossier.path, 'fiche.md');
      File(chemin).writeAsStringSync('ancienne version, plus longue');
      await EcritureAtomique.ecrireTexte(chemin, 'nouvelle');

      expect(File(chemin).readAsStringSync(), 'nouvelle');
      expect(contenuDossier(), <String>['fiche.md']);
    });

    test('un dossier absent lève une erreur et ne crée rien', () async {
      final String chemin = p.join(dossier.path, 'absent', 'fiche.md');
      await expectLater(
        EcritureAtomique.ecrireTexte(chemin, 'x'),
        throwsA(isA<FileSystemException>()),
      );
      expect(contenuDossier(), isEmpty);
    });

    test('si le renommage échoue, la cible est intacte', () async {
      // La cible est un dossier : le renommage échoue forcément.
      final String chemin = p.join(dossier.path, 'cible');
      Directory(chemin).createSync();
      File(p.join(chemin, 'garde.txt')).writeAsStringSync('garde');

      await expectLater(
        EcritureAtomique.ecrireTexte(chemin, 'x'),
        throwsA(isA<FileSystemException>()),
      );
      expect(File(p.join(chemin, 'garde.txt')).readAsStringSync(), 'garde');
      expect(contenuDossier(), <String>['cible']);
    });
  });
}
