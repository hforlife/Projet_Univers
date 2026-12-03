import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/genre_univers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';

void main() {
  group('ConfigCoffre', () {
    final ConfigCoffre complete = ConfigCoffre(
      nom: 'Royaume de Kaabu',
      description: 'Un empire de griots et de forgerons.',
      couverture: 'Medias/couverture.png',
      modeleDepart: ModeleDepart.monUnivers,
      genre: GenreUnivers.fantasy,
      creeLe: DateTime.utc(2026, 11, 27, 10),
      typesPersonnalises: const <Object?>[
        <String, Object?>{'code': 'dynastie', 'libelle': 'Dynastie'},
      ],
    );

    test('aller-retour JSON sans perte', () {
      final Result<ConfigCoffre> relu = ConfigCoffre.depuisJson(
        complete.versTexteJson(),
      );
      expect(relu.valeurOuNull, complete);
    });

    test('conserve les clés inconnues, après les clés connues', () {
      final Map<String, Object?> json = complete.versJson()
        ..['pluginFutur'] = <String, Object?>{'actif': true}
        ..['zzz'] = 3;
      final ConfigCoffre relu = ConfigCoffre.depuisJson(jsonEncode(json))
          .valeurOuNull!;

      expect(relu.autres, <String, Object?>{
        'pluginFutur': <String, Object?>{'actif': true},
        'zzz': 3,
      });
      final List<String> cles = relu.versJson().keys.toList();
      expect(cles.take(ClesConfig.connues.length), ClesConfig.connues);
      expect(cles.skip(ClesConfig.connues.length), <String>[
        'pluginFutur',
        'zzz',
      ]);
    });

    test('le texte écrit est stable (même entrée, même sortie)', () {
      expect(complete.versTexteJson(), complete.versTexteJson());
      expect(complete.versTexteJson(), endsWith('}\n'));
      expect(complete.versTexteJson(), contains('"format": "projet-univers"'));
    });

    test('un JSON invalide donne un EchecFormat', () {
      expect(
        ConfigCoffre.depuisJson('{pas du json', source: 'x').failureOuNull,
        isA<EchecFormat>(),
      );
      expect(
        ConfigCoffre.depuisJson('[1, 2]').failureOuNull,
        isA<EchecFormat>(),
      );
    });

    test('un nom absent donne un EchecFormat', () {
      expect(
        ConfigCoffre.depuisJson('{"versionSchema": 1}').failureOuNull,
        isA<EchecFormat>(),
      );
    });

    test('un coffre au format plus récent est refusé', () {
      final Failure? f = ConfigCoffre.depuisJson(
        '{"versionSchema": 99, "nom": "Futur"}',
      ).failureOuNull;
      expect(f, isA<EchecFormat>());
      expect(f!.message, contains('99'));
    });

    test('les champs facultatifs absents prennent leur valeur par défaut', () {
      final ConfigCoffre c = ConfigCoffre.depuisJson(
        '{"versionSchema": 1, "nom": "Minimal"}',
      ).valeurOuNull!;
      expect(c.description, '');
      expect(c.couverture, isNull);
      expect(c.modeleDepart, isNull);
      expect(c.typesPersonnalises, isEmpty);
    });
  });
}
