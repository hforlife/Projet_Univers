// Critère du lot V2-2 : 1 000 éléments sur une toile à 30 images/s ou
// plus. Mesure du coût CPU du dessin (le GPU se mesure dans l'appli :
// integration_test/toile_images_test.dart).
@Tags(<String>['mesure'])
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/theme/theme_app.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/peintre_toile.dart';

/// 1 000 éléments : 40 groupes de 24 cartes (texte, fiches, liens), et
/// des flèches entre voisines.
Toile grandeToile({int groupes = 40, int parGroupe = 24}) {
  final math.Random r = math.Random(5);
  final List<ElementToile> e = <ElementToile>[];
  final List<ConnexionToile> c = <ConnexionToile>[];
  for (int g = 0; g < groupes; g++) {
    final int gx = (g % 8) * 2200;
    final int gy = (g ~/ 8) * 1500;
    e.add(
      ElementGroupe(
        id: 'g$g',
        x: gx - 40,
        y: gy - 40,
        largeur: 2000,
        hauteur: 1300,
        libelle: 'Groupe $g',
        couleur: CouleurToile('${1 + g % 6}'),
      ),
    );
    for (int i = 0; i < parGroupe; i++) {
      final String id = 'n${g}_$i';
      final int x = gx + (i % 6) * 320;
      final int y = gy + (i ~/ 6) * 300;
      e.add(switch (i % 3) {
        0 => ElementTexte(
          id: id,
          x: x,
          y: y,
          largeur: 260,
          hauteur: 200,
          texte:
              '# Idée $i\nUn paragraphe de plusieurs lignes, avec un '
              '[[lien]] et du texte pour remplir la carte ${r.nextInt(99)}.',
        ),
        1 => ElementFichier(
          id: id,
          x: x,
          y: y,
          largeur: 260,
          hauteur: 200,
          fichier: 'Personnages/Personnage $g-$i.md',
          couleur: i % 4 == 0 ? const CouleurToile('4') : null,
        ),
        _ => ElementLien(
          id: id,
          x: x,
          y: y,
          largeur: 260,
          hauteur: 200,
          url: 'https://exemple.org/$g/$i',
        ),
      });
      if (i > 0) {
        c.add(
          ConnexionToile(
            id: 'e$id',
            de: 'n${g}_${i - 1}',
            vers: id,
            libelle: i.isEven ? 'allié de' : null,
          ),
        );
      }
    }
  }
  return Toile(elements: e, connexions: c);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dessin de 1 000 éléments : moins de 33 ms par image', () {
    final Toile t = grandeToile();
    expect(t.elements, hasLength(1000));
    final EditeurToile editeur = EditeurToile(
      toile: t,
      enregistrer: (Toile x) async => Succes<Toile>(x),
    );
    final ThemeData theme = ThemeApp.sombre;
    final ValueNotifier<CameraToile> camera = ValueNotifier<CameraToile>(
      const CameraToile(),
    );
    final CacheRenduToile cache = CacheRenduToile();
    final PeintreToile peintre = PeintreToile(
      editeur: editeur,
      camera: camera,
      style: theme.extension<StyleUnivers>()!,
      textes: theme.textTheme,
      cache: cache,
    );
    const Size ecran = Size(1920, 1080);

    (double, double, int) mesurer(
      CameraToile depart, {
      int images = 40,
      void Function(int i)? avant,
    }) {
      final List<double> durees = <double>[];
      int dessines = 0;
      // Première image : textes mis en page au fil des images (budget),
      // mesurée à part ; puis les images suivantes, cache rempli.
      camera.value = depart;
      final Stopwatch froid = Stopwatch()..start();
      final ui.PictureRecorder r0 = ui.PictureRecorder();
      peintre.paint(Canvas(r0), ecran);
      r0.endRecording().dispose();
      froid.stop();
      for (int k = 0; k < 40 && cache.enRetard; k++) {
        final ui.PictureRecorder r = ui.PictureRecorder();
        peintre.paint(Canvas(r), ecran);
        r.endRecording().dispose();
      }
      durees.add(froid.elapsedMicroseconds / 1000);
      for (int i = 1; i < images; i++) {
        avant?.call(i);
        // La vue bouge un peu à chaque image (comme un déplacement).
        camera.value = depart.deplacer(Offset(i * 7.0, i * 3.0));
        final ui.PictureRecorder rec = ui.PictureRecorder();
        final Stopwatch sw = Stopwatch()..start();
        peintre.paint(Canvas(rec), ecran);
        rec.endRecording().dispose();
        sw.stop();
        durees.add(sw.elapsedMicroseconds / 1000);
        dessines = peintre.dessines;
      }
      final double premiere = durees.first;
      final List<double> suite = durees.skip(1).toList()..sort();
      return (premiere, suite[suite.length ~/ 2], dessines);
    }

    final Rect tout = GeometrieToile.bornes(t.elements)!;
    final Map<String, (double, double, int)>
    resultats = <String, (double, double, int)>{
      'vue normale (100 %)': mesurer(const CameraToile()),
      'tout voir (vue d’ensemble)': mesurer(CameraToile.cadrer(tout, ecran)),
      'tous détaillés (30 %)': mesurer(
        CameraToile.cadrer(tout, ecran).aEchelle(0.3, const Offset(960, 540)),
      ),
    };
    // Glissement de 50 cartes pendant le déplacement de la vue.
    editeur
      ..toutSelectionner()
      ..commencerGlissement();
    resultats['glissement de toute la toile (30 %)'] = mesurer(
      const CameraToile(echelle: 0.3),
      avant: (int i) => editeur.glisser(Offset(i * 5.0, 0)),
    );
    editeur.finirGlissement();

    for (final MapEntry<String, (double, double, int)> r in resultats.entries) {
      // ignore: avoid_print — rapport de mesure.
      print(
        'MESURE toile 1 000 éléments, ${r.key} : '
        '${r.value.$3} dessinés, première image '
        '${r.value.$1.toStringAsFixed(1)} ms, puis médiane '
        '${r.value.$2.toStringAsFixed(1)} ms',
      );
      expect(r.value.$2, lessThan(1000 / 30), reason: r.key);
    }
    cache.vider();
    camera.dispose();
    editeur.dispose();
  });

  test('index spatial : 1 000 éléments reconstruits en moins de 10 ms', () {
    final Toile t = grandeToile();
    final EditeurToile editeur = EditeurToile(
      toile: t,
      enregistrer: (Toile x) async => Succes<Toile>(x),
    );
    final Stopwatch sw = Stopwatch()..start();
    for (int i = 0; i < 20; i++) {
      editeur
        ..selectionner('n0_1')
        ..decaler(const Offset(1, 0));
      editeur.index.chercher(const Rect.fromLTWH(0, 0, 2000, 1000));
    }
    sw.stop();
    final double ms = sw.elapsedMicroseconds / 1000 / 20;
    // ignore: avoid_print — rapport de mesure.
    print('MESURE toile : modification + index : ${ms.toStringAsFixed(2)} ms');
    expect(ms, lessThan(10));
    editeur.dispose();
  });
}
