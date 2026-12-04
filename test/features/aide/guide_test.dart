import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/aide/data/guide_pdf.dart';
import 'package:projet_univers/features/aide/presentation/guide_screen.dart';
import 'package:projet_univers/features/export/data/generateur_pdf.dart';

import '../../helpers/plateforme_factice.dart';
import '../../helpers/pump_app.dart';

void main() {
  final String texte = File(GuidePdf.source).readAsStringSync();

  test('chaque capture citée par le guide est livrée', () {
    final List<String> images = GuidePdf.images(texte);
    expect(images.length, greaterThanOrEqualTo(8));
    for (final String c in images) {
      expect(c, startsWith('assets/guide/images/'));
      expect(File(c).existsSync(), isTrue, reason: c);
    }
  });

  test('GuidePdf produit un PDF avec ses images', () async {
    ByteData police(String nom) => ByteData.sublistView(
      File('assets/polices/NotoSans-$nom.ttf').readAsBytesSync(),
    );
    final PolicesPdf polices = (
      normale: police('Regular'),
      grasse: police('Bold'),
      italique: police('Italic'),
    );
    final Map<String, Uint8List> images = <String, Uint8List>{
      for (final String c in GuidePdf.images(texte))
        c: File(c).readAsBytesSync(),
    };
    final Uint8List pdf = await GuidePdf.generer(
      markdown: texte,
      images: images,
      polices: polices,
      pied: 'Version 3.0',
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    // Les captures sont incluses (JPEG tels quels).
    final int poidsImages = images.values.fold(
      0,
      (int t, Uint8List o) => t + o.length,
    );
    expect(pdf.length, greaterThan(poidsImages));
  });

  testWidgets("le guide s'ouvre depuis l'accueil et s'enregistre en PDF", (
    WidgetTester tester,
  ) async {
    final Directory temp = Directory.systemTemp.createTempSync('guide_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final String destination = '${temp.path}/guide.pdf';
    await monterApp(
      tester,
      plateforme: PlateformeFactice(
        dossierParDefaut: temp.path,
        destinationPdf: destination,
      ),
    );
    await tester.tap(find.byKey(const Key('accueil.guide')));
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(ClesGuide.ecran), findsOneWidget);
    expect(
      find.textContaining('Premiers pas', findRichText: true),
      findsWidgets,
    );
    expect(find.byType(Image), findsWidgets);

    await tester.tap(find.byKey(ClesGuide.pdf));
    for (int i = 0; i < 60 && !File(destination).existsSync(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(File(destination).existsSync(), isTrue);
    expect(
      String.fromCharCodes(File(destination).readAsBytesSync().take(5)),
      '%PDF-',
    );
  });
}
