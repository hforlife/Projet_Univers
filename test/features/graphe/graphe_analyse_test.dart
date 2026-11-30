import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/graphe/domain/dispositions_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';

NoeudGraphe noeud(String id, String type) =>
    NoeudGraphe(id: id, titre: id, type: type, chemin: '$id.md');

void main() {
  // Deux factions, leurs membres, un pont, une fiche isolée.
  final GrapheDonnees g = GrapheDonnees.construire(
    noeuds: <NoeudGraphe>[
      noeud('paille', 'faction'),
      noeud('luffy', 'personnage'),
      noeud('zoro', 'personnage'),
      noeud('nami', 'personnage'),
      noeud('marine', 'faction'),
      noeud('garp', 'personnage'),
      noeud('sengoku', 'personnage'),
      noeud('imu', 'personnage'),
      noeud('seul', 'note'),
    ],
    liens: const <(String, String)>[('luffy', 'garp')],
    relations: const <(String, String, String)>[
      ('luffy', 'paille', 'membre_de'),
      ('zoro', 'paille', 'membre_de'),
      ('nami', 'paille', 'membre_de'),
      ('garp', 'marine', 'membre_de'),
      ('sengoku', 'marine', 'membre_de'),
      ('sengoku', 'imu', 'allie_de'),
    ],
  );
  int i(String id) => g.indiceDe(id)!;

  test('chemin le plus court : Luffy → Garp → Marine → Sengoku → Imu', () {
    final List<int>? c = g.cheminLePlusCourt(i('luffy'), i('imu'));
    expect(c?.map((int x) => g.noeuds[x].id), <String>[
      'luffy',
      'garp',
      'marine',
      'sengoku',
      'imu',
    ]);
    expect(g.cheminLePlusCourt(i('luffy'), i('seul')), isNull);
    expect(g.cheminLePlusCourt(i('zoro'), i('zoro')), <int>[i('zoro')]);
  });

  test('sans les fiches orphelines', () {
    final GrapheDonnees s = g.sansOrphelins();
    expect(s.noeuds.map((NoeudGraphe n) => n.id), isNot(contains('seul')));
    expect(s.noeuds, hasLength(g.noeuds.length - 1));
    expect(s.aretes, hasLength(g.aretes.length));
  });

  test('groupes : une faction et ses membres, du plus grand au plus petit', () {
    final List<(int, List<int>)> gr = g.groupes(<String>{'faction'});
    expect(gr.first.$1, i('paille'));
    expect(gr.first.$2.map((int x) => g.noeuds[x].id).toSet(), <String>{
      'luffy',
      'zoro',
      'nami',
    });
    expect(gr[1].$2.map((int x) => g.noeuds[x].id).toSet(), <String>{
      'garp',
      'sengoku',
    });
  });

  for (final DispositionGraphe d in <DispositionGraphe>[
    DispositionGraphe.radial,
    DispositionGraphe.hierarchie,
    DispositionGraphe.factions,
  ]) {
    test('disposition ${d.name} : positions finies et distinctes', () {
      final Float32List p = DispositionsGraphe.calculer(g, d);
      expect(p, hasLength(2 * g.noeuds.length));
      expect(p.every((double x) => x.isFinite), isTrue);
      final Set<(int, int)> vus = <(int, int)>{
        for (int k = 0; k < g.noeuds.length; k++)
          (p[2 * k].round(), p[2 * k + 1].round()),
      };
      expect(vus, hasLength(g.noeuds.length));
    });
  }

  test('par faction : les halos des groupes ne se chevauchent pas', () {
    final Float32List p = DispositionsGraphe.calculer(
      g,
      DispositionGraphe.factions,
    );
    final List<HaloGraphe> h = HaloGraphe.calculer(
      g,
      p,
      g.groupes(DispositionsGraphe.typesGroupes),
      const <Color>[Color(0xFFFF0000)],
    );
    expect(h, hasLength(2));
    final double d = (h[0].centre - h[1].centre).distance;
    expect(d, greaterThan(h[0].rayon + h[1].rayon - 1));
    expect(math.max(h[0].rayon, h[1].rayon), lessThan(200));
  });
}
