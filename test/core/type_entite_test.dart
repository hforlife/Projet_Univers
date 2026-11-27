import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/domain/type_entite.dart';

void main() {
  group('TypeEntite', () {
    test('contient les huit types de la V1', () {
      expect(TypeEntite.values.map((TypeEntite t) => t.code), <String>[
        'personnage',
        'lieu',
        'faction',
        'evenement',
        'pouvoir',
        'objet',
        'espece',
        'note',
      ]);
    });

    test('les dossiers correspondent à la structure du coffre', () {
      expect(TypeEntite.values.map((TypeEntite t) => t.dossier), <String>[
        'Personnages',
        'Lieux',
        'Factions',
        'Evenements',
        'Pouvoirs',
        'Objets',
        'Especes',
        'Notes',
      ]);
    });

    test('depuisCode tolère la casse et les espaces', () {
      expect(TypeEntite.depuisCode('personnage'), TypeEntite.personnage);
      expect(TypeEntite.depuisCode('  Lieu '), TypeEntite.lieu);
      expect(TypeEntite.depuisCode('EVENEMENT'), TypeEntite.evenement);
    });

    test('depuisCode renvoie null pour un type inconnu', () {
      expect(TypeEntite.depuisCode('vaisseau'), isNull);
      expect(TypeEntite.depuisCode(''), isNull);
    });
  });
}
