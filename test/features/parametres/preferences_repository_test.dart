import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/data/preferences_repository.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StockageFactice extends Mock implements SharedPreferences;

void main() {
  group('PreferencesRepository', () {
    test('sans préférence enregistrée : français et thème sombre', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final PreferencesRepository depot = PreferencesRepository(
        await SharedPreferences.getInstance(),
      );
      expect(depot.lire(), const PreferencesApp());
      expect(depot.lire().langue, LangueApp.francais);
      expect(depot.lire().modeTheme, ModeTheme.sombre);
    });

    test('relit ce qui a été enregistré', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final PreferencesRepository depot = PreferencesRepository(
        await SharedPreferences.getInstance(),
      );
      expect(await depot.enregistrerLangue(LangueApp.anglais), succesVide);
      expect(await depot.enregistrerModeTheme(ModeTheme.clair), succesVide);
      expect(
        depot.lire(),
        const PreferencesApp(
          langue: LangueApp.anglais,
          modeTheme: ModeTheme.clair,
        ),
      );
    });

    test('Mode Simple par défaut ; le Mode Avancé est relu', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final PreferencesRepository depot = PreferencesRepository(
        await SharedPreferences.getInstance(),
      );
      expect(depot.lire().modeInterface, ModeInterface.simple);
      expect(
        await depot.enregistrerModeInterface(ModeInterface.avance),
        succesVide,
      );
      expect(depot.lire().modeInterface, ModeInterface.avance);
    });

    test('une valeur inconnue retombe sur la valeur par défaut', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ClesPreferences.langue: 'klingon',
        ClesPreferences.modeTheme: 'fluo',
        ClesPreferences.modeInterface: 'expert',
      });
      final PreferencesRepository depot = PreferencesRepository(
        await SharedPreferences.getInstance(),
      );
      expect(depot.lire(), const PreferencesApp());
    });

    test('un refus de la plateforme devient un EchecPreferences', () async {
      final _StockageFactice stockage = _StockageFactice();
      when(() => stockage.setString(any(), any()))
          .thenAnswer((_) async => false);

      final Result<void> r = await PreferencesRepository(stockage)
          .enregistrerLangue(LangueApp.anglais);

      final Failure? failure = r.failureOuNull;
      expect(failure, isA<EchecPreferences>());
      expect((failure! as EchecPreferences).cle, ClesPreferences.langue);
    });

    test(
      'une exception devient un EchecPreferences qui garde la cause',
      () async {
        final _StockageFactice stockage = _StockageFactice();
        final Exception erreur = Exception('stockage corrompu');
        when(() => stockage.setString(any(), any())).thenThrow(erreur);

        final Result<void> r = await PreferencesRepository(stockage)
            .enregistrerModeTheme(ModeTheme.clair);

        expect(r.failureOuNull, isA<EchecPreferences>());
        expect(r.failureOuNull?.cause, same(erreur));
      },
    );
  });
}
