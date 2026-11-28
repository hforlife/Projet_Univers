import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/graphe/domain/camera_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/graphe/domain/simulation_forces.dart';

NoeudGraphe n(
  String id, {
  String type = 'note',
  List<String> tags = const <String>[],
}) => NoeudGraphe(id: id, titre: id, type: type, chemin: '$id.md', tags: tags);

/// Graphe aléatoire reproductible : [noeuds] nœuds, ~[parNoeud] arêtes
/// par nœud.
GrapheDonnees grapheAleatoire(int noeuds, {int parNoeud = 3, int graine = 7}) {
  final math.Random r = math.Random(graine);
  return GrapheDonnees.construire(
    noeuds: <NoeudGraphe>[
      for (int i = 0; i < noeuds; i++)
        n(
          'n$i',
          type: <String>['personnage', 'lieu', 'faction', 'note'][i % 4],
        ),
    ],
    liens: <(String, String)>[
      for (int i = 0; i < noeuds * parNoeud; i++)
        ('n${r.nextInt(noeuds)}', 'n${r.nextInt(noeuds)}'),
    ],
    relations: const <(String, String, String)>[],
  );
}

void main() {
  group('GrapheDonnees', () {
    final GrapheDonnees g = GrapheDonnees.construire(
      noeuds: <NoeudGraphe>[
        n('A', type: 'personnage', tags: <String>['arc/guerre']),
        n('B', type: 'personnage'),
        n('C', type: 'lieu', tags: <String>['arc']),
        n('D', type: 'lieu'),
        n('E'),
      ],
      liens: const <(String, String)>[
        ('A', 'B'),
        ('B', 'A'), // même paire : fusionnée
        ('A', 'A'), // boucle : ignorée
        ('B', 'C'),
        ('C', 'D'),
        ('A', 'Z'), // fiche absente : ignorée
      ],
      relations: const <(String, String, String)>[('A', 'B', 'allie_de')],
    );

    test('fusion des doublons, boucles et absents ignorés, degrés', () {
      expect(g.noeuds, hasLength(5));
      expect(g.aretes, hasLength(4)); // A-B lien, A-B relation, B-C, C-D
      final AreteGraphe ab = g.aretes.firstWhere(
        (AreteGraphe a) => a.genre == GenreArete.lien && a.source == 0,
      );
      expect(ab.poids, 2);
      expect(g.degres, <int>[2, 3, 2, 1, 0]);
      expect(g.typesRelation, <String>{'allie_de'});
    });

    test('filtres : types, tags (avec sous-tags), genres d’arêtes', () {
      expect(
        g
            .filtrer(const FiltreGraphe(types: <String>{'lieu'}))
            .noeuds
            .map((NoeudGraphe e) => e.id),
        <String>['C', 'D'],
      );
      expect(
        g
            .filtrer(const FiltreGraphe(tags: <String>{'arc'}))
            .noeuds
            .map((NoeudGraphe e) => e.id),
        <String>['A', 'C'],
      );
      final GrapheDonnees sansLiens = g.filtrer(
        const FiltreGraphe(liens: false),
      );
      expect(sansLiens.aretes.single.typeRelation, 'allie_de');
      final GrapheDonnees autreRelation = g.filtrer(
        const FiltreGraphe(relations: <String>{'ennemi_de'}, liens: false),
      );
      expect(autreRelation.aretes, isEmpty);
    });

    test('vue locale : profondeur 1, 2, 3', () {
      List<String> ids(GrapheDonnees x) =>
          x.noeuds.map((NoeudGraphe e) => e.id).toList();
      expect(ids(g.local('A', 1)), <String>['A', 'B']);
      expect(ids(g.local('A', 2)), <String>['A', 'B', 'C']);
      expect(ids(g.local('A', 3)), <String>['A', 'B', 'C', 'D']);
      expect(g.local('inconnu', 2).noeuds, isEmpty);
      // Les arêtes du sous-graphe sont renumérotées.
      final GrapheDonnees l = g.local('D', 1);
      expect(ids(l), <String>['C', 'D']);
      expect(l.aretes.single.source, 0);
      expect(l.aretes.single.cible, 1);
    });

    test('plafond : le centre puis les plus connectés', () {
      expect(g.plafonner(2).noeuds.map((NoeudGraphe e) => e.id), <String>[
        'A',
        'B',
      ]);
      expect(
        g.plafonner(2, centre: 'E').noeuds.map((NoeudGraphe e) => e.id).toSet(),
        <String>{'B', 'E'},
      );
      expect(g.plafonner(10).noeuds, hasLength(5));
    });
  });

  group('SimulationForces', () {
    test('converge, sans valeur invalide, et s’arrête', () {
      final GrapheDonnees g = grapheAleatoire(300);
      final SimulationForces s = SimulationForces(
        n: g.noeuds.length,
        aretes: aretesAPlat(g),
      );
      int pas = 0;
      while (s.active && pas < 2000) {
        s.pas();
        pas++;
      }
      expect(s.active, isFalse);
      expect(pas, lessThan(400));
      for (final double v in s.positions) {
        expect(v.isFinite, isTrue);
      }
    });

    test('les nœuds reliés finissent plus proches que les autres', () {
      final GrapheDonnees g = grapheAleatoire(200, parNoeud: 2);
      final SimulationForces s = SimulationForces(
        n: g.noeuds.length,
        aretes: aretesAPlat(g),
      )..avancer(400);
      double d(int a, int b) => math.sqrt(
        math.pow(s.positions[2 * a] - s.positions[2 * b], 2) +
            math.pow(s.positions[2 * a + 1] - s.positions[2 * b + 1], 2),
      );
      final double relies =
          g.aretes
              .map((AreteGraphe a) => d(a.source, a.cible))
              .reduce((double x, double y) => x + y) /
          g.aretes.length;
      double tous = 0;
      int k = 0;
      for (int a = 0; a < 200; a += 7) {
        for (int b = a + 1; b < 200; b += 11) {
          tous += d(a, b);
          k++;
        }
      }
      expect(relies, lessThan(tous / k));
    });

    test('Barnes-Hut proche du calcul exact', () {
      // theta = 0 : aucune approximation ; on compare un pas complet.
      final GrapheDonnees g = grapheAleatoire(150, parNoeud: 0);
      SimulationForces sim(double theta) => SimulationForces(
        n: 150,
        aretes: Int32List(0),
        parametres: ParametresSimulation(theta: theta, gravite: 0),
      )..pas();
      final SimulationForces exacte = sim(0);
      final SimulationForces approchee = sim(0.9);
      double ecart = 0;
      double norme = 0;
      for (int i = 0; i < 300; i++) {
        ecart += (exacte.vitesses[i] - approchee.vitesses[i]).abs();
        norme += exacte.vitesses[i].abs();
      }
      expect(ecart / norme, lessThan(0.1));
      expect(g.noeuds, hasLength(150));
    });

    test('points confondus : pas de valeur infinie', () {
      final SimulationForces s = SimulationForces(
        n: 50,
        aretes: Int32List.fromList(<int>[0, 1, 1, 2]),
        positionsInitiales: Float64List(100), // tous en (0, 0)
      )..avancer(50);
      for (final double v in s.positions) {
        expect(v.isFinite, isTrue);
      }
    });

    test('un nœud fixé reste en place', () {
      final GrapheDonnees g = grapheAleatoire(30);
      final SimulationForces s = SimulationForces(n: 30, aretes: aretesAPlat(g))
        ..fixer(0, 500, -200)
        ..avancer(100);
      expect(s.positions[0], 500);
      expect(s.positions[1], -200);
    });
  });

  group('CameraGraphe', () {
    test('aller-retour monde ↔ écran et zoom autour d’un point', () {
      const CameraGraphe c = CameraGraphe(
        echelle: 2,
        decalage: Offset(100, 50),
      );
      expect(c.versEcran(const Offset(10, 10)), const Offset(120, 70));
      expect(c.versMonde(const Offset(120, 70)), const Offset(10, 10));
      final CameraGraphe z = c.zoomer(2, const Offset(120, 70));
      expect(z.echelle, 4);
      // Le point sous la souris ne bouge pas.
      expect(z.versEcran(const Offset(10, 10)), const Offset(120, 70));
    });

    test('cadrer et bornes du zoom', () {
      final CameraGraphe c = CameraGraphe.cadrer(
        const Rect.fromLTRB(-100, -50, 100, 50),
        const Size(480, 280),
      );
      expect(c.versEcran(Offset.zero), const Offset(240, 140));
      expect(c.echelle, 2);
      expect(const CameraGraphe().zoomer(1000, Offset.zero).echelle, 8);
      expect(
        const CameraGraphe().visible(const Size(100, 50)),
        const Rect.fromLTWH(0, 0, 100, 50),
      );
    });
  });

  group('MoteurIsole (vrai isolate)', () {
    test('publie des positions puis se met au repos', () async {
      final MoteurIsole moteur = MoteurIsole();
      final GrapheDonnees g = grapheAleatoire(500);
      final List<Float32List> lots = <Float32List>[];
      final Completer<void> repos = Completer<void>();
      final StreamSubscription<Float32List> abonnement = moteur.positions
          .listen((Float32List p) {
            lots.add(p);
            if (!moteur.actif && !repos.isCompleted) repos.complete();
          });
      moteur.demarrer(g);
      await repos.future.timeout(const Duration(seconds: 30));
      await abonnement.cancel();
      await moteur.fermer();

      expect(lots.length, greaterThan(2));
      expect(lots.last.length, 1000);
      // La disposition a bougé depuis la spirale de départ.
      expect(lots.first, isNot(lots.last));
      for (final double v in lots.last) {
        expect(v.isFinite, isTrue);
      }
    });

    test('redémarrer avec les positions précédentes', () async {
      final MoteurIsole moteur = MoteurIsole();
      final GrapheDonnees g = grapheAleatoire(20);
      final Completer<Float32List> premier = Completer<Float32List>();
      final StreamSubscription<Float32List> ab = moteur.positions.listen((
        Float32List p,
      ) {
        if (!premier.isCompleted) premier.complete(p);
      });
      moteur.demarrer(
        g,
        precedentes: <String, (double, double)>{'n0': (1234, -987)},
      );
      final Float32List p = await premier.future.timeout(
        const Duration(seconds: 10),
      );
      expect(p[0], closeTo(1234, 0.01));
      expect(p[1], closeTo(-987, 0.01));
      await ab.cancel();
      await moteur.fermer();
    });
  });
}
