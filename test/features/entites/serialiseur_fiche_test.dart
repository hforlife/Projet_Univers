import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:yaml/yaml.dart';

import 'fiches_exemples.dart';

Entite lire(String chemin) => SerialiseurFiche.lire(
  fichesExemples[chemin]!,
  chemin: chemin,
).valeurOuNull!;

/// Front-matter d'un texte, relu avec le paquet yaml.
Map<Object?, Object?> enTete(String texte) {
  final String sans = texte.replaceFirst('﻿', '').replaceAll('\r\n', '\n');
  final RegExpMatch m = RegExp(
    r'^---\n([\s\S]*?)^(?:---|\.\.\.)$',
    multiLine: true,
  ).firstMatch(sans)!;
  return (loadYaml(m.group(1)!) as Map<Object?, Object?>?) ??
      <Object?, Object?>{};
}

void main() {
  test('il y a bien vingt fiches d’exemple', () {
    expect(fichesExemples, hasLength(20));
  });

  group('Aller-retour sans modification : octet pour octet', () {
    for (final MapEntry<String, String> e in fichesExemples.entries) {
      test(e.key, () {
        final Entite f = lire(e.key);
        expect(SerialiseurFiche.ecrire(f), e.value);
      });
    }
  });

  group('Aller-retour après modification : rien d’autre ne change', () {
    for (final MapEntry<String, String> e in fichesExemples.entries) {
      test(e.key, () {
        final Entite origine = lire(e.key);
        final Entite modifiee = origine
            .avecValeur('ajout_test', 'valeur ajoutée')
            .avecCorps('${origine.corps}Ligne ajoutée.\n');
        final String texte = SerialiseurFiche.ecrire(modifiee);
        final Entite relue = SerialiseurFiche.lire(
          texte,
          chemin: e.key,
        ).valeurOuNull!;

        // Toutes les clés d'origine, dans le même ordre relatif, mêmes
        // valeurs. (La clé NOUVELLE peut être insérée à sa place
        // alphabétique par yaml_edit si les clés étaient déjà triées.)
        expect(
          relue.donnees.keys.where((String k) => k != 'ajout_test').toList(),
          origine.donnees.keys.toList(),
        );
        for (final String cle in origine.donnees.keys) {
          expect(
            Entite.valeursEgales(relue.donnees[cle], origine.donnees[cle]),
            isTrue,
            reason: cle,
          );
        }
        expect(relue.valeur('ajout_test'), 'valeur ajoutée');
        expect(relue.corps, '${origine.corps}Ligne ajoutée.\n');
        // BOM et fins de ligne respectés.
        expect(texte.startsWith('﻿'), e.value.startsWith('﻿'));
        expect(texte.contains('\r\n'), e.value.contains('\r\n'));
      });
    }
  });

  group('Lecture', () {
    test('accesseurs typés d’une fiche complète', () {
      final Entite f = lire('Personnages/Monkey D. Luffy.md');
      expect(f.id, '01JD3Q8Z5K7M2N4P6R8T0V2X4Y');
      expect(f.codeType, 'personnage');
      expect(f.titre, 'Monkey D. Luffy');
      expect(f.alias, <String>['Luffy', 'Chapeau de paille']);
      expect(f.tags, <String>['arc/elbaph']);
      expect(f.valeur('age'), 19);
      expect(f.corps, 'Capitaine de l’équipage. Ami de [[Roronoa Zoro]].\n');
    });

    test('fiche Obsidian : titre du fichier, `aliases`, tags en chaîne', () {
      final Entite f = lire('Lieux/Wano.md');
      expect(f.titre, 'Wano');
      expect(f.cleAlias, 'aliases');
      expect(f.alias, <String>['Pays des Wa']);
      expect(f.tags, <String>['pays', 'samouraïs']);
      expect(f.id, isNull);
    });

    test('tags avec dièse', () {
      expect(lire('Notes/Tags.md').tags, <String>['arc/elbaph', 'monde/ciel']);
    });

    test('sans en-tête : tout est corps', () {
      final Entite f = lire('Notes/Idées en vrac.md');
      expect(f.donnees, isEmpty);
      expect(f.corps, fichesExemples['Notes/Idées en vrac.md']);
    });

    test('un séparateur dans le corps ne coupe pas l’en-tête', () {
      expect(lire('Notes/Séparateurs.md').corps, 'Avant\n\n---\n\nAprès\n');
    });

    test('un YAML invalide donne un EchecFormat', () {
      final Result<Entite> r = SerialiseurFiche.lire(
        '---\ntitre: [non fermé\n---\n',
        chemin: 'x.md',
      );
      expect(r.failureOuNull, isA<EchecFormat>());
    });

    test('un en-tête qui n’est pas une table est refusé', () {
      expect(
        SerialiseurFiche.lire(
          '---\n- a\n- b\n---\n',
          chemin: 'x.md',
        ).failureOuNull,
        isA<EchecFormat>(),
      );
    });
  });

  group('Écriture', () {
    test('modifier une clé garde les commentaires des autres', () {
      final Entite f = lire('Personnages/Nami.md')
          .avecValeur('statut', 'vivant');
      final String t = SerialiseurFiche.ecrire(f);
      expect(t, contains('# Fiche écrite dans Obsidian'));
      expect(t, contains('# surnom'));
      expect(t, contains('statut: vivant'));
    });

    test('retirer une valeur retire la clé', () {
      final Entite f = lire('Evenements/Bataille de Kirina.md')
          .avecValeur('importance', null);
      final String t = SerialiseurFiche.ecrire(f);
      expect(t, isNot(contains('importance')));
      expect(
        enTete(t)['deroulement'],
        'Les armées se font face.\nSoumaoro est vaincu.\n',
      );
    });

    test('changer le titre d’une fiche Obsidian sans titre ajoute la clé', () {
      final Entite f = lire('Lieux/Wano.md').avecTitre('Pays de Wano');
      expect(enTete(SerialiseurFiche.ecrire(f))['titre'], 'Pays de Wano');
    });

    test('remettre le nom du fichier comme titre ne touche à rien', () {
      final Entite f = lire('Lieux/Wano.md').avecTitre('Wano');
      expect(f.estModifiee, isFalse);
      expect(SerialiseurFiche.ecrire(f), fichesExemples['Lieux/Wano.md']);
    });

    test('tags inchangés : la forme « a, b » d’origine est gardée', () {
      final Entite f = lire('Lieux/Wano.md')
          .avecTags(<String>['pays', 'samouraïs']);
      expect(f.estModifiee, isFalse);
    });

    test('ajouter un en-tête à une note qui n’en avait pas', () {
      final Entite f = lire('Notes/Idées en vrac.md')
          .avecValeur('type', 'note');
      final String t = SerialiseurFiche.ecrire(f);
      expect(t, startsWith('---\ntype: note\n---\n# Idées'));
    });

    test('fiche neuve : ordre stable des clés et liens entre guillemets', () {
      const Entite neuve = Entite(
        donnees: <String, Object?>{
          'tags': <Object?>['arc/elbaph'],
          'statut': 'vivant',
          'titre': 'Roronoa Zoro',
          'type': 'personnage',
          'id': '01JD3Q8Z5K7M2N4P6R8T0V2X5B',
          'affiliation': <Object?>['[[Équipage du Chapeau de paille]]'],
          'alias': <Object?>['Zoro'],
        },
        corps: 'Sabreur.\n',
      );
      final String t = SerialiseurFiche.ecrire(neuve);
      final List<String> cles = enTete(t).keys.cast<String>().toList();
      expect(cles, <String>[
        'id',
        'type',
        'titre',
        'alias',
        'statut',
        'affiliation',
        'tags',
      ]);
      expect(t, contains('"[[Équipage du Chapeau de paille]]"'));
      expect(t, endsWith('---\nSabreur.\n'));
    });
  });
}
