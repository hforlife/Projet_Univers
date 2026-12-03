import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> ouvrirDialogue(WidgetTester tester, ModeInterface mode) async {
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
          builder: (BuildContext context, Widget? enfant) =>
              PorteeModeInterface(mode: mode, child: enfant!),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => demanderRelation(context),
                child: const Text('ouvrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
  }

  /// Valeurs proposées par la liste des types (« » : nouveau type).
  List<String?> valeursTypes(WidgetTester tester) => <String?>[
    for (final DropdownMenuItem<String> i
        in tester
            .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
            .items!)
      i.value,
  ];

  testWidgets('Mode Simple : relation sans nouveau type ni précision', (
    WidgetTester tester,
  ) async {
    await ouvrirDialogue(tester, ModeInterface.simple);
    expect(valeursTypes(tester), isNot(contains('')));
    expect(valeursTypes(tester), contains('membre_de'));
    expect(find.text('Précision (facultative)'), findsNothing);
  });

  testWidgets('Mode Avancé : nouveau type et précision proposés', (
    WidgetTester tester,
  ) async {
    await ouvrirDialogue(tester, ModeInterface.avance);
    expect(valeursTypes(tester), contains(''));
    expect(find.text('Précision (facultative)'), findsOneWidget);
  });
}
