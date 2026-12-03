import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/entites/presentation/editeur/apercu_markdown.dart';
import 'package:projet_univers/features/entites/presentation/widgets/apercu_fiche_lien.dart';

void main() {
  test('extrait : texte lisible, sans titres ni balises, tronqué', () {
    expect(
      ApercuFicheLien.extrait(
        '# Titre\nFils de **Sogolon**, roi du [[Mali|Manden]].',
      ),
      'Fils de Sogolon, roi du Manden.',
    );
    final String long = ApercuFicheLien.extrait('mot ' * 200);
    expect(long.length, lessThanOrEqualTo(ApercuFicheLien.longueurExtrait + 1));
    expect(long, endsWith('…'));
  });

  late List<String> ouverts;

  Future<void> monter(WidgetTester tester) async {
    ouverts = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ApercuMarkdown(
            texte: '[[Mali]]',
            existe: (_) => true,
            surLien: ouverts.add,
            apercuLien: (String nom) => Text('APERCU $nom'),
          ),
        ),
      ),
    );
  }

  Offset lien(WidgetTester tester) =>
      tester.getTopLeft(find.textContaining('Mali', findRichText: true)) +
      const Offset(8, 8);

  testWidgets('survol : la mini-fiche apparaît puis disparaît', (
    WidgetTester tester,
  ) async {
    await monter(tester);
    final TestGesture souris = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await souris.addPointer(location: Offset.zero);
    addTearDown(souris.removePointer);
    await souris.moveTo(lien(tester));
    await tester.pump();
    expect(find.text('APERCU Mali'), findsOneWidget);
    await souris.moveTo(const Offset(5, 500));
    await tester.pump();
    expect(find.text('APERCU Mali'), findsNothing);
  });

  testWidgets('appui long : aperçu ; appui court : ouverture', (
    WidgetTester tester,
  ) async {
    await monter(tester);
    final TestGesture doigt = await tester.startGesture(lien(tester));
    // onTapDown arrive après kPressTimeout (100 ms).
    await tester.pump(ApercuMarkdown.dureeAppuiLong + kPressTimeout);
    await doigt.up();
    await tester.pump();
    expect(find.text('APERCU Mali'), findsOneWidget);
    expect(ouverts, isEmpty);
    // Toucher ailleurs ferme l'aperçu.
    await tester.tapAt(const Offset(5, 500));
    await tester.pump();
    expect(find.text('APERCU Mali'), findsNothing);

    await tester.tapAt(lien(tester));
    await tester.pump();
    expect(ouverts, <String>['Mali']);
    expect(find.text('APERCU Mali'), findsNothing);
  });
}
