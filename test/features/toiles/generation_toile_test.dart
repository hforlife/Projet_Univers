import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/disposition.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/modeles_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Aucun rectangle ne touche un autre.
void sansChevauchement(Map<String, Offset> pos, Map<String, Size> tailles) {
  final List<String> ids = pos.keys.toList();
  for (int i = 0; i < ids.length; i++) {
    final Rect a = pos[ids[i]]! & tailles[ids[i]]!;
    for (int j = i + 1; j < ids.length; j++) {
      final Rect b = pos[ids[j]]! & tailles[ids[j]]!;
      expect(
        a.overlaps(b),
        isFalse,
        reason: '${ids[i]} $a chevauche ${ids[j]} $b',
      );
    }
  }
}

/// Graphe aléatoire (connexe ou non), tailles variées.
(List<NoeudDispo>, List<LienDispo>) grapheAleatoire(math.Random r, int n) {
  final List<NoeudDispo> noeuds = <NoeudDispo>[
    for (int i = 0; i < n; i++)
      NoeudDispo(
        'n$i',
        120 + r.nextInt(240).toDouble(),
        60 + r.nextInt(200).toDouble(),
      ),
  ];
  const List<String> types = <String>[
    'parent_de',
    'conjoint_de',
    'allie_de',
    'enfant_de',
  ];
  final List<LienDispo> liens = <LienDispo>[
    for (int i = 1; i < n; i++)
      if (r.nextDouble() < 0.9)
        LienDispo('n${r.nextInt(i)}', 'n$i', types[r.nextInt(types.length)]),
    for (int k = 0; k < n ~/ 4; k++)
      LienDispo('n${r.nextInt(n)}', 'n${r.nextInt(n)}', 'allie_de'),
  ];
  return (noeuds, liens);
}

Map<String, DonneesCarteFiche> fichesExemple(int n) =>
    <String, DonneesCarteFiche>{
      for (int i = 0; i < n; i++)
        'f$i': DonneesCarteFiche(
          id: 'f$i',
          type: 'personnage',
          titre: 'Fiche $i',
          chemin: 'Personnages/Fiche $i.md',
        ),
    };

