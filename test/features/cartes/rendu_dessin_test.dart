import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/generation_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/export_png.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';

/// Pack de départ lu depuis le dépôt (sans bundle d'assets).
PackTampons packDepart() => PackTampons.depuisManifest(
  File('${PackTampons.dossierDepart}/manifest.json').readAsStringSync(),
  lire: (String f) => File('${PackTampons.dossierDepart}/$f').readAsBytes(),
)!;

/// Polices des cartes (les tests n'ont que la police Ahem sinon).
Future<void> chargerPolicesCarte() async {
  for (final (String famille, String fichier) in <(String, String)>[
    ('NotoSerifDisplay', 'assets/polices/NotoSerifDisplay-Bold.ttf'),
    ('NotoSerifCarte', 'assets/polices/NotoSerif-Italic.ttf'),
  ]) {
    final FontLoader f = FontLoader(famille)
      ..addFont(
        Future<ByteData>.value(
          ByteData.sublistView(File(fichier).readAsBytesSync()),
        ),
      );
    await f.load();
  }
}

/// Île d'exemple : terrain généré, ville, forêts, montagnes, nom courbe.
(MasquesTerrain, DessinCarte) ileExemple(StyleCarte style) {
  const int l = 2048;
  const int h = 1152;
  final MasquesTerrain m = MasquesTerrain(largeur: l, hauteur: h);
  final MasquesGeneres g = genererTerrainSync(
    largeurMasque: m.largeurMasque,
    hauteurMasque: m.hauteurMasque,
    depart: DepartCarte.ile,
    style: style,
    graine: 4,
  );
  m.remplirDepuis(g.a, g.b);
  final DessinCarte d = DessinCarte(
    largeur: l,
    hauteur: h,
    style: style,
    tampons: <TamponPose>[
      const TamponPose(
        id: 'v',
        calque: 'tampons',
        asset: 'depart/ville-1',
        position: ui.Offset(1000, 560),
      ),
      for (int i = 0; i < 6; i++)
        TamponPose(
          id: 'm$i',
          calque: 'tampons',
          asset: 'depart/montagne-${i + 1}',
          position: ui.Offset(1250 + i * 60.0, 420 + (i % 2) * 50.0),
        ),
      for (int i = 0; i < 5; i++)
        TamponPose(
          id: 'b$i',
          calque: 'tampons',
          asset: style == StyleCarte.sahel
              ? 'depart/baobab-${i + 1}'
              : 'depart/feuillu-${i + 1}',
          position: ui.Offset(760 + i * 45.0, 680 + (i % 2) * 30.0),
        ),
    ],
    textes: const <TexteCarte>[
      TexteCarte(
        id: 'titre',
        calque: 'textes',
        texte: 'Île de Kora',
        points: <ui.Offset>[
          ui.Offset(700, 260),
          ui.Offset(900, 200),
          ui.Offset(1150, 200),
          ui.Offset(1350, 260),
        ],
        police: PoliceCarte.titre,
        taille: 56,
      ),
      TexteCarte(
        id: 'ville',
        calque: 'textes',
        texte: 'Niani',
        points: <ui.Offset>[ui.Offset(930, 640), ui.Offset(1070, 640)],
        taille: 30,
      ),
    ],
    effets: const EffetsCarte(
      vieillissement: 0.35,
      grille: GrilleCarte.hexagonale,
      pasGrille: 160,
      rose: ui.Offset(1800, 200),
      echelle: ui.Offset(120, 1040),
    ),
  );
  return (m, d);
}

void main() {
  testWidgets('rendu d’une île : terrain, tampons, textes, effets', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await chargerPolicesCarte();
      await RenduDessin.preparer();
      expect(RenduDessin.pret, isTrue);
      final (MasquesTerrain m, DessinCarte d) = ileExemple(
        StyleCarte.parchemin,
      );
      final RenduDessin r = RenduDessin(
        masques: m,
        packs: <PackTampons>[packDepart()],
      );
      final Uint8List px = await rendreRgba(rendu: r, dessin: d, largeur: 1024);
      expect(px.length, 1024 * 576 * 4);
      // Coin : de l'eau (bleu-vert du parchemin) ; centre : de la terre.
      int canal(int x, int y, int c) => px[(y * 1024 + x) * 4 + c];
      expect(canal(5, 5, 3), 255);
      final img.Image sortie = img.Image.fromBytes(
        width: 1024,
        height: 576,
        bytes: px.buffer,
        numChannels: 4,
      );
      final String? apercu = Platform.environment['APERCU_CARTE'];
      if (apercu != null) {
        File(apercu).writeAsBytesSync(img.encodePng(sortie));
        final (MasquesTerrain m2, DessinCarte d2) = ileExemple(
          StyleCarte.sahel,
        );
        final RenduDessin r2 = RenduDessin(
          masques: m2,
          packs: <PackTampons>[packDepart()],
        );
        File(apercu.replaceFirst('.png', '-sahel.png')).writeAsBytesSync(
          img.encodePng(
            img.Image.fromBytes(
              width: 1024,
              height: 576,
              bytes: (await rendreRgba(
                rendu: r2,
                dessin: d2,
                largeur: 1024,
              )).buffer,
              numChannels: 4,
            ),
          ),
        );
        r2.dispose();
      }
      r.dispose();
    });
  });
}
