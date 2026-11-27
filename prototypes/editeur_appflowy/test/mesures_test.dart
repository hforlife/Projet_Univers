import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:editeur_appflowy/exemple.dart';
import 'package:editeur_appflowy/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('aller-retour Markdown', () {
    final String avecEntete = documentToMarkdown(markdownToDocument(ficheExemple));
    final String corps = documentToMarkdown(markdownToDocument(corpsExemple));
    // ignore: avoid_print
    print('MESURE appflowy entete_identique=${avecEntete == ficheExemple} '
        'corps_identique=${corps == corpsExemple} '
        'wikilinks=${compterWikilinks(corps)}/${compterWikilinks(corpsExemple)}');
    // ignore: avoid_print
    print('SORTIE appflowy corps >>>\n$corps\n<<<');
    expect(corps, isNotEmpty);
  });

  test('vitesse de conversion (2 000 paragraphes)', () {
    final String grand = grandDocument(2000);
    final Stopwatch chrono = Stopwatch()..start();
    final Document doc = markdownToDocument(grand);
    final int lecture = chrono.elapsedMilliseconds;
    chrono.reset();
    documentToMarkdown(doc);
    // ignore: avoid_print
    print('MESURE appflowy lecture_ms=$lecture ecriture_ms=${chrono.elapsedMilliseconds}');
  });

  testWidgets('premier affichage (2 000 paragraphes)', (WidgetTester tester) async {
    final Stopwatch chrono = Stopwatch()..start();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [AppFlowyEditorLocalizations.delegate],
      home: Scaffold(
        body: AppFlowyEditor(
          editorState: EditorState(document: markdownToDocument(grandDocument(2000))),
        ),
      ),
    ));
    await tester.pump();
    // ignore: avoid_print
    print('MESURE appflowy affichage_ms=${chrono.elapsedMilliseconds}');
    expect(find.byType(AppFlowyEditor), findsOneWidget);
  });

  testWidgets("l'écran de démo se construit", (WidgetTester tester) async {
    await tester.pumpWidget(const PrototypeAppflowy());
    await tester.pump();
    expect(find.text('appflowy_editor'), findsOneWidget);
  });
}
