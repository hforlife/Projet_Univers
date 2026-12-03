import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/generation_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';

/// Somme des 8 poids d'un pixel de masque.
int _somme(MasquesTerrain m, Offset o) =>
    TerrainCarte.values.fold(0, (int s, TerrainCarte t) => s + m.poids(t, o));

void main() {
  group('masques de terrain', () {
    test('découpage : 8K → masque 2048 × 1152, 8 × 5 tuiles', () {
      final MasquesTerrain m = MasquesTerrain(largeur: 8192, hauteur: 4608);
      expect((m.largeurMasque, m.hauteurMasque), (2048, 1152));
      expect((m.colonnes, m.lignes), (8, 5));
      expect(m.poids(TerrainCarte.eau, const Offset(10, 10)), 255);
      expect(m.estPeinte(0), isFalse);
    });

    test('le pinceau pousse un terrain, la somme reste 255', () {
      final MasquesTerrain m = MasquesTerrain(largeur: 2048, hauteur: 1152);
      final Map<int, DonneesTuile?> avant = <int, DonneesTuile?>{};
      // Au coin de quatre tuiles (1024, 1024 en pixels de carte).
      final Set<int> t = m.peindre(
        const Offset(1024, 1024),
        120,
        TerrainCarte.foret,
        durete: 0.6,
        avant: (int i, DonneesTuile? Function() d) => avant[i] = d(),
      );
      expect(t, hasLength(4)); // Coin commun des quatre tuiles.
      expect(avant.keys.toSet(), t);
      expect(avant.values.every((DonneesTuile? d) => d == null), isTrue);
      expect(m.poids(TerrainCarte.foret, const Offset(1024, 1030)), 255);
      expect(m.poids(TerrainCarte.foret, const Offset(1200, 1200)), 0);
      // Bord adouci : mélange eau / forêt.
      final int bord = m.poids(TerrainCarte.foret, const Offset(1124, 1024));
      expect(bord, inExclusiveRange(0, 255));
      for (final Offset o in <Offset>[
        const Offset(1024, 1030),
        const Offset(1124, 1024),
        const Offset(1080, 1060),
      ]) {
        expect(_somme(m, o), 255);
      }
      // Un deuxième terrain par-dessus garde la somme.
      m.peindre(const Offset(1060, 1040), 60, TerrainCarte.neige, opacite: 0.5);
      expect(_somme(m, const Offset(1060, 1040)), 255);
      expect(m.nonEnregistrees, isNotEmpty);
    });

    test('annuler par tuile : remettre les copies prises avant', () {
      final MasquesTerrain m = MasquesTerrain(largeur: 2048, hauteur: 1152)
        ..peindre(const Offset(300, 300), 80, TerrainCarte.sable);
      final Map<int, DonneesTuile?> avant = <int, DonneesTuile?>{};
      m.peindre(
        const Offset(300, 300),
        80,
        TerrainCarte.roche,
        avant: avant.putIfAbsent,
      );
      expect(m.poids(TerrainCarte.roche, const Offset(300, 300)), 255);
      avant.forEach(m.remplacer);
      expect(m.poids(TerrainCarte.roche, const Offset(300, 300)), 0);
      expect(m.poids(TerrainCarte.sable, const Offset(300, 300)), 255);
    });
  });

  group('génération', () {
    test('île : terre au centre, eau sur les bords, somme 255', () {
      const int l = 256;
      const int h = 144;
      final MasquesGeneres g = genererTerrainSync(
        largeurMasque: l,
        hauteurMasque: h,
        depart: DepartCarte.ile,
        style: StyleCarte.couleur,
        graine: 3,
      );
      int terre = 0;
      for (int i = 0; i < l * h; i++) {
        int s = 0;
        for (int k = 0; k < 4; k++) {
          s += g.a[i * 4 + k] + g.b[i * 4 + k];
        }
        expect(s, 255);
        if (g.a[i * 4] < 128) terre++;
      }
      final double part = terre / (l * h);
      expect(part, inInclusiveRange(0.08, 0.6));
      // Bords : eau.
      expect(g.a[0], 255);
      expect(g.a[((h - 1) * l + l - 1) * 4], 255);
    });

    test('même graine, même terrain ; autre graine, autre terrain', () {
      MasquesGeneres gen(int graine) => genererTerrainSync(
        largeurMasque: 64,
        hauteurMasque: 36,
        depart: DepartCarte.continent,
        style: StyleCarte.sahel,
        graine: graine,
      );
      expect(gen(5).a, gen(5).a);
      expect(gen(5).a, isNot(gen(6).a));
    });
  });

  group('dessin : JSON', () {
    test('aller-retour complet', () {
      const DessinCarte d = DessinCarte(
        largeur: 4096,
        hauteur: 2304,
        style: StyleCarte.sahel,
        calques: <CalqueCarte>[
          CalqueCarte(id: 'terrain', type: TypeCalque.terrain),
          CalqueCarte(
            id: 'c2',
            type: TypeCalque.tampons,
            nom: 'Villes',
            visible: false,
            verrouille: true,
            opacite: 0.5,
          ),
        ],
        tampons: <TamponPose>[
          TamponPose(
            id: 't1',
            calque: 'c2',
            asset: 'depart/baobab-1',
            position: Offset(100, 200),
            rotation: 0.5,
            echelle: 1.5,
            miroir: true,
          ),
        ],
        textes: <TexteCarte>[
          TexteCarte(
            id: 'x1',
            calque: 'textes',
            texte: 'Mer des Sables',
            points: <Offset>[
              Offset(10, 10),
              Offset(50, 0),
              Offset(90, 0),
              Offset(130, 10),
            ],
            police: PoliceCarte.titre,
            taille: 48,
            couleur: Color(0xFF123456),
            ombre: true,
          ),
        ],
        effets: EffetsCarte(
          vieillissement: 0.4,
          grille: GrilleCarte.hexagonale,
          pasGrille: 128,
          rose: Offset(300, 300),
          echelle: Offset(50, 2200),
        ),
      );
      const Carte c = Carte(
        titre: 'Sahel',
        tuiles: InfosTuiles(dossier: '', largeur: 4096, hauteur: 2304),
        dessin: d,
      );
      final Carte? relue = Carte.depuisJson(c.versTexteJson());
      expect(relue?.dessin, d);
      expect(relue?.autres, isEmpty);
    });

    test('texte : ligne puis courbe, chemin de Bézier', () {
      const TexteCarte t = TexteCarte(
        id: 'a',
        calque: 'textes',
        texte: 'Niani',
        points: <Offset>[Offset.zero, Offset(300, 0)],
      );
      final TexteCarte c = t.courbe();
      expect(c.points, hasLength(4));
      expect(c.points.first, Offset.zero);
      expect(c.points.last, const Offset(300, 0));
      final double l = c.chemin.computeMetrics().first.length;
      expect(l, greaterThan(300));
    });
  });

  group('pack de départ', () {
    test('au moins 150 tampons, dont le style Sahel et savane', () {
      final PackTampons? pack = PackTampons.depuisManifest(
        File('${PackTampons.dossierDepart}/manifest.json').readAsStringSync(),
        lire: (String f) async => Uint8List(0),
      );
      expect(pack, isNotNull);
      expect(pack!.tampons.length, greaterThanOrEqualTo(150));
      expect(pack.licence, contains('CC0'));
      final Set<String> sahel = <String>{
        for (final AssetTampon t in pack.tampons)
          if (t.categorie == 'sahel') t.id.split('-').first,
      };
      expect(
        sahel,
        containsAll(<String>[
          'baobab',
          'case',
          'grenier',
          'mosquee',
          'falaise',
          'fleuve',
        ]),
      );
      for (final AssetTampon t in pack.tampons) {
        expect(
          File('${PackTampons.dossierDepart}/${t.fichier}').existsSync(),
          isTrue,
          reason: t.fichier,
        );
      }
    });

    test('un manifeste refuse les chemins qui sortent du pack', () {
      final PackTampons? pack = PackTampons.depuisManifest(
        jsonEncode(<String, Object?>{
          'id': 'x',
          'tampons': <Object?>[
            <String, Object?>{
              'id': 'a',
              'fichier': '../../secret.png',
              'largeur': 10,
              'hauteur': 10,
            },
            <String, Object?>{
              'id': 'b',
              'fichier': 'images/b.png',
              'largeur': 10,
              'hauteur': 10,
            },
          ],
        }),
        lire: (String f) async => Uint8List(0),
      );
      expect(pack!.tampons.map((AssetTampon t) => t.id), <String>['b']);
    });
  });

  group('stockage', () {
    late Directory racine;
    setUp(() => racine = Directory.systemTemp.createTempSync('dessin_'));
    tearDown(() => racine.deleteSync(recursive: true));

    test('créer une île, relire le terrain tuile par tuile', () async {
      final CarteRepository depot = CarteRepository(racine.path);
      final Result<Carte> r = await StockageDessin.creer(
        depot,
        titre: 'Île',
        dessin: const DessinCarte(largeur: 2048, hauteur: 1152),
        depart: DepartCarte.ile,
        graine: 2,
      );
      final Carte c = r.valeurOuNull!;
      expect(c.chemin, 'Cartes/Île.carte');
      expect(c.dessin?.largeur, 2048);
      expect(File(depot.apercu(c)).existsSync(), isTrue);
      final Carte relue = (await depot.lire(c.chemin)).valeurOuNull!;
      expect(relue.dessin, c.dessin);

      final MasquesTerrain m = MasquesTerrain(largeur: 2048, hauteur: 1152);
      await StockageDessin.chargerTuiles(depot.absolu(c.chemin), m);
      expect(m.estPeinte(0), isTrue);
      expect(m.nonEnregistrees, isEmpty);
      // Centre de l'île : de la terre.
      expect(m.poids(TerrainCarte.eau, const Offset(1024, 576)), lessThan(128));

      // Peindre, enregistrer la tuile touchée, relire.
      final Set<int> t = m.peindre(
        const Offset(100, 100),
        50,
        TerrainCarte.neige,
      );
      await StockageDessin.enregistrerTuiles(depot.absolu(c.chemin), m, t);
      final MasquesTerrain m2 = MasquesTerrain(largeur: 2048, hauteur: 1152);
      await StockageDessin.chargerTuiles(depot.absolu(c.chemin), m2);
      expect(m2.poids(TerrainCarte.neige, const Offset(100, 100)), 255);
      expect(
        File(p.join(depot.absolu(c.chemin), 'terrain', '0_a.png')).existsSync(),
        isTrue,
      );
    });
  });
}
