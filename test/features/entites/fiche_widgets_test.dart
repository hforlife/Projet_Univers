import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/entites/domain/schemas_natifs.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/editeur/apercu_markdown.dart';
import 'package:projet_univers/features/entites/presentation/widgets/champ_formulaire.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneau_questions.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> monter(WidgetTester tester, Widget enfant) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object?>>[
          ...GlobalMaterialLocalizations.delegates,
          ...AppLocalizations.localizationsDelegates,
        ],
        home: Scaffold(body: SingleChildScrollView(child: enfant)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final TypeFiche personnage = SchemasNatifs.pour(TypeEntite.personnage);

  testWidgets('questions guides en français, masquables', (
    WidgetTester tester,
  ) async {
    String? reponse;
    await monter(
      tester,
      PanneauQuestions(
        type: personnage,
        surRepondre: (String q) => reponse = q,
      ),
    );
    expect(find.text('Question guide'), findsOneWidget);
    expect(find.text('Que veut ce personnage plus que tout ?'), findsOneWidget);

    // Une question à la fois ; « Autre question » passe à la suivante.
    await tester.tap(find.byKey(ClesQuestions.autre));
    await tester.pump();
    expect(find.text('Que veut ce personnage plus que tout ?'), findsNothing);
    await tester.tap(find.byKey(ClesQuestions.repondre));
    expect(reponse, isNotNull);

    await tester.tap(find.byTooltip('Masquer les questions'));
    await tester.pumpAndSettle();
    expect(find.text('Question guide'), findsNothing);
    expect(find.text('Afficher les questions guides'), findsOneWidget);
  });

  testWidgets('champ à choix : libellés traduits, valeur YAML écrite', (
    WidgetTester tester,
  ) async {
    Object? valeur = 'absent';
    await monter(
      tester,
      ChampFormulaire(
        definition: personnage.champ('statut')!,
        valeur: null,
        surChangement: (Object? v) => valeur = v,
      ),
    );
    expect(find.text('Statut'), findsOneWidget);
    await tester.tap(find.text('—'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mort').last);
    await tester.pumpAndSettle();
    expect(valeur, 'mort');
  });

  testWidgets('aperçu : liens cliquables, liens cassés distincts', (
    WidgetTester tester,
  ) async {
    final List<String> cliques = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: ApercuMarkdown(
              texte:
                  'Ami de [[Zoro|le sabreur]] et de [[Inconnu]].\n\n'
                  '`[[En code]]`',
              existe: (String nom) => nom == 'Zoro',
              surLien: cliques.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    TextSpan span(String texte) {
      for (final RichText r in tester.widgetList<RichText>(
        find.byType(RichText),
      )) {
        TextSpan? trouve;
        r.text.visitChildren((InlineSpan s) {
          if (s is TextSpan && s.text == texte) trouve = s;
          return trouve == null;
        });
        if (trouve != null) return trouve!;
      }
      throw StateError('Texte introuvable : $texte');
    }

    final TextSpan ok = span('le sabreur');
    final TextSpan casse = span('Inconnu');
    // Lien existant : surligné ; lien cassé : souligné en pointillés.
    expect(ok.style?.decoration, TextDecoration.none);
    expect(ok.style?.backgroundColor, isNotNull);
    expect(casse.style?.decoration, TextDecoration.underline);
    expect(casse.style?.decorationStyle, TextDecorationStyle.dashed);
    expect(casse.style?.color, isNot(ok.style?.color));
    // Le lien dans du code reste du texte.
    expect(
      find.textContaining('[[En code]]', findRichText: true),
      findsOneWidget,
    );

    (ok.recognizer! as TapGestureRecognizer).onTap!();
    (casse.recognizer! as TapGestureRecognizer).onTap!();
    expect(cliques, <String>['Zoro', 'Inconnu']);
  });

  testWidgets('champ lien : saisie sans crochets, valeur avec', (
    WidgetTester tester,
  ) async {
    Object? valeur;
    await monter(
      tester,
      ChampFormulaire(
        definition: personnage.champ('origine')!,
        valeur: '[[Fuchsia]]',
        surChangement: (Object? v) => valeur = v,
      ),
    );
    expect(find.text('Fuchsia'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Village de Fuchsia');
    expect(valeur, '[[Village de Fuchsia]]');
  });
}
