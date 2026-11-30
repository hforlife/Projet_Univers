import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/theme_app.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/editeur_toile_vue.dart';

import 'moteur_toile_test.dart' show exemple;

void main() {
  late EditeurToile editeur;

  Future<EditeurToileVueState> monter(
    WidgetTester tester, {
    Toile? toile,
    VoidCallback? surRafraichir,
  }) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    editeur = EditeurToile(
      toile: toile ?? exemple(),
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
          body: EditeurToileVue(editeur: editeur, surRafraichir: surRafraichir),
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

  testWidgets('souris : glisser une carte la déplace (une commande)', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    final double e = s.camera.value.echelle;
    final TestGesture g = await tester.startGesture(
      ecran(s, const Offset(450, 230)), // carte c
      kind: PointerDeviceKind.mouse,
    );
    await g.moveBy(const Offset(30, 0));
    await g.moveBy(const Offset(70, 40));
    await g.up();
    await tester.pump();
    expect(editeur.selection, <String>{'c'});
    expect(editeur.element('c')!.x, closeTo(400 + 100 / e, 1));
    expect(editeur.element('c')!.y, closeTo(200 + 40 / e, 1));
    expect(editeur.historique.peutAnnuler, isTrue);

    // Ctrl+Z annule.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(editeur.element('c')!.x, 400);
    await demonter(tester);
  });

  testWidgets('souris : lasso sur le fond, puis Suppr', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    final TestGesture g = await tester.startGesture(
      ecran(s, const Offset(-60, -60)),
      kind: PointerDeviceKind.mouse,
    );
    await g.moveTo(ecran(s, const Offset(150, 30)));
    await g.moveTo(ecran(s, const Offset(300, 150)));
    await g.up();
    await tester.pump();
    expect(editeur.selection, <String>{'g', 'a', 'b'});

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(editeur.toile.elements.map((ElementToile x) => x.id), <String>['c']);
    await demonter(tester);
  });

  testWidgets('tactile : un doigt déplace la vue, deux doigts zooment', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    final CameraToile avant = s.camera.value;
    final TestGesture g = await tester.startGesture(
      ecran(s, const Offset(-300, 400)), // fond
    );
    await g.moveBy(const Offset(20, 0));
    await g.moveBy(const Offset(60, 30));
    await g.up();
    await tester.pump();
    expect(s.camera.value.decalage, avant.decalage + const Offset(80, 30));
    expect(editeur.selection, isEmpty, reason: 'pas de lasso au doigt');

    final double echelle = s.camera.value.echelle;
    final TestGesture d1 = await tester.startGesture(
      const Offset(500, 400),
      pointer: 7,
    );
    final TestGesture d2 = await tester.startGesture(
      const Offset(600, 400),
      pointer: 8,
    );
    await d1.moveBy(const Offset(-50, 0));
    await d2.moveBy(const Offset(50, 0));
    await tester.pump();
    await d1.up();
    await d2.up();
    await tester.pump();
    // Doigts écartés : zoom avant (le rapport exact dépend de l’instant
    // où le geste est reconnu).
    expect(s.camera.value.echelle, greaterThan(echelle * 1.25));
    await demonter(tester);
  });

  testWidgets('Ctrl + molette zoome, molette seule déplace', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    final double echelle = s.camera.value.echelle;
    final TestPointer souris = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(souris.hover(const Offset(600, 400)));
    final Offset decalage = s.camera.value.decalage;
    await tester.sendEventToBinding(souris.scroll(const Offset(0, 100)));
    await tester.pump();
    expect(s.camera.value.decalage, decalage - const Offset(0, 100));
    expect(s.camera.value.echelle, echelle);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(souris.scroll(const Offset(0, -300)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(s.camera.value.echelle, greaterThan(echelle));
    await demonter(tester);
  });

  testWidgets('double-clic sur le fond : nouvelle carte texte', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    final Offset p = ecran(s, const Offset(-300, 400));
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(p);
    await tester.pumpAndSettle();
    expect(editeur.toile.elements, hasLength(5));
    expect(editeur.elementsSelectionnes.single, isA<ElementTexte>());
    await demonter(tester);
  });

  testWidgets('barre d’outils : grille, tout voir, aligner, annuler', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    await tester.tap(find.byKey(ClesEditeurToile.grille));
    await tester.pump();
    expect(editeur.grille, isTrue);

    s.camera.value = const CameraToile(echelle: 3);
    await tester.tap(find.byKey(ClesEditeurToile.toutVoir));
    await tester.pump();
    expect(s.camera.value.echelle, lessThanOrEqualTo(1));
    expect(find.textContaining('%'), findsOneWidget);

    editeur
      ..selectionner('a')
      ..selectionner('c', basculer: true);
    await tester.pump();
    await tester.tap(find.byKey(ClesEditeurToile.aligner));
    await tester.pumpAndSettle();
    await tester.tap(find.text('En haut'));
    await tester.pumpAndSettle();
    expect(editeur.element('c')!.y, editeur.element('a')!.y);
    await tester.tap(find.byKey(ClesEditeurToile.annuler));
    await tester.pump();
    expect(editeur.element('c')!.y, 200);
    await demonter(tester);
  });

  testWidgets('barre d’outils : disposer, rafraîchir (toile générée)', (
    WidgetTester tester,
  ) async {
    int rafraichi = 0;
    await monter(tester, surRafraichir: () => rafraichi++);
    // Toile ordinaire : pas de bouton « Rafraîchir ».
    expect(find.byKey(ClesEditeurToile.rafraichir), findsNothing);
    final Map<String, num> avant = <String, num>{
      for (final ElementToile e in editeur.toile.elements) e.id: e.x,
    };
    await tester.tap(find.byKey(ClesEditeurToile.disposer));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arbre ↓').last);
    await tester.pumpAndSettle();
    expect(
      editeur.toile.elements.any((ElementToile e) => e.x != avant[e.id]),
      isTrue,
    );
    await demonter(tester);

    await monter(
      tester,
      toile: exemple().copier(
        brut: <String, Object?>{
          GenerationToile.cle: const ParametresGeneration(racine: 'x')
              .versJson(),
        },
      ),
      surRafraichir: () => rafraichi++,
    );
    await tester.tap(find.byKey(ClesEditeurToile.rafraichir));
    expect(rafraichi, 1);
    await demonter(tester);
  });

  testWidgets('mini-carte : un toucher y déplace la vue', (
    WidgetTester tester,
  ) async {
    final EditeurToileVueState s = await monter(tester);
    final CameraToile avant = s.camera.value;
    final Rect mini = tester.getRect(find.byKey(ClesEditeurToile.miniCarte));
    await tester.tapAt(mini.bottomRight - const Offset(15, 15));
    await tester.pump();
    expect(s.camera.value.decalage, isNot(avant.decalage));
    expect(s.camera.value.echelle, avant.echelle);
    await demonter(tester);
  });
}
