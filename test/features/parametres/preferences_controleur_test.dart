import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/data/preferences_repository.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DepotFactice extends Mock implements PreferencesRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(LangueApp.francais);
    registerFallbackValue(ModeTheme.sombre);
  });

  group('PreferencesControleur', () {
    test('applique et enregistre un changement de thème', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final ProviderContainer conteneur = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(conteneur.dispose);

      expect(
        conteneur.read(preferencesControleurProvider),
        const PreferencesApp(),
      );
      final Result<void> r = await conteneur
          .read(preferencesControleurProvider.notifier)
          .changerModeTheme(ModeTheme.clair);

      expect(r.estSucces, isTrue);
      expect(
        conteneur.read(preferencesControleurProvider).modeTheme,
        ModeTheme.clair,
      );
      expect(prefs.getString(ClesPreferences.modeTheme), 'clair');
    });

    test("revient à l'état précédent si l'enregistrement échoue", () async {
      final _DepotFactice depot = _DepotFactice();
      when(depot.lire).thenReturn(const PreferencesApp());
      when(() => depot.enregistrerLangue(any())).thenAnswer(
        (_) async => const Echec<void>(
          EchecPreferences(message: 'refus', cle: ClesPreferences.langue),
        ),
      );
      final ProviderContainer conteneur = ProviderContainer(
        overrides: [preferencesRepositoryProvider.overrideWithValue(depot)],
      );
      addTearDown(conteneur.dispose);

      final Result<void> r = await conteneur
          .read(preferencesControleurProvider.notifier)
          .changerLangue(LangueApp.anglais);

      expect(r.failureOuNull, isA<EchecPreferences>());
      expect(
        conteneur.read(preferencesControleurProvider).langue,
        LangueApp.francais,
      );
    });
  });
}
