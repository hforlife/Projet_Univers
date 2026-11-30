import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/schemas_natifs.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/champ_formulaire.dart';

void main() {
  group('Schémas natifs', () {
    test('un schéma par type, clés valides et uniques', () {
      expect(SchemasNatifs.tous, hasLength(TypeEntite.values.length));
      for (final TypeFiche t in SchemasNatifs.tous) {
        final List<String> cles = <String>[
          for (final DefinitionChamp c in t.champs) c.cle,
        ];
        expect(cles.toSet(), hasLength(cles.length), reason: t.code);
        for (final String c in cles) {
          expect(DefinitionChamp.formeCle.hasMatch(c), isTrue, reason: c);
          expect(DefinitionChamp.clesReservees, isNot(contains(c)));
        }
        expect(t.clesQuestions, hasLength(5));
      }
    });

    test('Personnage suit le cahier des charges', () {
      final TypeFiche p = SchemasNatifs.pour(TypeEntite.personnage);
      expect(p.champs.map((DefinitionChamp c) => c.cle), <String>[
        'statut',
        'age',
        'naissance',
        'mort',
        'origine',
        'affiliation',
        'pouvoirs',
        'apparence',
        'personnalite',
        'objectif',
        'peur',
      ]);
      expect(p.champ('statut')!.options, <String>['vivant', 'mort', 'inconnu']);
    });
  });

  group('RegistreTypes', () {
    final RegistreTypes registre = RegistreTypes.depuisConfig(
      typesPersonnalises: const <Object?>[
        <String, Object?>{
          'code': 'dynastie',
          'libelle': 'Dynastie',
          'dossier': 'Dynasties',
          'champs': <Object?>[
            <String, Object?>{
              'cle': 'fondateur',
              'libelle': 'Fondateur',
              'type': 'lien',
            },
          ],
        },
        // Invalides : ignorés sans erreur.
        <String, Object?>{'code': 'Pas Valide'},
        <String, Object?>{'code': 'personnage'},
        'n’importe quoi',
      ],
      champsPersonnalises: const <String, Object?>{
        'personnage': <Object?>[
          <String, Object?>{
            'cle': 'totem',
            'libelle': 'Totem',
            'type': 'texte',
          },
          // Doublon d'un champ natif et clé réservée : ignorés.
          <String, Object?>{'cle': 'statut', 'type': 'texte'},
          <String, Object?>{'cle': 'tags', 'type': 'texte'},
        ],
        'dynastie': <Object?>[
          <String, Object?>{
            'cle': 'devise',
            'libelle': 'Devise',
            'type': 'texte',
          },
        ],
      },
    );

    test('natifs + types personnalisés valides', () {
      expect(registre.types, hasLength(9));
      final TypeFiche d = registre.type('dynastie')!;
      expect(d.estPersonnalise, isTrue);
      expect(d.libelle, 'Dynastie');
      expect(d.dossier, 'Dynasties');
      expect(d.champs.map((DefinitionChamp c) => c.cle), <String>[
        'fondateur',
        'devise',
      ]);
    });

    test('champs personnalisés ajoutés après les champs natifs', () {
      final TypeFiche p = registre.type('personnage')!;
      expect(p.champs.last.cle, 'totem');
      expect(p.champs.last.libelle, 'Totem');
      expect(
        p.champs.where((DefinitionChamp c) => c.cle == 'statut'),
        hasLength(1),
      );
      expect(p.champ('tags'), isNull);
    });

    test('type d’une fiche : code, sinon dossier, sinon note', () {
      expect(registre.typePourFiche(code: 'lieu').code, 'lieu');
      expect(
        registre.typePourFiche(cheminRelatif: 'Personnages/Nami.md').code,
        'personnage',
      );
      expect(
        registre.typePourFiche(cheminRelatif: 'Dynasties/Keïta.md').code,
        'dynastie',
      );
      expect(
        registre.typePourFiche(code: 'inconnu', cheminRelatif: 'x.md').code,
        'note',
      );
    });

    test('code de nouveau type', () {
      expect(registre.codeTypeDisponible('royaume_perdu'), isTrue);
      expect(registre.codeTypeDisponible('dynastie'), isFalse);
      expect(registre.codeTypeDisponible('Pas valide'), isFalse);
    });

    test('aller-retour JSON d’un champ personnalisé', () {
      const DefinitionChamp c = DefinitionChamp(
        cle: 'rang',
        type: TypeChamp.choix,
        libelle: 'Rang',
        options: <String>['bas', 'haut'],
      );
      expect(DefinitionChamp.depuisJson(c.versJson()), c);
    });

    test('clé dérivée d’un libellé', () {
      expect(DefinitionChamp.cleDepuisLibelle('Totem sacré'), 'totem_sacre');
      expect(
        DefinitionChamp.cleDepuisLibelle('  Âge du cœur !'),
        'age_du_coeur',
      );
      expect(DefinitionChamp.cleDepuisLibelle('2e vie'), 'e_vie');
      expect(DefinitionChamp.cleDepuisLibelle('!!!'), '');
    });
  });

  group('Conversion des champs du formulaire', () {
    test('liens : affichage sans crochets, écriture avec', () {
      expect(ChampFormulaire.texteDe(TypeChamp.lien, '[[Wano]]'), 'Wano');
      expect(ChampFormulaire.valeurDe(TypeChamp.lien, 'Wano'), '[[Wano]]');
      expect(
        ChampFormulaire.valeurDe(TypeChamp.listeLiens, 'Zoro, [[Nami]], '),
        <String>['[[Zoro]]', '[[Nami]]'],
      );
      expect(
        ChampFormulaire.texteDe(TypeChamp.listeLiens, <Object?>[
          '[[A]]',
          '[[B]]',
        ]),
        'A, B',
      );
    });

    test('nombre : converti si possible, sinon texte gardé', () {
      expect(ChampFormulaire.valeurDe(TypeChamp.nombre, '19'), 19);
      expect(ChampFormulaire.valeurDe(TypeChamp.nombre, '2,5'), 2.5);
      expect(
        ChampFormulaire.valeurDe(TypeChamp.nombre, 'vers 300'),
        'vers 300',
      );
    });

    test('vide → retrait de la valeur', () {
      for (final TypeChamp t in TypeChamp.values) {
        expect(ChampFormulaire.valeurDe(t, '   '), isNull, reason: t.code);
      }
    });

    test('une valeur de forme inattendue n’est pas éditable', () {
      expect(
        ChampFormulaire.estEditable(TypeChamp.texte, <Object?>['a']),
        isFalse,
      );
      expect(
        ChampFormulaire.estEditable(TypeChamp.liste, <String, Object?>{}),
        isFalse,
      );
      expect(ChampFormulaire.estEditable(TypeChamp.liste, 'a, b'), isTrue);
    });

    test('Wikilien', () {
      expect(
        Wikilien.cible('[[Empire du Mali#Nord|le Mali]]'),
        'Empire du Mali',
      );
      expect(Wikilien.envelopper('[[Déjà]]'), '[[Déjà]]');
    });
  });
}
