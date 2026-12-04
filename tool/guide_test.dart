// Guide du débutant : captures → JPEG (assets/guide/images/), puis PDF
// publié avec chaque version (docs/Guide_Projet_Univers.pdf).
//
//   dart run tool/generer_coffres_demo.dart build/demo
//   flutter test test/vitrine --run-skipped --update-goldens \
//     --plain-name "guide "
//   # L'éditeur de cartes se capture mieux seul (caches partagés entre
//   # tests d'un même processus) :
//   flutter test test/vitrine --run-skipped --update-goldens \
//     --plain-name "guide editeur"
//   flutter test tool/guide_test.dart
@Tags(<String>['outil'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/aide/data/guide_pdf.dart';
import 'package:projet_univers/features/export/data/generateur_pdf.dart';

void main() {
  test('guide : images et PDF', () async {
    // 1. Captures de la vitrine → JPEG de 1200 px de large.
    final Directory captures = Directory('test/vitrine/captures');
    final Directory sortie = Directory('assets/guide/images')
      ..createSync(recursive: true);
    if (captures.existsSync()) {
      for (final File f in captures.listSync().whereType<File>()) {
        final String nom = p.basenameWithoutExtension(f.path);
        if (!nom.startsWith('guide_')) continue;
        final img.Image image = img.decodePng(f.readAsBytesSync())!;
        final img.Image reduite = img.copyResize(
          image,
          width: 1200,
          interpolation: img.Interpolation.average,
        );
        File(p.join(sortie.path, '${nom.substring(6)}.jpg'))
            .writeAsBytesSync(img.encodeJpg(reduite, quality: 82));
      }
    }

    // 2. Toutes les images citées existent.
    final String texte = File(GuidePdf.source).readAsStringSync();
    final List<String> chemins = GuidePdf.images(texte);
    expect(chemins, isNotEmpty);
    for (final String c in chemins) {
      expect(File(c).existsSync(), isTrue, reason: c);
    }

    // 3. PDF.
    ByteData police(String nom) => ByteData.sublistView(
      File('assets/polices/NotoSans-$nom.ttf').readAsBytesSync(),
    );
    final PolicesPdf polices = (
      normale: police('Regular'),
      grasse: police('Bold'),
      italique: police('Italic'),
    );
    final Uint8List octets = await GuidePdf.generer(
      markdown: texte,
      images: <String, Uint8List>{
        for (final String c in chemins) c: File(c).readAsBytesSync(),
      },
      polices: polices,
      pied: 'Version 3.0 · Tout reste sur ton appareil.',
    );
    File('docs/Guide_Projet_Univers.pdf').writeAsBytesSync(octets);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
