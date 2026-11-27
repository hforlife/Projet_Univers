import 'package:editeur_re/exemple.dart';
import 'package:editeur_re/main.dart';
import 'package:editeur_re/wikilinks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';

void main() {
  test('aller-retour Markdown', () {
    final CodeLineEditingController c = CodeLineEditingController.fromText(ficheExemple);
    final String sortie = c.text;
    // ignore: avoid_print
    print('MESURE re entete_identique=${sortie == ficheExemple} '
        'corps_identique=${CodeLineEditingController.fromText(corpsExemple).text == corpsExemple} '
        'wikilinks=${compterWikilinks(sortie)}/${compterWikilinks(ficheExemple)}');
    expect(sortie, ficheExemple);
  });

  test("l'aperçu convertit les trois formes de wikilinks", () {
    expect(wikilinksVersLiens('[[Mansa Kouyaté]]'), '[Mansa Kouyaté](wiki:Mansa%20Kouyat%C3%A9)');
    expect(wikilinksVersLiens('[[Tombouctou|la cité]]'), '[la cité](wiki:Tombouctou)');
    expect(wikilinksVersLiens('[[Souffle#Niveaux]]'), '[Souffle#Niveaux](wiki:Souffle)');
    expect(retirerEntete(ficheExemple), corpsExemple);
  });

  test('vitesse de chargement (2 000 paragraphes)', () {
    final String grand = grandDocument(2000);
    final Stopwatch chrono = Stopwatch()..start();
    final CodeLineEditingController c = CodeLineEditingController.fromText(grand);
    final int lecture = chrono.elapsedMilliseconds;
    chrono.reset();
    final String sortie = c.text;
    // ignore: avoid_print
    print('MESURE re lecture_ms=$lecture ecriture_ms=${chrono.elapsedMilliseconds}');
    expect(sortie, grand);
  });

  testWidgets('premier affichage (2 000 paragraphes)', (WidgetTester tester) async {
    final Stopwatch chrono = Stopwatch()..start();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CodeEditor(
          controller: CodeLineEditingController.fromText(grandDocument(2000)),
          wordWrap: true,
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // ignore: avoid_print
    print('MESURE re affichage_ms=${chrono.elapsedMilliseconds}');
    expect(find.byType(CodeEditor), findsOneWidget);
  });

  testWidgets("l'écran de démo se construit", (WidgetTester tester) async {
    await tester.pumpWidget(const PrototypeRe());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('re_editor + aperçu'), findsOneWidget);
  });
}
