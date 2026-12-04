// Cartes de l'univers d'exemple « Les Terres de Kalaba » : une carte du
// monde dessinée (style Sahel) et une sous-carte, le pays de Djéliba.
// Les repères sont reliés aux fiches de lieux de l'univers.
//
// Appelé par tool/coffre_exemple.sh (les cartes ont besoin de dart:ui,
// d'où `flutter test`) :
//
//   flutter test tool/cartes_exemple_test.dart --dart-define=COFFRE=<dossier>
@Tags(<String>['outil'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/generation_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';

const String coffre = String.fromEnvironment('COFFRE');

/// Taille des deux cartes (la plus petite proposée : l'exemple reste
/// léger).
const int largeur = 2048;
const int hauteur = 1152;

void main() {
  test('cartes de l’univers d’exemple', () async {
    if (coffre.isEmpty) {
      markTestSkipped('COFFRE non fourni.');
      return;
    }
    final Map<String, String> ids = _idsDesLieux(coffre);
    const CarteRepository depot = CarteRepository(coffre);
    const String cheminMonde = 'Cartes/Les Terres de Kalaba.carte';
    const String cheminPays = 'Cartes/Pays de Djéliba.carte';

    final Carte monde = await _monde(depot, cheminMonde, cheminPays, ids);
    final Carte pays = await _pays(depot, cheminPays, cheminMonde, ids);
    expect(monde.reperes, isNotEmpty);
    expect(pays.parent, cheminMonde);
  });
}

/// Titre → id des fiches de lieux (front-matter).
Map<String, String> _idsDesLieux(String racine) {
  final Map<String, String> ids = <String, String>{};
  for (final File f in Directory(
    p.join(racine, 'Lieux'),
  ).listSync().whereType<File>()) {
    final String texte = f.readAsStringSync();
    final String? id = RegExp(
      r'^id: (\S+)$',
      multiLine: true,
    ).firstMatch(texte)?[1];
    if (id != null) ids[p.basenameWithoutExtension(f.path)] = id;
  }
  return ids;
}

/// Masques générés (île ou continent), comme dans l'éditeur.
MasquesTerrain _terrain(DepartCarte depart, int graine) {
  final MasquesTerrain m = MasquesTerrain(largeur: largeur, hauteur: hauteur);
  final MasquesGeneres g = genererTerrainSync(
    largeurMasque: m.largeurMasque,
    hauteurMasque: m.hauteurMasque,
    depart: depart,
    style: StyleCarte.sahel,
    graine: graine,
  );
  m.remplirDepuis(g.a, g.b);
  return m;
}

/// Point de terre le plus proche de [cible] (coordonnées 0 à 1) où le
/// terrain [t] domine le plus, dans un rayon de [rayon] (0 à 1).
Offset _chercher(
  MasquesTerrain m,
  Offset cible,
  TerrainCarte t, {
  double rayon = 0.18,
}) {
  Offset meilleur = Offset(cible.dx * largeur, cible.dy * hauteur);
  double score = -1;
  for (double y = cible.dy - rayon; y <= cible.dy + rayon; y += 0.008) {
    for (double x = cible.dx - rayon; x <= cible.dx + rayon; x += 0.006) {
      if (x < 0.06 || x > 0.94 || y < 0.08 || y > 0.92) continue;
      final Offset o = Offset(x * largeur, y * hauteur);
      if (m.poids(TerrainCarte.eau, o) > 40) continue;
      final double d = (Offset(x, y) - cible).distance;
      final double s = m.poids(t, o) - d * 400;
      if (s > score) {
        score = s;
        meilleur = o;
      }
    }
  }
  return meilleur;
}

/// Fleuve : ligne sinueuse de [depart] jusqu'à la mer, peinte en eau.
List<Offset> _fleuve(MasquesTerrain m, Offset depart, Offset direction) {
  final math.Random r = math.Random(7);
  final List<Offset> points = <Offset>[depart];
  Offset o = depart;
  Offset d = direction / direction.distance;
  for (int i = 0; i < 400; i++) {
    final double angle = (r.nextDouble() - 0.5) * 0.5;
    d = Offset(
      d.dx * math.cos(angle) - d.dy * math.sin(angle),
      d.dx * math.sin(angle) + d.dy * math.cos(angle),
    );
    // Le cours garde son cap général.
    d = d * 0.8 + direction / direction.distance * 0.2;
    d = d / d.distance;
    o += d * 14;
    points.add(o);
    // Lit assez large pour que l'eau se voie entre les deux rives.
    final double largeurLit = 10 + i * 0.08;
    m.peindre(o, largeurLit.clamp(10, 17), TerrainCarte.eau, durete: 0.8);
    if (m.poids(TerrainCarte.eau, o + d * 30) > 200 ||
        o.dx < 0 ||
        o.dy < 0 ||
        o.dx > largeur ||
        o.dy > hauteur) {
      break;
    }
  }
  return points;
}

/// Tampons dispersés sur un terrain (savane, forêt, désert…).
List<TamponPose> _semer(
  MasquesTerrain m,
  math.Random r, {
  required String prefixe,
  required List<String> assets,
  required TerrainCarte terrain,
  required int nombre,
  double echelle = 0.55,
  List<Offset> eviter = const <Offset>[],
}) {
  final List<TamponPose> t = <TamponPose>[];
  int essais = 0;
  while (t.length < nombre && essais++ < nombre * 60) {
    final Offset o = Offset(
      largeur * (0.05 + r.nextDouble() * 0.9),
      hauteur * (0.07 + r.nextDouble() * 0.86),
    );
    if (m.poids(terrain, o) < 170) continue;
    if (eviter.any((Offset e) => (e - o).distance < 110)) continue;
    if (t.any((TamponPose x) => (x.position - o).distance < 38)) continue;
    t.add(
      TamponPose(
        id: '$prefixe-${t.length}',
        calque: 'tampons',
        asset: 'depart/${assets[r.nextInt(assets.length)]}',
        position: o,
        echelle: echelle * (0.85 + r.nextDouble() * 0.3),
        miroir: r.nextBool(),
      ),
    );
  }
  return t;
}

TamponPose _tampon(String id, String asset, Offset o, [double e = 0.8]) =>
    TamponPose(
      id: id,
      calque: 'tampons',
      asset: 'depart/$asset',
      position: o,
      echelle: e,
    );

TexteCarte _nom(
  String id,
  String texte,
  Offset centre, {
  double taille = 30,
  PoliceCarte police = PoliceCarte.carte,
  double courbe = 0,
}) {
  // Demi-longueur du chemin : capitales espacées plus larges.
  final double demi =
      texte.length * taille * (police == PoliceCarte.titre ? 0.42 : 0.27);
  return TexteCarte(
    id: id,
    calque: 'textes',
    texte: texte,
    police: police,
    taille: taille,
    points: <Offset>[
      centre + Offset(-demi, 0),
      centre + Offset(0, -courbe),
      centre + Offset(demi, 0),
    ],
  );
}

Future<Carte> _enregistrer(
  CarteRepository depot,
  String chemin,
  MasquesTerrain masques,
  Carte carte,
) async {
  final String dossier = depot.absolu(chemin);
  await Directory(dossier).create(recursive: true);
  await StockageDessin.enregistrerTuiles(
    dossier,
    masques,
    List<int>.generate(masques.nombreTuiles, (int i) => i),
  );
  await EcritureAtomique.ecrireOctets(
    p.join(dossier, CarteRepository.fichierApercu),
    StockageDessin.apercuTerrain(masques, StyleCarte.sahel),
  );
  return (await depot.enregistrer(carte)).valeurOuNull!;
}

Future<Carte> _monde(
  CarteRepository depot,
  String chemin,
  String cheminPays,
  Map<String, String> ids,
) async {
  final MasquesTerrain m = _terrain(DepartCarte.continent, 1522);
  final math.Random r = math.Random(1522);

  final Offset forges = _chercher(
    m,
    const Offset(0.68, 0.3),
    TerrainCarte.roche,
  );
  final Offset desert = _chercher(
    m,
    const Offset(0.3, 0.32),
    TerrainCarte.desert,
  );
  final Offset foret = _chercher(
    m,
    const Offset(0.62, 0.7),
    TerrainCarte.foret,
  );
  final List<Offset> fleuve = _fleuve(
    m,
    forges + const Offset(-30, 40),
    const Offset(-0.35, 1),
  );
  final Offset djeliba =
      fleuve[(fleuve.length * 0.45).round()] + const Offset(26, 0);
  final Offset niani = _chercher(
    m,
    const Offset(0.45, 0.55),
    TerrainCarte.herbe,
    rayon: 0.1,
  );
  final Offset estuaire = fleuve.last;

  final List<Offset> lieux = <Offset>[forges, desert, foret, djeliba, niani];
  final List<TamponPose> tampons = <TamponPose>[
    ..._semer(
      m,
      r,
      prefixe: 'savane',
      assets: <String>[
        'acacia-1',
        'acacia-3',
        'acacia-5',
        'baobab-2',
        'baobab-4',
      ],
      terrain: TerrainCarte.herbe,
      nombre: 45,
      eviter: lieux,
    ),
    ..._semer(
      m,
      r,
      prefixe: 'foret',
      assets: <String>[
        'baobab-1',
        'baobab-3',
        'baobab-6',
        'feuillu-2',
        'feuillu-5',
      ],
      terrain: TerrainCarte.foret,
      nombre: 30,
      eviter: lieux,
    ),
    ..._semer(
      m,
      r,
      prefixe: 'roche',
      assets: <String>['montagne-2', 'montagne-5', 'colline-3'],
      terrain: TerrainCarte.roche,
      nombre: 16,
      echelle: 0.7,
      eviter: lieux,
    ),
    ..._semer(
      m,
      r,
      prefixe: 'erg',
      assets: <String>['rocher-2', 'rocher-4', 'tente-2'],
      terrain: TerrainCarte.desert,
      nombre: 8,
      echelle: 0.5,
      eviter: lieux,
    ),
    _tampon('forges-1', 'montagne-3', forges + const Offset(-40, -10), 1.1),
    _tampon('forges-2', 'montagne-7', forges + const Offset(30, 6), 1),
    _tampon('desert-oasis', 'oasis-2', desert),
    _tampon('foret-baobab', 'baobab-8', foret, 1),
    _tampon('djeliba', 'concession-3', djeliba, 0.9),
    _tampon(
      'djeliba-mosquee',
      'mosquee-2',
      djeliba + const Offset(36, -18),
      0.75,
    ),
    _tampon('niani', 'mosquee-5', niani, 1),
    _tampon('niani-cases', 'concession-5', niani + const Offset(-46, 14)),
    _tampon('estuaire', 'phare-1', estuaire + const Offset(10, -30), 0.7),
  ];

  final Offset centreMer = _mer(m);
  final List<TexteCarte> textes = <TexteCarte>[
    _nom(
      'titre',
      'TERRES DE KALABA',
      const Offset(largeur * 0.5, 70),
      taille: 58,
      police: PoliceCarte.titre,
      courbe: 26,
    ),
    _nom('mer', 'Mer des Griots', centreMer, taille: 40, courbe: 30),
    _nom('forges', 'Montagne des Forges', forges + const Offset(0, -78)),
    _nom(
      'desert',
      'Désert du Silence',
      desert + const Offset(0, -70),
      taille: 34,
      courbe: 14,
    ),
    _nom('foret', 'Forêt des Murmures', foret + const Offset(0, -64)),
    _nom(
      'fleuve',
      'fleuve Kalaba',
      fleuve[(fleuve.length * 0.25).round()] + const Offset(64, 0),
      taille: 22,
    ),
  ];

  Repere repere(String titre, Offset o, IconeRepere icone, {String? sous}) =>
      Repere(
        id: 'r-${titre.hashCode.abs()}',
        position: o,
        ficheId: ids[titre],
        libelle: titre,
        icone: icone,
        sousCarte: sous,
      );

  final Carte carte = Carte(
    titre: 'Les Terres de Kalaba',
    chemin: chemin,
    tuiles: const InfosTuiles(dossier: '', largeur: largeur, hauteur: hauteur),
    reperes: <Repere>[
      repere('Niani-la-Neuve', niani, IconeRepere.royaume),
      repere('Cité de Djéliba', djeliba, IconeRepere.ville, sous: cheminPays),
      repere('Montagne des Forges', forges, IconeRepere.nature),
      repere('Désert du Silence', desert, IconeRepere.region),
      repere('Forêt des Murmures', foret, IconeRepere.nature),
      repere(
        'Fleuve Kalaba',
        fleuve[(fleuve.length * 0.7).round()],
        IconeRepere.nature,
      ),
    ],
    zones: <Trace>[
      Trace(
        id: 'zone-desert',
        couleur: const Color(0xFFD08A3A),
        points: <Offset>[
          for (int i = 0; i < 9; i++)
            desert +
                Offset(
                  math.cos(i * math.pi * 2 / 9) * (190 + (i.isEven ? 30 : -20)),
                  math.sin(i * math.pi * 2 / 9) * (120 + (i.isOdd ? 25 : -10)),
                ),
        ],
      ),
    ],
    trajets: <Trace>[
      Trace(
        id: 'trajet-caravane',
        libelle: 'Route des caravanes',
        duree: '12 jours de caravane',
        couleur: const Color(0xFF8C3B1F),
        // De Niani à l'oasis du désert.
        points: <Offset>[
          niani,
          Offset.lerp(niani, desert, 0.35)! + const Offset(-40, 10),
          Offset.lerp(niani, desert, 0.7)! + const Offset(10, 30),
          desert + const Offset(30, 40),
        ],
      ),
    ],
    dessin: DessinCarte(
      largeur: largeur,
      hauteur: hauteur,
      style: StyleCarte.sahel,
      tampons: tampons,
      textes: textes,
      effets: const EffetsCarte(
        vieillissement: 0.25,
        rose: Offset(largeur - 150, hauteur - 160),
        echelle: Offset(130, hauteur - 70),
      ),
    ),
  );
  return await _enregistrer(depot, chemin, m, carte);
}

/// Centre approximatif de la plus grande étendue d'eau, loin des bords
/// de la terre (pour le nom de la mer).
Offset _mer(MasquesTerrain m) {
  Offset meilleur = const Offset(largeur * 0.15, hauteur * 0.8);
  double score = -1;
  for (double y = 0.15; y <= 0.9; y += 0.05) {
    for (double x = 0.1; x <= 0.9; x += 0.04) {
      double s = 0;
      for (final Offset d in const <Offset>[
        Offset(-0.08, 0),
        Offset(0.08, 0),
        Offset(0, -0.06),
        Offset(0, 0.06),
        Offset.zero,
      ]) {
        s += m.poids(
          TerrainCarte.eau,
          Offset((x + d.dx) * largeur, (y + d.dy) * hauteur),
        );
      }
      if (s > score) {
        score = s;
        meilleur = Offset(x * largeur, y * hauteur);
      }
    }
  }
  return meilleur;
}

/// Graine du pays de Djéliba : beaucoup de terre, et de la savane plutôt
/// que du désert (le pays est au bord du fleuve).
int _graineVerte() {
  int meilleure = 1;
  double score = -1;
  for (int g = 1; g <= 40; g++) {
    final MasquesTerrain m = _terrain(DepartCarte.continent, g);
    int terre = 0;
    int vert = 0;
    int n = 0;
    for (double y = 0.05; y < 1; y += 0.05) {
      for (double x = 0.05; x < 1; x += 0.05) {
        final Offset o = Offset(x * largeur, y * hauteur);
        n++;
        if (m.poids(TerrainCarte.eau, o) > 128) continue;
        terre++;
        if (m.poids(TerrainCarte.herbe, o) + m.poids(TerrainCarte.foret, o) >
            128) {
          vert++;
        }
      }
    }
    final double part = terre / n;
    final double s = part > 0.4 && part < 0.7 ? vert / math.max(1, terre) : 0;
    if (s > score) {
      score = s;
      meilleure = g;
    }
  }
  return meilleure;
}

/// Direction de la côte la plus proche depuis [o].
Offset _versLaMer(MasquesTerrain m, Offset o) {
  Offset meilleure = const Offset(0, 1);
  double plusCourte = double.infinity;
  for (int k = 0; k < 24; k++) {
    final Offset d = Offset(
      math.cos(k * math.pi / 12),
      math.sin(k * math.pi / 12),
    );
    for (double l = 20; l < 1400; l += 20) {
      final Offset q = o + d * l;
      if (q.dx < 0 || q.dy < 0 || q.dx > largeur || q.dy > hauteur) break;
      if (m.poids(TerrainCarte.eau, q) > 200) {
        if (l < plusCourte) {
          plusCourte = l;
          meilleure = d;
        }
        break;
      }
    }
  }
  return meilleure;
}

/// Sous-carte : le pays de Djéliba, une île de savane traversée par le
/// fleuve, avec la cité au bord de l'eau.
Future<Carte> _pays(
  CarteRepository depot,
  String chemin,
  String parent,
  Map<String, String> ids,
) async {
  final int graine = _graineVerte();
  final MasquesTerrain m = _terrain(DepartCarte.continent, graine);
  final math.Random r = math.Random(graine);
  final Offset source = _chercher(
    m,
    const Offset(0.5, 0.5),
    TerrainCarte.roche,
    rayon: 0.4,
  );
  final List<Offset> fleuve = _fleuve(m, source, _versLaMer(m, source));
  final Offset cite =
      fleuve[(fleuve.length * 0.55).round()] + const Offset(30, 0);
  final Offset foret = _chercher(
    m,
    const Offset(0.3, 0.45),
    TerrainCarte.foret,
    rayon: 0.25,
  );
  final Offset forge = _chercher(
    m,
    const Offset(0.7, 0.35),
    TerrainCarte.herbe,
    rayon: 0.15,
  );

  final List<Offset> lieux = <Offset>[cite, foret, forge];
  final Carte carte = Carte(
    titre: 'Pays de Djéliba',
    chemin: chemin,
    parent: parent,
    tuiles: const InfosTuiles(dossier: '', largeur: largeur, hauteur: hauteur),
    reperes: <Repere>[
      Repere(
        id: 'r-cite',
        position: cite,
        ficheId: ids['Cité de Djéliba'],
        libelle: 'Cité de Djéliba',
        icone: IconeRepere.ville,
      ),
      Repere(
        id: 'r-foret',
        position: foret,
        ficheId: ids['Forêt des Murmures'],
        libelle: 'Forêt des Murmures',
        icone: IconeRepere.nature,
      ),
      Repere(
        id: 'r-fleuve',
        // Le point du fleuve le plus loin de la cité.
        position: fleuve.reduce(
          (Offset a, Offset b) =>
              (a - cite).distance >= (b - cite).distance ? a : b,
        ),
        ficheId: ids['Fleuve Kalaba'],
        libelle: 'Fleuve Kalaba',
        icone: IconeRepere.nature,
      ),
    ],
    trajets: <Trace>[
      Trace(
        id: 'trajet-forge',
        libelle: 'Sentier des forgerons',
        duree: 'une demi-journée à pied',
        couleur: const Color(0xFF8C3B1F),
        points: <Offset>[
          cite,
          Offset.lerp(cite, forge, 0.5)! + const Offset(0, -50),
          forge,
        ],
      ),
    ],
    dessin: DessinCarte(
      largeur: largeur,
      hauteur: hauteur,
      style: StyleCarte.sahel,
      tampons: <TamponPose>[
        ..._semer(
          m,
          r,
          prefixe: 'savane',
          assets: <String>[
            'acacia-2',
            'acacia-4',
            'baobab-5',
            'grenier-2',
            'case-3',
          ],
          terrain: TerrainCarte.herbe,
          nombre: 40,
          echelle: 0.7,
          eviter: lieux,
        ),
        ..._semer(
          m,
          r,
          prefixe: 'foret',
          assets: <String>['baobab-1', 'baobab-7', 'baobab-9', 'feuillu-3'],
          terrain: TerrainCarte.foret,
          nombre: 26,
          echelle: 0.75,
          eviter: lieux,
        ),
        ..._semer(
          m,
          r,
          prefixe: 'erg',
          assets: <String>['rocher-1', 'rocher-3', 'rocher-5'],
          terrain: TerrainCarte.desert,
          nombre: 10,
          echelle: 0.6,
          eviter: lieux,
        ),
        _tampon('cite-1', 'concession-1', cite, 1.1),
        _tampon('cite-2', 'mosquee-3', cite + const Offset(54, -30), 1),
        _tampon('cite-3', 'grenier-4', cite + const Offset(-50, 22)),
        _tampon('cite-4', 'case-5', cite + const Offset(20, 46)),
        _tampon('pont', 'pont-2', cite + const Offset(-30, -10)),
        _tampon('foret', 'baobab-10', foret, 1.3),
        _tampon('forge-1', 'case-1', forge, 0.9),
        _tampon('forge-2', 'puits-2', forge + const Offset(40, 10)),
        _tampon(
          'pirogue',
          'navire-1',
          fleuve.last + const Offset(-40, 30),
          0.6,
        ),
      ],
      textes: <TexteCarte>[
        _nom(
          'titre',
          'PAYS DE DJÉLIBA',
          const Offset(largeur * 0.5, 70),
          taille: 54,
          police: PoliceCarte.titre,
          courbe: 22,
        ),
        _nom('cite', 'Djéliba', cite + const Offset(0, -80), taille: 40),
        _nom(
          'foret',
          'Forêt des Murmures',
          foret + const Offset(0, -70),
          taille: 32,
        ),
        _nom(
          'forge',
          'Forge de Bakary',
          forge + const Offset(0, 56),
          taille: 26,
        ),
        _nom('mer', 'Mer des Griots', _mer(m), taille: 38, courbe: 26),
      ],
      effets: const EffetsCarte(
        vieillissement: 0.25,
        rose: Offset(largeur - 150, hauteur - 160),
        echelle: Offset(130, hauteur - 70),
        libelleEchelle: '10 lieues',
      ),
    ),
  );
  return await _enregistrer(depot, chemin, m, carte);
}
