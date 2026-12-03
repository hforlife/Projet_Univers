import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';

void main() {
  late Directory univers;
  late CarteRepository depot;
  late String image;

  setUp(() {
    univers = Directory.systemTemp.createTempSync('cartes_');
    depot = CarteRepository(univers.path);
    image = p.join(univers.path, 'monde.png');
    final img.Image i = img.Image(width: 1300, height: 700)
      ..clear(img.ColorRgb8(30, 90, 160));
    img.fillRect(
      i,
      x1: 600,
      y1: 300,
      x2: 800,
      y2: 500,
      color: img.ColorRgb8(200, 180, 90),
    );
    File(image).writeAsBytesSync(img.encodePng(i));
  });
  tearDown(() => univers.deleteSync(recursive: true));

  test('pyramide de tuiles : niveaux et grilles', () {
    const InfosTuiles t = InfosTuiles(
      dossier: 'tuiles',
      largeur: 8192,
      hauteur: 4608,
    );
    expect(t.niveaux, 5);
    expect(t.grille(0), (16, 9));
    expect(t.grille(4), (1, 1));
    expect(t.dimensions(1), (4096, 2304));
  });

  test('niveau selon le zoom, tuiles visibles seulement', () {
    const InfosTuiles t = InfosTuiles(
      dossier: 'tuiles',
      largeur: 8192,
      hauteur: 4608,
    );
    expect(const CameraCarte().niveau(t), 0);
    expect(const CameraCarte(echelle: 0.5).niveau(t), 1);
    expect(const CameraCarte(echelle: 0.12).niveau(t), 3);
    expect(const CameraCarte(echelle: 0.001).niveau(t), 4);
    // Écran de 1000 × 600 au zoom 1 : 2 × 2 à 3 × 3 tuiles de 512.
    final Rect zone = const CameraCarte(decalage: Offset(-1000, -1000))
        .visible(const Size(1000, 600));
    final List<(int, int)> v = CameraCarte.tuilesVisibles(t, 0, zone).toList();
    expect(v, contains((1, 1)));
    expect(v.length, lessThanOrEqualTo(9));
    expect(
      CameraCarte.tuilesVisibles(t, 0, const Rect.fromLTWH(-500, -500, 10, 10)),
      isEmpty,
    );
  });

  test('importer : tuiles, aperçu, carte.json relu', () async {
    final Carte c = (await depot.importer(
      image: image,
      titre: 'Monde connu',
    )).valeurOuNull!;
    expect(c.chemin, 'Cartes/Monde connu.carte');
    expect(c.tuiles.niveaux, 3);
    for (int z = 0; z < 3; z++) {
      final (int cx, int cy) = c.tuiles.grille(z);
      for (int y = 0; y < cy; y++) {
        for (int x = 0; x < cx; x++) {
          expect(
            File(depot.fichier(c, c.tuiles.tuile(z, x, y))).existsSync(),
            isTrue,
          );
        }
      }
    }
    // Tuile de bord : 1300 − 2 × 512 = 276 px de large.
    final img.Image bord = img.decodePng(
      File(depot.fichier(c, c.tuiles.tuile(0, 2, 0))).readAsBytesSync(),
    )!;
    expect(bord.width, 276);
    expect(File(depot.apercu(c)).existsSync(), isTrue);

    final Carte modifiee = c.copier(
      reperes: <Repere>[
        const Repere(
          id: 'r1',
          position: Offset(700, 400),
          ficheId: 'F1',
          libelle: 'Niani',
          icone: IconeRepere.ville,
          sousCarte: 'Cartes/Niani.carte',
        ),
      ],
      zones: <Trace>[
        const Trace(
          id: 'z1',
          points: <Offset>[Offset.zero, Offset(100, 0), Offset(50, 80)],
          libelle: 'Désert',
        ),
      ],
      trajets: <Trace>[
        const Trace(
          id: 't1',
          points: <Offset>[Offset(10, 10), Offset(600, 300)],
          duree: '3 jours',
        ),
      ],
    );
    await depot.enregistrer(modifiee);
    final Carte relue = (await depot.lire(c.chemin)).valeurOuNull!;
    expect(relue, modifiee);
    expect((await depot.lister()).single.titre, 'Monde connu');
    // Un second import du même nom ne l'écrase pas.
    expect(
      (await depot.importer(
        image: image,
        titre: 'Monde connu',
      )).valeurOuNull!.chemin,
      'Cartes/Monde connu (2).carte',
    );
  });

  test('clés inconnues conservées', () {
    final Carte c = Carte.depuisJson(
      '{"version":1,"titre":"A","tuiles":{"largeur":10,"hauteur":10},'
      '"style":"parchemin","calques":[{"type":"textes","elements":[]}]}',
    )!;
    expect(c.versJson()['style'], 'parchemin');
  });

  test('image illisible : échec, aucun dossier laissé', () async {
    final String faux = p.join(univers.path, 'faux.png');
    File(faux).writeAsStringSync('pas une image');
    expect(await depot.importer(image: faux, titre: 'X'), isA<Echec<Carte>>());
    expect(
      Directory(p.join(univers.path, 'Cartes', 'X.carte')).existsSync(),
      isFalse,
    );
  });

  test('version datée ; suppression vers la corbeille et retour', () async {
    final Carte c = (await depot.importer(
      image: image,
      titre: 'Mali',
    )).valeurOuNull!;
    final Carte v = (await depot.ajouterVersion(
      c,
      image: image,
      epoque: 1235,
      libelle: 'Après Kirina',
    )).valeurOuNull!;
    expect(v.versions.single.epoque, 1235);
    expect(
      File(depot.fichier(v, v.versions.single.tuiles.tuile(0, 0, 0)))
          .existsSync(),
      isTrue,
    );

    final ElementCorbeille e = (await depot.supprimer(v)).valeurOuNull!;
    expect(Directory(depot.absolu(c.chemin)).existsSync(), isFalse);
    await CorbeilleRepository(univers.path).restaurer(e.id);
    expect((await depot.lire(c.chemin)).valeurOuNull!.versions, hasLength(1));
  });
}
