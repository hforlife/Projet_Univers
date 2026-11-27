import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/domain/compteur_mots.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/suggestions_liens.dart';
import 'package:projet_univers/features/entites/presentation/editeur/editeur_markdown.dart';

void main() {
  group('Wikilien.extraire', () {
    test('les trois formes, avec positions exactes', () {
      const String t = 'A [[Luffy]], B [[Zoro|le sabreur]], C [[Wano#Acte 3]].';
      final List<LienTrouve> l = Wikilien.extraire(t);
      expect(l.map((LienTrouve e) => e.cible), <String>[
        'Luffy',
        'Zoro',
        'Wano',
      ]);
      expect(l[1].alias, 'le sabreur');
      expect(l[2].section, 'Acte 3');
      for (final LienTrouve e in l) {
        expect(t.substring(e.debut, e.fin), startsWith('[['));
        expect(t.substring(e.debut, e.fin), endsWith(']]'));
      }
      expect(l[1].affichage, 'le sabreur');
      expect(l[2].affichage, 'Wano#Acte 3');
    });

    test('section et alias ensemble, intégrations', () {
      final List<LienTrouve> l = Wikilien.extraire(
        '[[Mali#Nord|le nord]] ![[carte.png]]',
      );
      expect(l[0].cible, 'Mali');
      expect(l[0].section, 'Nord');
      expect(l[0].alias, 'le nord');
      expect(l[1].integration, isTrue);
      expect(l[1].cible, 'carte.png');
    });

    test('ignore le code en ligne et les blocs de code', () {
      const String t =
          'Vrai [[A]] et `[[B]]`.\n'
          '```\n[[C]]\n```\n'
          '~~~md\n[[D]]\n~~~\n'
          'Fin [[E]]';
      expect(Wikilien.extraire(t).map((LienTrouve e) => e.cible), <String>[
        'A',
        'E',
      ]);
    });

    test('bloc de code non refermé : tout le reste est du code', () {
      expect(
        Wikilien.extraire('[[A]]\n```\n[[B]]\n[[C]]')
            .map((LienTrouve e) => e.cible),
        <String>['A'],
      );
    });

    test('pas de lien sur plusieurs lignes ni de crochets vides', () {
      expect(Wikilien.extraire('[[A\nB]] [[]] [[ ]]'), isEmpty);
    });
  });

  group('Wikilien.reecrire', () {
    test('garde section, alias et intégration', () {
      final (String t, int n) = Wikilien.reecrire(
        '[[Ancien]] [[ancien|x]] [[Ancien#S]] ![[Ancien]] [[Autre]]',
        (LienTrouve l) =>
            Wikilien.normaliser(l.cible) == 'ancien' ? 'Nouveau' : null,
      );
      expect(
        t,
        '[[Nouveau]] [[Nouveau|x]] [[Nouveau#S]] ![[Nouveau]] [[Autre]]',
      );
      expect(n, 4);
    });

    test('ne touche pas au code', () {
      const String t = '`[[Ancien]]` [[Ancien]]';
      final (String r, int n) = Wikilien.reecrire(t, (_) => 'N');
      expect(r, '`[[Ancien]]` [[N]]');
      expect(n, 1);
    });

    test('sans lien à réécrire, le texte est identique', () {
      const String t = 'Rien à voir [[Autre]].';
      expect(Wikilien.reecrire(t, (_) => null), (t, 0));
    });
  });

  test('normaliser ignore la casse, y compris accentuée', () {
    expect(Wikilien.normaliser(' ÉPOPÉE '), Wikilien.normaliser('épopée'));
  });

  group('CompteurMots', () {
    test('mots, élisions, ponctuation et Markdown', () {
      expect(CompteurMots.compter(''), 0);
      expect(CompteurMots.compter('# Titre\n\n**Bonjour** le monde !'), 4);
      expect(CompteurMots.compter("L'homme d’abord"), 4);
      expect(CompteurMots.compter('Ami de [[Roronoa Zoro]].'), 4);
      expect(CompteurMots.compter('peut-être 2026'), 2);
    });
  });

  group('Autocomplétion', () {
    NomFiche n(String nom, {bool alias = false}) => NomFiche(
      nom: nom,
      titre: alias ? 'Titre de $nom' : nom,
      chemin: 'Notes/$nom.md',
      estAlias: alias,
    );

    test('exact, début, début de mot, contenu ; titres avant alias', () {
      final List<NomFiche> noms = <NomFiche>[
        n('Grand Zou'),
        n('Zoro'),
        n('Zoro', alias: true),
        n('Zorobabel'),
        n('Roronoa Zoro'),
        n('Lazoro', alias: true),
        n('Luffy'),
      ];
      expect(
        SuggestionsLiens.classer('zoro', noms).map((NomFiche e) => e.nom),
        <String>['Zoro', 'Zorobabel', 'Roronoa Zoro', 'Lazoro'],
      );
    });

    test('au plus huit suggestions, saisie vide comprise', () {
      final List<NomFiche> noms = <NomFiche>[
        for (int i = 0; i < 20; i++) n('Fiche $i'),
      ];
      expect(SuggestionsLiens.classer('', noms), hasLength(8));
    });

    test('déclenchement après un [[ non refermé', () {
      expect(ConstructeurSuggestions.saisieEnCours('Ami de [[Zo'), 'Zo');
      expect(ConstructeurSuggestions.saisieEnCours('Ami de [['), '');
      expect(ConstructeurSuggestions.saisieEnCours('[[Zoro]] et'), isNull);
      expect(ConstructeurSuggestions.saisieEnCours('[[Zoro|le'), isNull);
      expect(ConstructeurSuggestions.saisieEnCours('pas de lien'), isNull);
    });
  });
}
