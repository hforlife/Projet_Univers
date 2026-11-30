// Critère du lot V2-4 : une toile de 50 fiches générée en moins de 2 s,
// sans chevauchement (calcul dans un isolate, comme dans l'appli).
@Tags(<String>['mesure'])
library;

import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/toiles/domain/disposition.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

void main() {
  const int n = 50;
  final math.Random r = math.Random(11);
  final Map<String, DonneesCarteFiche> fiches = <String, DonneesCarteFiche>{
    for (int i = 0; i < n; i++)
      'f$i': DonneesCarteFiche(
        id: 'f$i',
        type: 'personnage',
        titre: 'Fiche $i',
        chemin: 'Personnages/Fiche $i.md',
      ),
  };
  const List<String> types = <String>[
    'allie_de',
    'ennemi_de',
    'parent_de',
    'conjoint_de',
  ];
  // Un arbre couvrant (tout est atteint en 3 liens au plus) et des
  // relations transverses.
  final List<RelationEntreFiches> relations = <RelationEntreFiches>[
    for (int i = 1; i < n; i++)
      (
        source:
            'f${i <= 7 ? 0 : (i <= 21 ? 1 + (i - 8) ~/ 2 : 8 + (i - 22) ~/ 2)}',
        cible: 'f$i',
        type: types[r.nextInt(types.length)],
      ),
    for (int k = 0; k < 40; k++)
      (
        source: 'f${r.nextInt(n)}',
        cible: 'f${r.nextInt(n)}',
        type: types[r.nextInt(types.length)],
      ),
  ];

  for (final TypeDisposition d in TypeDisposition.values) {
    test('50 fiches, ${d.code} : moins de 2 s, aucun chevauchement', () async {
      final ParametresGeneration p = ParametresGeneration(
        racine: 'f0',
        profondeur: 3,
        disposition: d,
      );
      final Stopwatch chrono = Stopwatch()..start();
      final Toile t = await Isolate.run(
        () => GenerationToile.generer(
          parametres: p,
          fiches: fiches,
          relations: relations,
        ),
      );
      chrono.stop();
      // ignore: avoid_print — rapport de mesure.
      print('${d.code} : ${chrono.elapsedMilliseconds} ms');
      expect(t.cartesFichiers, hasLength(n));
      expect(chrono.elapsed, lessThan(const Duration(seconds: 2)));
      final List<Rect> rects = <Rect>[
        for (final ElementToile e in t.elements) GeometrieToile.rect(e),
      ];
      for (int i = 0; i < rects.length; i++) {
        for (int j = i + 1; j < rects.length; j++) {
          expect(rects[i].overlaps(rects[j]), isFalse);
        }
      }
    });
  }
}
