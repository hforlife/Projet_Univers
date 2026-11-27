import 'package:editeur_super/exemple.dart';
import 'package:editeur_super/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor_markdown/super_editor_markdown.dart';

void main() {
  test('aller-retour Markdown', () {
    final String avecEntete =
        serializeDocumentToMarkdown(deserializeMarkdownToDocument(ficheExemple));
    final String corps =
        serializeDocumentToMarkdown(deserializeMarkdownToDocument(corpsExemple));
    // ignore: avoid_print
    print('MESURE super entete_identique=${avecEntete == ficheExemple} '
        'corps_identique=${corps == corpsExemple} '
        'wikilinks=${compterWikilinks(corps)}/${compterWikilinks(corpsExemple)}');
    // ignore: avoid_print
    print('SORTIE super corps >>>\n$corps\n<<<');
    expect(corps, isNotEmpty);
  });

  test('vitesse de conversion (2 000 paragraphes)', () {
    final String grand = grandDocument(2000);
    final Stopwatch chrono = Stopwatch()..start();
    final MutableDocument doc = deserializeMarkdownToDocument(grand);
    final int lecture = chrono.elapsedMilliseconds;
    chrono.reset();
    serializeDocumentToMarkdown(doc);
    // ignore: avoid_print
    print('MESURE super lecture_ms=$lecture ecriture_ms=${chrono.elapsedMilliseconds}');
  });

  testWidgets('premier affichage (2 000 paragraphes)', (WidgetTester tester) async {
    final Stopwatch chrono = Stopwatch()..start();
    final MutableDocument doc = deserializeMarkdownToDocument(grandDocument(2000));
    final MutableDocumentComposer composeur = MutableDocumentComposer();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuperEditor(
          editor: createDefaultDocumentEditor(document: doc, composer: composeur),
        ),
      ),
    ));
    await tester.pump();
    // ignore: avoid_print
    print('MESURE super affichage_ms=${chrono.elapsedMilliseconds}');
    expect(find.byType(SuperEditor), findsOneWidget);
  });

  testWidgets("l'écran de démo se construit", (WidgetTester tester) async {
    await tester.pumpWidget(const PrototypeSuper());
    await tester.pump();
    expect(find.text('super_editor'), findsOneWidget);
  });
}
