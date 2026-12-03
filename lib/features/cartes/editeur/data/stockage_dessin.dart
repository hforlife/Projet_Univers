import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Color, Offset;

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/generation_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';

/// Terrain d'une carte dessinée sur disque : `terrain/<n>_a.png` et
/// `terrain/<n>_b.png` par tuile peinte (PNG RVBA sans perte ; une tuile
/// absente vaut le terrain de fond).
abstract final class StockageDessin {
  static const String dossierTerrain = 'terrain';

  static String _fichier(String dossierCarte, int i, String cote) =>
      p.join(dossierCarte, dossierTerrain, '${i}_$cote.png');

  /// Écrit les tuiles [tuiles] (encodage dans un isolat) ; une tuile
  /// jamais peinte efface ses fichiers.
  static Future<void> enregistrerTuiles(
    String dossierCarte,
    MasquesTerrain masques,
    Iterable<int> tuiles,
  ) async {
    final List<(int, Uint8List, Uint8List)> a = <(int, Uint8List, Uint8List)>[];
    final List<int> vides = <int>[];
    for (final int i in tuiles) {
      final DonneesTuile? t = masques.brute(i);
      if (t == null) {
        vides.add(i);
      } else {
        a.add((i, Uint8List.fromList(t.a), Uint8List.fromList(t.b)));
      }
    }
    final List<(int, Uint8List, Uint8List)> png = await Isolate.run(
      () => <(int, Uint8List, Uint8List)>[
        for (final (int i, Uint8List ta, Uint8List tb) in a)
          (i, _png(ta), _png(tb)),
      ],
      debugName: 'enregistrement du terrain',
    );
    await Directory(p.join(dossierCarte, dossierTerrain))
        .create(recursive: true);
    for (final (int i, Uint8List ta, Uint8List tb) in png) {
      await EcritureAtomique.ecrireOctets(_fichier(dossierCarte, i, 'a'), ta);
      await EcritureAtomique.ecrireOctets(_fichier(dossierCarte, i, 'b'), tb);
    }
    for (final int i in vides) {
      for (final String c in <String>['a', 'b']) {
        final File f = File(_fichier(dossierCarte, i, c));
        if (f.existsSync()) await f.delete();
      }
    }
  }

  static Uint8List _png(Uint8List rvba) => img.encodePng(
    img.Image.fromBytes(
      width: MasquesTerrain.cote,
      height: MasquesTerrain.cote,
      bytes: rvba.buffer,
      numChannels: 4,
    ),
    level: 1,
  );

  /// Lit les tuiles de [dossierCarte] dans [masques] (décodage dans un
  /// isolat). Une tuile illisible reste au terrain de fond.
  static Future<void> chargerTuiles(
    String dossierCarte,
    MasquesTerrain masques,
  ) async {
    final Directory d = Directory(p.join(dossierCarte, dossierTerrain));
    if (!d.existsSync()) return;
    final List<(int, String, String)> fichiers = <(int, String, String)>[];
    for (int i = 0; i < masques.nombreTuiles; i++) {
      final String a = _fichier(dossierCarte, i, 'a');
      final String b = _fichier(dossierCarte, i, 'b');
      if (File(a).existsSync() && File(b).existsSync()) {
        fichiers.add((i, a, b));
      }
    }
    final List<(int, Uint8List, Uint8List)> lues = await Isolate.run(
      () => <(int, Uint8List, Uint8List)>[
        for (final (int i, String a, String b) in fichiers)
          if ((_lire(a), _lire(b)) case (
            final Uint8List ta,
            final Uint8List tb,
          ))
            (i, ta, tb),
      ],
      debugName: 'lecture du terrain',
    );
    for (final (int i, Uint8List a, Uint8List b) in lues) {
      masques.remplacer(i, (a: a, b: b));
    }
    masques.nonEnregistrees.clear();
  }

  static Uint8List? _lire(String chemin) {
    try {
      final img.Image? i = img.decodePng(File(chemin).readAsBytesSync());
      if (i == null ||
          i.width != MasquesTerrain.cote ||
          i.height != MasquesTerrain.cote) {
        return null;
      }
      return i.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
    } on Object {
      return null;
    }
  }

  /// Miniature du terrain seul (sans tampons ni textes), calculée sans
  /// moteur graphique : pour la liste des cartes, juste après la création.
  static Uint8List apercuTerrain(
    MasquesTerrain masques,
    StyleCarte style, {
    int largeur = 320,
  }) {
    final int hauteur = (largeur * masques.hauteur / masques.largeur).round();
    final img.Image sortie = img.Image(width: largeur, height: hauteur);
    final List<(double, double, double)> couleurs = <(double, double, double)>[
      for (final Color c in style.terrains) (c.r * 255, c.g * 255, c.b * 255),
    ];
    for (int y = 0; y < hauteur; y++) {
      for (int x = 0; x < largeur; x++) {
        final double cx = (x + 0.5) * masques.largeur / largeur;
        final double cy = (y + 0.5) * masques.hauteur / hauteur;
        double r = 0;
        double v = 0;
        double b = 0;
        for (final TerrainCarte t in TerrainCarte.values) {
          final int w = masques.poids(t, Offset(cx, cy));
          if (w == 0) continue;
          r += couleurs[t.index].$1 * w;
          v += couleurs[t.index].$2 * w;
          b += couleurs[t.index].$3 * w;
        }
        sortie.setPixelRgb(x, y, r ~/ 255, v ~/ 255, b ~/ 255);
      }
    }
    return img.encodePng(sortie, level: 1);
  }

  /// Crée une carte dessinée : dossier `.carte`, terrain de départ (vide,
  /// île ou continent générés dans un isolat), miniature, `carte.json`.
  static Future<Result<Carte>> creer(
    CarteRepository depot, {
    required String titre,
    required DessinCarte dessin,
    required DepartCarte depart,
    int graine = 1,
  }) async {
    final String chemin = depot.cheminLibre(titre);
    final Directory d = Directory(depot.absolu(chemin));
    try {
      await d.create(recursive: true);
      final MasquesTerrain masques = MasquesTerrain(
        largeur: dessin.largeur,
        hauteur: dessin.hauteur,
      );
      if (depart != DepartCarte.vide) {
        final MasquesGeneres g = await genererTerrain(
          largeurMasque: masques.largeurMasque,
          hauteurMasque: masques.hauteurMasque,
          depart: depart,
          style: dessin.style,
          graine: graine,
        );
        masques.remplirDepuis(g.a, g.b);
        await enregistrerTuiles(
          d.path,
          masques,
          List<int>.generate(masques.nombreTuiles, (int i) => i),
        );
      }
      await EcritureAtomique.ecrireOctets(
        p.join(d.path, CarteRepository.fichierApercu),
        apercuTerrain(masques, dessin.style),
      );
      return await depot.enregistrer(
        Carte(
          titre: titre.trim(),
          chemin: chemin,
          tuiles: InfosTuiles(
            dossier: '',
            largeur: dessin.largeur,
            hauteur: dessin.hauteur,
          ),
          dessin: dessin,
        ),
      );
    } on Object catch (erreur, pile) {
      if (d.existsSync()) d.deleteSync(recursive: true);
      return Echec<Carte>(
        EchecFichier(
          message: 'Création de la carte impossible.',
          chemin: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}
