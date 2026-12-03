import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/manuscrit/data/generateur_docx.dart';
import 'package:xml/xml.dart';

import 'livre_exemple.dart';

bool _libreOffice() {
  try {
    return Process.runSync('soffice', <String>['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  test('parties XML bien formées, relations et types déclarés', () {
    final List<double> etapes = <double>[];
    final Uint8List docx = GenerateurDocx.generer(
      livreExemple(),
      progression: etapes.add,
    );
    expect(etapes.last, 1);
    final Archive a = ZipDecoder().decodeBytes(docx);
    final Map<String, String> xmls = <String, String>{
      for (final ArchiveFile f in a)
        if (f.name.endsWith('.xml') || f.name.endsWith('.rels'))
          f.name: utf8.decode(f.content),
    };
    for (final MapEntry<String, String> e in xmls.entries) {
      expect(() => XmlDocument.parse(e.value), returnsNormally, reason: e.key);
    }
    // Chaque relation interne vise une partie présente.
    final XmlDocument rels = XmlDocument.parse(
      xmls['word/_rels/document.xml.rels']!,
    );
    for (final XmlElement r in rels.findAllElements('Relationship')) {
      if (r.getAttribute('TargetMode') == 'External') continue;
      expect(
        a.findFile('word/${r.getAttribute('Target')}'),
        isNotNull,
        reason: r.getAttribute('Target'),
      );
    }
    final String doc = xmls['word/document.xml']!;
    // 12 titres de chapitre, table des matières remplie, image, lien.
    expect(RegExp('<w:pStyle w:val="Heading1"/>').allMatches(doc).length, 12);
    expect(RegExp('<w:pStyle w:val="TOC1"/>').allMatches(doc).length, 12);
    expect(doc, contains(r'TOC \o'));
    expect(doc, contains('r:embed="rIdI1"'));
    expect(doc, contains('<w:hyperlink r:id="rIdL1">'));
    expect(doc, contains('Soundjata'));
    expect(doc, isNot(contains('[[')));
    expect(doc, isNot(contains('\u0007')));
    expect(a.findFile('word/media/image1.png'), isNotNull);
  });

  test(
    'LibreOffice ouvre le DOCX (conversion en PDF et en texte)',
    () async {
      final Directory d = Directory.systemTemp.createTempSync('docx_');
      addTearDown(() => d.deleteSync(recursive: true));
      final File f = File(p.join(d.path, 'livre.docx'))
        ..writeAsBytesSync(GenerateurDocx.generer(livreExemple()));
      for (final String format in <String>['pdf', 'txt:Text']) {
        final ProcessResult r = await Process.run('soffice', <String>[
          '--headless',
          // Profil à part : ne gêne pas un LibreOffice déjà ouvert.
          '-env:UserInstallation=file://${d.path}/profil',
          '--convert-to',
          format,
          '--outdir',
          d.path,
          f.path,
        ]);
        expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      }
      expect(File(p.join(d.path, 'livre.pdf')).lengthSync(), greaterThan(5000));
      final String texte = File(p.join(d.path, 'livre.txt')).readAsStringSync();
      expect(texte, contains('L’Épopée de Kirina'));
      expect(texte, contains('Chapitre 12 : Le retour <du> roi & co'));
      expect(texte, contains('Balla Fasséké'));
    },
    skip: _libreOffice() ? false : 'LibreOffice absent',
    timeout: const Timeout(Duration(minutes: 3)),
    tags: <String>['libreoffice'],
  );
}
