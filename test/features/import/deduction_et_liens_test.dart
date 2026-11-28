import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/deduction_type.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

void main() {
  group('Déduction du type', () {
    final RegistreTypes registre = RegistreTypes.depuisConfig(
      typesPersonnalises: const <Object?>[
        <String, Object?>{
          'code': 'dynastie',
          'libelle': 'Dynastie',
          'dossier': 'Dynasties',
        },
      ],
    );
    String type({String? code, String chemin = 'x.md', List<String>? tags}) =>
        registre
            .typePourFiche(
              code: code,
              cheminRelatif: chemin,
              tags: tags ?? const <String>[],
            )
            .code;

    test('normalisation : casse, accents, pluriel', () {
      expect(DeductionType.normaliser('  Événements '), 'evenement');
      expect(DeductionType.normaliser('Lieux'), 'lieu');
      expect(DeductionType.normaliser('PNJ'), 'pnj');
      expect(DeductionType.normaliser('pays'), 'pay');
    });

    test('front-matter : code connu, ou mot qui désigne un type', () {
      expect(type(code: 'lieu'), 'lieu');
      expect(type(code: 'Personnage'), 'personnage');
      expect(type(code: 'character'), 'personnage');
      expect(type(code: 'Dynastie'), 'dynastie');
      // `type:` inconnu : on regarde le dossier.
      expect(type(code: 'brouillon_x', chemin: 'Lieux/a.md'), 'lieu');
    });

    test('dossier : du plus profond au plus haut, synonymes', () {
      expect(type(chemin: 'Personnages/a.md'), 'personnage');
      expect(type(chemin: 'Characters/a.md'), 'personnage');
      expect(type(chemin: 'Monde/Evenements/a.md'), 'evenement');
      expect(type(chemin: 'Lieux/Personnages/a.md'), 'personnage');
      expect(type(chemin: 'Dynasties/a.md'), 'dynastie');
      expect(type(chemin: 'Bestiaire/a.md'), 'espece');
      expect(type(chemin: 'Archives/a.md'), 'note');
      // Le nom du fichier ne compte pas.
      expect(type(chemin: 'Lieu.md'), 'note');
    });

    test('tags en dernier recours, sinon note', () {
      expect(type(tags: <String>['arc', 'monde/lieu']), 'lieu');
      expect(type(chemin: 'Objets/a.md', tags: <String>['lieu']), 'objet');
      expect(type(), 'note');
    });
  });

  group('Liens à la façon d’Obsidian', () {
    test('clé de cible : casse, .md, / initial, antislash', () {
      expect(Wikilien.cleCible('Lieux/Niani.md'), 'lieux/niani');
      expect(Wikilien.cleCible('/Niani'), 'niani');
      expect(Wikilien.cleCible(r'Lieux\Niani'), 'lieux/niani');
      expect(Wikilien.cleCible(' NIANI '), 'niani');
    });

    test('pièces jointes reconnues par leur extension', () {
      expect(Wikilien.visePieceJointe('carte.png'), isTrue);
      expect(Wikilien.visePieceJointe('Medias/plan.PDF'), isTrue);
      expect(Wikilien.visePieceJointe('Tableau.canvas'), isTrue);
      expect(Wikilien.visePieceJointe('Tome 1.2'), isFalse);
      expect(Wikilien.visePieceJointe('Niani.md'), isFalse);
      expect(Wikilien.visePieceJointe('.png'), isFalse);
    });

    test('clés de chemin : chaque fin de chemin avec un dossier', () {
      expect(Wikilien.clesChemin('Monde/Lieux/Niani.md'), <String>[
        'monde/lieux/niani',
        'lieux/niani',
      ]);
      expect(Wikilien.clesChemin('Niani.md'), isEmpty);
    });

    test('réécriture en texte : le lien entier est remplacé', () {
      final (String t, int n) = Wikilien.reecrireEnTexte(
        'Voir [[Niani|la cité]], [[Kirina#Bataille]] et `[[code]]`.',
        (LienTrouve l) => l.affichage,
      );
      expect(t, 'Voir la cité, Kirina#Bataille et `[[code]]`.');
      expect(n, 2);
    });
  });
}
