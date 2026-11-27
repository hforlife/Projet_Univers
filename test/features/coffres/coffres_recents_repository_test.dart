import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/coffres/data/coffres_recents_repository.dart';
import 'package:projet_univers/features/coffres/domain/coffre_recent.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<CoffresRecentsRepository> depot([
    Map<String, Object> initial = const <String, Object>{},
  ]) async {
    SharedPreferences.setMockInitialValues(initial);
    return CoffresRecentsRepository(await SharedPreferences.getInstance());
  }

  CoffreRecent recent(String nom, int minute) => CoffreRecent(
    racine: '/coffres/$nom',
    nom: nom,
    ouvertLe: DateTime.utc(2026, 11, 27, 10, minute),
  );

  group('CoffresRecentsRepository', () {
    test('vide au départ', () async {
      expect((await depot()).lire(), isEmpty);
    });

    test('le dernier ouvert passe en tête, sans doublon', () async {
      final CoffresRecentsRepository d = await depot();
      await d.memoriser(recent('A', 1));
      await d.memoriser(recent('B', 2));
      await d.memoriser(recent('A', 3));
      expect(d.lire(), <CoffreRecent>[recent('A', 3), recent('B', 2)]);
    });

    test('garde au plus ${CoffresRecentsRepository.maximum} entrées', () async {
      final CoffresRecentsRepository d = await depot();
      for (int i = 0; i < 15; i++) {
        await d.memoriser(recent('C$i', i));
      }
      final List<CoffreRecent> liste = d.lire();
      expect(liste, hasLength(CoffresRecentsRepository.maximum));
      expect(liste.first.nom, 'C14');
    });

    test('oublier retire une entrée', () async {
      final CoffresRecentsRepository d = await depot();
      await d.memoriser(recent('A', 1));
      await d.memoriser(recent('B', 2));
      await d.oublier('/coffres/B');
      expect(d.lire(), <CoffreRecent>[recent('A', 1)]);
    });

    test('une valeur illisible donne une liste vide', () async {
      final CoffresRecentsRepository d = await depot(<String, Object>{
        CoffresRecentsRepository.cle: '{pas une liste',
      });
      expect(d.lire(), isEmpty);
    });

    test('les entrées incomplètes sont ignorées', () async {
      final CoffresRecentsRepository d = await depot(<String, Object>{
        CoffresRecentsRepository.cle:
            '[{"racine":"/x"},{"racine":"/y","nom":"Y",'
            '"ouvertLe":"2026-11-27T10:00:00.000Z"}]',
      });
      expect(d.lire().single.nom, 'Y');
    });
  });
}