void main() {
  group('Dispositions', () {
    for (final TypeDisposition t in TypeDisposition.values) {
      test('${t.code} : aucun chevauchement (graphes aléatoires)', () {
        final math.Random r = math.Random(t.index + 7);
        for (int essai = 0; essai < 25; essai++) {
          final (List<NoeudDispo> n, List<LienDispo> l) = grapheAleatoire(
            r,
            1 + r.nextInt(40),
          );
          final Map<String, Offset> pos = Disposition.calculer(
            t,
            n,
            l,
            racine: 'n0',
          );
          expect(pos.keys.toSet(), n.map((NoeudDispo x) => x.id).toSet());
          sansChevauchement(pos, <String, Size>{
            for (final NoeudDispo x in n) x.id: Size(x.largeur, x.hauteur),
          });
        }
      });
    }

    test('arbre vertical : parent centré au-dessus de ses enfants', () {
      const List<NoeudDispo> n = <NoeudDispo>[
        NoeudDispo('r', 100, 50),
        NoeudDispo('a', 100, 50),
        NoeudDispo('b', 100, 50),
        NoeudDispo('c', 100, 50),
      ];
      const List<LienDispo> l = <LienDispo>[
        LienDispo('r', 'a'),
        LienDispo('r', 'b'),
        LienDispo('r', 'c'),
      ];
      final Map<String, Offset> p = Disposition.calculer(
        TypeDisposition.arbreVertical,
        n,
        l,
        racine: 'r',
      );
      expect(p['a']!.dy, p['b']!.dy);
      expect(p['b']!.dy, p['c']!.dy);
      expect(p['r']!.dy, lessThan(p['a']!.dy));
      expect(p['r']!.dx, closeTo((p['a']!.dx + p['c']!.dx) / 2, 0.01));
      expect(p['a']!.dx, lessThan(p['b']!.dx));

      // Horizontal : les axes s'échangent.
      final Map<String, Offset> h = Disposition.calculer(
        TypeDisposition.arbreHorizontal,
        n,
        l,
        racine: 'r',
      );
      expect(h['a']!.dx, h['c']!.dx);
      expect(h['r']!.dx, lessThan(h['a']!.dx));
      expect(h['r']!.dy, closeTo((h['a']!.dy + h['c']!.dy) / 2, 0.01));
    });

    test('radiale : la racine au centre, les voisins en cercle', () {
      final List<NoeudDispo> n = <NoeudDispo>[
        for (int i = 0; i < 9; i++) NoeudDispo('n$i', 100, 60),
      ];
      final List<LienDispo> l = <LienDispo>[
        for (int i = 1; i < 9; i++) LienDispo('n0', 'n$i'),
      ];
      final Map<String, Offset> p = Disposition.calculer(
        TypeDisposition.radiale,
        n,
        l,
        racine: 'n0',
      );
      Offset centre(String id) => p[id]! + const Offset(50, 30);
      final double r1 = (centre('n1') - centre('n0')).distance;
      for (int i = 2; i < 9; i++) {
        expect((centre('n$i') - centre('n0')).distance, closeTo(r1, 0.5));
      }
    });

    test('généalogie : générations alignées, couples côte à côte', () {
      const List<NoeudDispo> n = <NoeudDispo>[
        NoeudDispo('grandpere', 100, 50),
        NoeudDispo('grandmere', 100, 50),
        NoeudDispo('pere', 100, 50),
        NoeudDispo('mere', 100, 50),
        NoeudDispo('oncle', 100, 50),
        NoeudDispo('enfant1', 100, 50),
        NoeudDispo('enfant2', 100, 50),
      ];
      const List<LienDispo> l = <LienDispo>[
        LienDispo('grandpere', 'grandmere', 'conjoint_de'),
        LienDispo('grandpere', 'pere', 'parent_de'),
        LienDispo('oncle', 'grandmere', 'enfant_de'),
        LienDispo('mere', 'pere', 'epouse_de'),
        LienDispo('pere', 'enfant1', 'pere_de'),
        LienDispo('mere', 'enfant2', 'mere_de'),
      ];
      final Map<String, Offset> p = Disposition.calculer(
        TypeDisposition.genealogie,
        n,
        l,
        racine: 'enfant1',
      );
      double y(String id) => p[id]!.dy;
      expect(y('grandpere'), y('grandmere'));
      expect(y('pere'), y('mere'));
      expect(y('pere'), y('oncle'));
      expect(y('enfant1'), y('enfant2'));
      expect(y('grandpere'), lessThan(y('pere')));
      expect(y('pere'), lessThan(y('enfant1')));
      // Les conjoints sont voisins : personne entre eux.
      final List<String> rang = <String>['pere', 'mere', 'oncle']
        ..sort((String a, String b) => p[a]!.dx.compareTo(p[b]!.dx));
      expect(
        (rang.indexOf('pere') - rang.indexOf('mere')).abs(),
        1,
        reason: '$rang',
      );
      expect((p['grandpere']!.dx - p['grandmere']!.dx).abs(), lessThan(250));
    });

    test('codes de disposition', () {
      for (final TypeDisposition t in TypeDisposition.values) {
        expect(TypeDisposition.depuisCode(t.code), t);
      }
    });
  });

  group('Génération depuis une fiche', () {
    final List<RelationEntreFiches> relations = <RelationEntreFiches>[
      (source: 'f0', cible: 'f1', type: 'allie_de'),
      (source: 'f2', cible: 'f0', type: 'ennemi_de'),
      (source: 'f1', cible: 'f3', type: 'allie_de'),
      (source: 'f3', cible: 'f4', type: 'allie_de'),
      (source: 'f5', cible: 'f6', type: 'allie_de'),
    ];

    test('sous-graphe : profondeur et filtre de types', () {
      Set<String> sg(int prof, [Set<String> types = const <String>{}]) =>
          GenerationToile.sousGraphe(
            ParametresGeneration(racine: 'f0', profondeur: prof, types: types),
            relations,
          );
      expect(sg(1), <String>{'f0', 'f1', 'f2'});
      expect(sg(2), <String>{'f0', 'f1', 'f2', 'f3'});
      expect(sg(3), <String>{'f0', 'f1', 'f2', 'f3', 'f4'});
      expect(sg(3, <String>{'ennemi_de'}), <String>{'f0', 'f2'});
    });

    test('paramètres : aller-retour JSON', () {
      const ParametresGeneration p = ParametresGeneration(
        racine: 'f0',
        profondeur: 2,
        types: <String>{'allie_de', 'ennemi_de'},
        disposition: TypeDisposition.genealogie,
      );
      final Object? json = jsonDecode(jsonEncode(p.versJson()));
      expect(ParametresGeneration.depuisJson(json), p);
      expect(ParametresGeneration.depuisJson('n’importe quoi'), isNull);
    });

    test('cartes, flèches libellées, paramètres enregistrés', () {
      const ParametresGeneration p = ParametresGeneration(
        racine: 'f0',
        profondeur: 2,
      );
      final Toile t = GenerationToile.generer(
        parametres: p,
        fiches: fichesExemple(7),
        relations: relations,
        libelles: const <String, String>{'allie_de': 'Allié de'},
      );
      expect(
        t.cartesFichiers.map((ElementFichier e) => e.entiteId).toSet(),
        <String>{'f0', 'f1', 'f2', 'f3'},
      );
      expect(t.connexions, hasLength(3));
      expect(
        t.connexions.map((ConnexionToile c) => c.libelle).toSet(),
        <String>{'Allié de', 'ennemi_de'},
      );
      expect(GenerationToile.parametres(t), p);
      // Écrite puis relue : le format JSON Canvas reste valide.
      final Toile relue = SerialiseurToile.lire(
        SerialiseurToile.ecrire(t),
        chemin: 'g.canvas',
      ).valeurOuNull!;
      expect(relue.elements, hasLength(4));
      expect(GenerationToile.parametres(relue), p);
    });

    test('rafraîchir : garde le manuel et les positions, retire le périmé', () {
      const ParametresGeneration p = ParametresGeneration(
        racine: 'f0',
        profondeur: 2,
      );
      final Toile t1 = GenerationToile.generer(
        parametres: p,
        fiches: fichesExemple(7),
        relations: relations,
      );
      // L'auteur déplace f1, ajoute une note et une flèche à la main.
      final ElementFichier f1 = t1.cartesFichiers.firstWhere(
        (ElementFichier e) => e.entiteId == 'f1',
      );
      final ElementFichier deplacee = f1.avecGeometrie(x: 5000, y: 5000);
      final ElementToile note = GeometrieToile.marquerManuel(
        const ElementTexte(
          id: 'note',
          x: -3000,
          y: -3000,
          largeur: 200,
          hauteur: 100,
          texte: 'Idée',
        ),
      );
      final ConnexionToile fleche = GeometrieToile.marquerManuelle(
        ConnexionToile(id: 'm', de: 'note', vers: f1.id),
      );
      final Toile modifiee = t1
          .avecElement(deplacee)
          .avecElement(note)
          .avecConnexion(fleche);

      // Côté fiches : f3 n'est plus lié, f5 rejoint f0.
      final Toile t2 = GenerationToile.generer(
        parametres: p,
        fiches: fichesExemple(7),
        relations: <RelationEntreFiches>[
          (source: 'f0', cible: 'f1', type: 'allie_de'),
          (source: 'f2', cible: 'f0', type: 'ennemi_de'),
          (source: 'f0', cible: 'f5', type: 'allie_de'),
        ],
        existante: modifiee,
      );
      expect(
        t2.cartesFichiers.map((ElementFichier e) => e.entiteId).toSet(),
        <String>{'f0', 'f1', 'f2', 'f5'},
      );
      final ElementFichier f1apres = t2.cartesFichiers.firstWhere(
        (ElementFichier e) => e.entiteId == 'f1',
      );
      expect(f1apres.id, f1.id);
      expect((f1apres.x, f1apres.y), (5000, 5000));
      expect(t2.element('note'), isNotNull);
      expect(
        t2.connexions.where((ConnexionToile c) => c.id == 'm'),
        hasLength(1),
      );
      // La nouvelle carte ne recouvre rien.
      final List<Rect> rects = <Rect>[
        for (final ElementToile e in t2.elements) GeometrieToile.rect(e),
      ];
      for (int i = 0; i < rects.length; i++) {
        for (int j = i + 1; j < rects.length; j++) {
          expect(rects[i].overlaps(rects[j]), isFalse);
        }
      }
    });
  });

  group('Modèles', () {
    for (final ModeleToile m in ModeleToile.values) {
      test('${m.code} : JSON Canvas valide, flèches cohérentes', () {
        final Toile t = m.construire();
        expect(t.elements, isNotEmpty);
        final Set<String> ids = <String>{
          for (final ElementToile e in t.elements) e.id,
        };
        expect(ids, hasLength(t.elements.length));
        for (final ConnexionToile c in t.connexions) {
          expect(ids, containsAll(<String>[c.de, c.vers]));
        }
        final String texte = SerialiseurToile.ecrire(t);
        final Map<String, Object?> json =
            jsonDecode(texte) as Map<String, Object?>;
        expect(json['nodes'], isA<List<Object?>>());
        expect(json['edges'], isA<List<Object?>>());
        final Result<Toile> relue = SerialiseurToile.lire(
          texte,
          chemin: '${m.code}.canvas',
        );
        expect(relue.valeurOuNull!.elements, hasLength(t.elements.length));
        // Les cartes (hors groupes) ne se chevauchent pas.
        final List<Rect> cartes = <Rect>[
          for (final ElementToile e in t.elements)
            if (e is! ElementGroupe) GeometrieToile.rect(e),
        ];
        for (int i = 0; i < cartes.length; i++) {
          for (int j = i + 1; j < cartes.length; j++) {
            expect(cartes[i].overlaps(cartes[j]), isFalse);
          }
        }
      });
    }
  });

  group('Éditeur', () {
    EditeurToile editeur(Toile t) => EditeurToile(
      toile: t,
      enregistrer: (Toile x) async => Succes<Toile>(x),
      delai: const Duration(days: 1),
    );

    test('sur une toile générée, les ajouts sont marqués manuels', () {
      final EditeurToile e = editeur(
        GenerationToile.generer(
          parametres: const ParametresGeneration(racine: 'f0'),
          fiches: fichesExemple(2),
          relations: const <RelationEntreFiches>[
            (source: 'f0', cible: 'f1', type: 'allie_de'),
          ],
        ),
      );
      expect(e.estGeneree, isTrue);
      final String id = e.ajouterTexte(Offset.zero, texte: 'note');
      expect(GenerationToile.estManuel(e.toile.element(id)!.brut), isTrue);
      final EditeurToile simple = editeur(Toile.vide);
      expect(simple.estGeneree, isFalse);
      final String id2 = simple.ajouterTexte(Offset.zero);
      expect(
        GenerationToile.estManuel(simple.toile.element(id2)!.brut),
        isFalse,
      );
      e.dispose();
      simple.dispose();
    });

    test('disposer : une seule commande, annulable', () {
      final List<ElementToile> cartes = <ElementToile>[
        for (int i = 0; i < 6; i++)
          ElementTexte(
            id: 't$i',
            x: 0,
            y: 0,
            largeur: 200,
            hauteur: 100,
            texte: '$i',
          ),
      ];
      final Toile t = Toile(
        elements: cartes,
        connexions: <ConnexionToile>[
          for (int i = 1; i < 6; i++)
            ConnexionToile(id: 'c$i', de: 't0', vers: 't$i'),
        ],
      );
      final EditeurToile e = editeur(t)..disposer(TypeDisposition.radiale);
      final List<Rect> rects = <Rect>[
        for (final ElementToile x in e.toile.elements) GeometrieToile.rect(x),
      ];
      for (int i = 0; i < rects.length; i++) {
        for (int j = i + 1; j < rects.length; j++) {
          expect(rects[i].overlaps(rects[j]), isFalse);
        }
      }
      e.annuler();
      expect(
        e.toile.elements.every((ElementToile x) => x.x == 0 && x.y == 0),
        isTrue,
      );
      e.dispose();
    });

    test('remplacer le contenu (rafraîchir) : annulable', () {
      final EditeurToile e = editeur(Toile.vide);
      final Toile nouvelle = ModeleToile.alliances.construire();
      e.remplacerContenu(nouvelle);
      expect(e.toile.elements, hasLength(nouvelle.elements.length));
      e.annuler();
      expect(e.toile.elements, isEmpty);
      e.dispose();
    });
  });
}
