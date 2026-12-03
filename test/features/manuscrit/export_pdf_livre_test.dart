import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/manuscrit/data/generateur_pdf_livre.dart';

import 'livre_exemple.dart';

PolicesLivre policesTest() {
  ByteData lire(String nom) =>
      ByteData.sublistView(File('assets/polices/$nom').readAsBytesSync());
  return (
    normale: lire('NotoSerif-Regular.ttf'),
    grasse: lire('NotoSerif-Bold.ttf'),
    italique: lire('NotoSerif-Italic.ttf'),
    grasseItalique: lire('NotoSerif-BoldItalic.ttf'),
  );
}

bool _poppler() {
  try {
    return Process.runSync('pdftotext', <String>['-v']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  test('PDF : en-tête, progression', () async {
    final List<double> etapes = <double>[];
    final Uint8List pdf = await GenerateurPdfLivre.generer(
      livreExemple(),
      policesTest(),
      progression: etapes.add,
    );
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    expect(etapes.last, 1);
    expect(etapes.length, 13);
  });

  test(
    'critère du lot 6 : 12 chapitres, PDF lisible (pdfinfo, pdftotext)',
    () async {
      final Directory d = Directory.systemTemp.createTempSync('pdf_livre_');
      addTearDown(() => d.deleteSync(recursive: true));
      final File f = File(p.join(d.path, 'livre.pdf'))
        ..writeAsBytesSync(
          await GenerateurPdfLivre.generer(livreExemple(), policesTest()),
        );
      final ProcessResult info = Process.runSync('pdfinfo', <String>[f.path]);
      expect(info.exitCode, 0, reason: '${info.stderr}');
      expect(info.stderr.toString().trim(), isEmpty);
      final int pages = int.parse(
        RegExp(r'Pages:\s+(\d+)').firstMatch(info.stdout as String)![1]!,
      );
      // Titre + table + au moins une page par chapitre.
      expect(pages, greaterThanOrEqualTo(14));
      expect(info.stdout, contains('419.528 x 595.276 pts')); // A5

      String page(int n) =>
          Process.runSync('pdftotext', <String>[
                '-f',
                '$n',
                '-l',
                '$n',
                '-layout',
                f.path,
                '-',
              ]).stdout
              as String;
      expect(page(1), contains('L’Épopée de Kirina'));
      expect(page(1), contains('Awa Traoré'));
      final String table = page(2);
      expect(table, contains('Table des matières'));
      // Le numéro de page d'un chapitre mène bien à son titre.
      final RegExpMatch m = RegExp(
        r'Chapitre 7 : Le retour <du> roi & co\s+(\d+)',
      ).firstMatch(table)!;
      expect(page(int.parse(m[1]!)), contains('Chapitre 7 : Le retour'));
      // Accents et lettres ouest-africaines rendus par la police.
      final String tout =
          Process.runSync('pdftotext', <String>[f.path, '-']).stdout as String;
      expect(tout, contains('ɛ ɔ ŋ'));
      expect(tout, contains('Balla Fasséké'));
      expect(tout, isNot(contains('[[')));
    },
    skip: _poppler() ? false : 'pdftotext (poppler) absent',
  );
}
