import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/manuscrit/data/generateur_epub.dart';
import 'package:projet_univers/features/manuscrit/domain/livre.dart';
import 'package:xml/xml.dart';

import 'livre_exemple.dart';

/// EPUBCheck installé par `tool/epubcheck.sh` (Java requis).
File? _epubcheck() {
  final Directory d = Directory('build/outils');
  if (!d.existsSync()) return null;
  for (final FileSystemEntity e in d.listSync(recursive: true)) {
    if (e is File && p.basename(e.path) == 'epubcheck.jar') return e;
  }
  return null;
}

void main() {
  final File? jar = _epubcheck();

  test('structure : mimetype d’abord, non compressé ; XML bien formé', () {
    final List<double> etapes = <double>[];
    final Uint8List epub = GenerateurEpub.generer(
      livreExemple(),
      progression: etapes.add,
    );
    expect(etapes.last, 1);
    expect(etapes, orderedEquals(<double>[...etapes]..sort()));
    // Le nom et le contenu de `mimetype` suivent l'en-tête local (30 o).
    expect(utf8.decode(epub.sublist(30, 38)), 'mimetype');
    expect(utf8.decode(epub.sublist(38, 38 + 20)), 'application/epub+zip');
    final Archive a = ZipDecoder().decodeBytes(epub);
    expect(a.first.name, 'mimetype');
    final List<String> noms = <String>[for (final ArchiveFile f in a) f.name];
    expect(
      noms,
      containsAll(<String>[
        'META-INF/container.xml',
        'EPUB/package.opf',
        'EPUB/nav.xhtml',
        'EPUB/toc.ncx',
        'EPUB/titre.xhtml',
        'EPUB/couverture.xhtml',
        'EPUB/chapitre-001.xhtml',
        'EPUB/chapitre-012.xhtml',
        'EPUB/images/image-1.png',
      ]),
    );
    for (final ArchiveFile f in a) {
      if (f.name.endsWith('.xhtml') ||
          f.name.endsWith('.opf') ||
          f.name.endsWith('.ncx') ||
          f.name.endsWith('.xml')) {
        expect(
          () => XmlDocument.parse(utf8.decode(f.content)),
          returnsNormally,
          reason: f.name,
        );
      }
    }
    final String ch1 = utf8.decode(
      a.findFile('EPUB/chapitre-001.xhtml')!.content,
    );
    // Liens de fiches : leur texte ; image connue intégrée ; absente : texte.
    expect(ch1, contains('Soundjata'));
    expect(ch1, isNot(contains('[[')));
    expect(ch1, contains('<img src="images/image-1.png"'));
    expect(ch1, contains('une image absente : absente.png.'));
    expect(ch1, isNot(contains('↩')));
    expect(ch1, contains('href="https://example.org/page?a=1&amp;b=2"'));
    expect(ch1, isNot(contains('href="#note"')));
    expect(ch1, contains('&lt;span&gt;'));
    expect(ch1, isNot(contains('\u0007')));
    // Chapitre sans titre : « Chapitre 3 ».
    final String ch3 = utf8.decode(
      a.findFile('EPUB/chapitre-003.xhtml')!.content,
    );
    expect(ch3, contains('<h1>Chapitre 3</h1>'));
  });

  test('même livre, même identifiant', () {
    String uid(Livre l) {
      final Archive a = ZipDecoder().decodeBytes(GenerateurEpub.generer(l));
      final String opf = utf8.decode(a.findFile('EPUB/package.opf')!.content);
      return RegExp('urn:uuid:[0-9a-f-]+').firstMatch(opf)![0]!;
    }

    expect(uid(livreExemple()), uid(livreExemple(chapitres: 2)));
  });

  test(
    'critère du lot 6 : 12 chapitres, EPUB valide selon EPUBCheck',
    () async {
      final Directory d = Directory.systemTemp.createTempSync('epub_');
      addTearDown(() => d.deleteSync(recursive: true));
      for (final (String nom, Livre livre) in <(String, Livre)>[
        ('complet.epub', livreExemple()),
        ('sans-couverture.epub', livreExemple(couverture: false)),
        ('vide.epub', livreExemple(chapitres: 0)),
      ]) {
        final File f = File(p.join(d.path, nom))
          ..writeAsBytesSync(GenerateurEpub.generer(livre));
        final ProcessResult r = await Process.run('java', <String>[
          '-jar',
          jar!.path,
          '--quiet',
          '--failonwarnings',
          f.path,
        ]);
        expect(r.exitCode, 0, reason: '$nom\n${r.stdout}\n${r.stderr}');
      }
    },
    skip: jar == null
        ? 'EPUBCheck absent : lancer tool/epubcheck.sh (Java requis)'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
