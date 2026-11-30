import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/theme_app.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/editeur_toile_vue.dart';
import 'package:projet_univers/features/toiles/presentation/peintre_toile.dart';

import 'moteur_toile_test.dart' show exemple;

void main() {
  late EditeurToile editeur;
  late List<ConnexionToile> nouvelles;
  late bool accepterSuppression;
  late List<ConnexionToile> suppressions;

  Future<EditeurToileVueState> monter(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    nouvelles = <ConnexionToile>[];
    suppressions = <ConnexionToile>[];
    accepterSuppression = true;
    editeur = EditeurToile(
      toile: exemple(),
      enregistrer: (Toile t) async => Succes<Toile>(t),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeApp.sombre,
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object?>>[
          ...GlobalMaterialLocalizations.delegates,
          ...AppLocalizations.localizationsDelegates,
        ],
        home: Scaffold(
          body: EditeurToileVue(
            editeur: editeur,
            surNouvelleFleche: (ConnexionToile c) async => nouvelles.add(c),
            demanderSuppressionFleche: (ConnexionToile c) async {
              suppressions.add(c);
              return accepterSuppression;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    return tester.state<EditeurToileVueState>(find.byType(EditeurToileVue));
  }

  Future<void> demonter(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    editeur.dispose();
    await tester.pump(const Duration(seconds: 3));
  }

  Offset ecran(EditeurToileVueState s, Offset monde) =>
      s.camera.value.versEcran(monde);

  testWidgets('glisser la poignée droite d’une carte trace une flèche', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    editeur.selectionner('a');
    await tester.pump();
    final Offset poignee = ecran(
      s,
      PeintreToile.poigneesFleche(
        GeometrieToile.rect(editeur.element('a')!),
        s.camera.value.echelle,
      )[CoteToile.droite]!,
    );
    final TestGesture g = await tester.startGesture(
      poignee,
      kind: PointerDeviceKind.mouse,
    );
    await g.moveBy(const Offset(40, 40));
    await g.moveTo(ecran(s, const Offset(450, 230))); // carte c
    await tester.pump();
    expect(editeur.cibleConnexion, 'c');
    await g.up();
    await tester.pump();
    expect(nouvelles.single.de, 'a');
    expect(nouvelles.single.vers, 'c');
    expect(nouvelles.single.coteDe, CoteToile.droite);
    // La carte n'a pas bougé : c'était une flèche, pas un glissement.
    expect(editeur.element('a')!.x, 0);
    await demonter(tester);
  });

  testWidgets('double-clic : édition sur place ; Retour arrière efface du '
      'texte, pas la carte', (WidgetTester tester) async {
    final EditeurToileVueState s = await monter(tester);
    final Offset p = ecran(s, const Offset(150 + 50, 30)); // carte b
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(p);
    await tester.pumpAndSettle();
    expect(find.byKey(ClesEditeurToile.edition), findsOneWidget);
    await tester.enterText(find.byKey(ClesEditeurToile.edition), 'b!!');
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(editeur.element('b'), isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(ClesEditeurToile.edition), findsNothing);
    expect((editeur.element('b')! as ElementTexte).texte, 'b!');
    // Une seule commande : annuler rend le texte d'origine.
    editeur.annuler();
    expect((editeur.element('b')! as ElementTexte).texte, 'b');
    await demonter(tester);
  });

  testWidgets('flèche : clic pour la choisir, menu « Trait droit », '
      'suppression refusée puis acceptée', (WidgetTester tester) async {
    final EditeurToileVueState s = await monter(tester);
    final ConnexionToile bc = editeur.toile.connexions.last;
    final Offset milieu = ecran(s, editeur.tracer(bc)!.milieu);
    await tester.tapAt(milieu);
    await tester.pump(const Duration(milliseconds: 400));
    expect(editeur.connexionSelectionnee, 'bc');

    await tester.tapAt(milieu, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trait droit'));
    await tester.pumpAndSettle();
    expect(editeur.connexion!.trace, TraceFleche.droit);

    accepterSuppression = false;
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(suppressions.single.id, 'bc');
    expect(editeur.toile.connexions, hasLength(2), reason: 'refusée');

    accepterSuppression = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(editeur.toile.connexions.map((ConnexionToile c) => c.id), <String>[
      'ab',
    ]);
    await demonter(tester);
  });
}
