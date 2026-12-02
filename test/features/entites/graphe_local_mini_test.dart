import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/entites/presentation/widgets/graphe_local_mini.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:shared_preferences/shared_preferences.dart';

NoeudGraphe noeud(String id) => NoeudGraphe(
  id: id,
  titre: id,
  type: 'personnage',
  chemin: 'Personnages/$id.md',
);

Future<void> monter(
  WidgetTester tester,
  GrapheDonnees graphe,
  Widget enfant,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        grapheCoffreProvider.overrideWith((Ref ref) async => graphe),
        // Le voisinage lu dans l'index : ici, le graphe entier suffit.
        grapheLocalProvider.overrideWith(
          (Ref ref, (String, int) _) async => graphe,
        ),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object?>>[
          ...GlobalMaterialLocalizations.delegates,
          ...AppLocalizations.localizationsDelegates,
        ],
        home: Scaffold(body: SizedBox(width: 320, child: enfant)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fiche sans voisin : état vide et « Relier à une autre fiche »', (
    WidgetTester tester,
  ) async {
    int relier = 0;
    await monter(
      tester,
      GrapheDonnees.brut(
        noeuds: <NoeudGraphe>[noeud('a'), noeud('b')],
        aretes: const <AreteGraphe>[],
      ),
      GrapheLocalMini(id: 'a', surRelier: () => relier++),
    );
    expect(find.textContaining('n’est reliée à aucune autre'), findsOneWidget);
    await tester.tap(find.byKey(GrapheLocalMini.cleRelier));
    expect(relier, 1);
    expect(find.text('Relier à une autre fiche'), findsOneWidget);
  });

  testWidgets('fiche reliée : la miniature se dessine, sans état vide', (
    WidgetTester tester,
  ) async {
    await monter(
      tester,
      GrapheDonnees.brut(
        noeuds: <NoeudGraphe>[noeud('a'), noeud('b'), noeud('c')],
        aretes: const <AreteGraphe>[
          AreteGraphe(source: 0, cible: 1, genre: GenreArete.lien),
          AreteGraphe(source: 1, cible: 2, genre: GenreArete.lien),
        ],
      ),
      const GrapheLocalMini(id: 'a', profondeur: 1),
    );
    expect(find.byKey(GrapheLocalMini.cleRelier), findsNothing);
    expect(
      find.descendant(
        of: find.byType(GrapheLocalMini),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });
}
