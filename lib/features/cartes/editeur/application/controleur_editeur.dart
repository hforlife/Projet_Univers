import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/generation_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/export_png.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';

/// Outils de l'éditeur. En Mode Simple : [pinceau], [gomme], [tampon],
/// [texte].
enum OutilEditeur {
  pinceau,
  gomme,
  tampon,
  dispersion,
  texte,
  selection,
  main;

  static const List<OutilEditeur> simples = <OutilEditeur>[
    pinceau,
    gomme,
    tampon,
    texte,
  ];

  /// Type de calque sur lequel l'outil agit (`null` : aucun).
  TypeCalque? get calque => switch (this) {
    pinceau => TypeCalque.terrain,
    tampon || dispersion => TypeCalque.tampons,
    texte => TypeCalque.textes,
    gomme || selection || main => null,
  };
}

/// Action annulable de l'éditeur.
sealed class ActionEditeur;

/// Coup de pinceau ou génération : les tuiles avant et après.
final class ActionTerrain extends ActionEditeur {
  new(this.avant, this.apres);
  final Map<int, DonneesTuile?> avant;
  final Map<int, DonneesTuile?> apres;
}

/// Tampons, textes, calques, effets ou style modifiés.
final class ActionDessin extends ActionEditeur {
  new(this.avant, this.apres);
  final DessinCarte avant;
  final DessinCarte apres;
}

/// État et règles de l'éditeur de cartes, sans interface : outils,
/// pinceau (annuler par tuile), tampons et dispersion, textes, calques,
/// effets, génération, enregistrement différé.
class ControleurEditeur extends ChangeNotifier {
  new({
    required this.depot,
    required Carte carte,
    required this.masques,
    required this.rendu,
    math.Random? hasard,
  }) : _carte = carte,
       _dessin = carte.dessin!,
       _hasard = hasard ?? math.Random() {
    taille = math.max(24, _dessin.largeur * 0.015);
  }

  /// Ouvre la carte dessinée [carte] : lit son terrain.
  static Future<ControleurEditeur> ouvrir(
    CarteRepository depot,
    Carte carte, {
    List<PackTampons> packs = const <PackTampons>[],
  }) async {
    final DessinCarte d = carte.dessin!;
    final MasquesTerrain m = MasquesTerrain(
      largeur: d.largeur,
      hauteur: d.hauteur,
    );
    await StockageDessin.chargerTuiles(depot.absolu(carte.chemin), m);
    return ControleurEditeur(
      depot: depot,
      carte: carte,
      masques: m,
      rendu: RenduDessin(masques: m, packs: packs),
    );
  }

  final CarteRepository depot;
  final MasquesTerrain masques;
  final RenduDessin rendu;
  final math.Random _hasard;
  Carte _carte;
  DessinCarte _dessin;

  Carte get carte => _carte;
  DessinCarte get dessin => _dessin;

  // --- Réglages des outils ------------------------------------------------

  OutilEditeur outil = OutilEditeur.pinceau;
  TerrainCarte terrain = TerrainCarte.terre;

  /// Rayon du pinceau (et de la gomme), pixels de la carte.
  late double taille;
  double durete = 0.5;
  double opacite = 1;

  /// Tampon choisi (`depart/baobab-1`).
  String? asset;
  double rotationTampon = 0;
  double echelleTampon = 1;
  bool miroirTampon = false;

  /// Dispersion : tampons par longueur de tampon, variation aléatoire
  /// (0 à 1) de la taille et de l'angle, toute la catégorie ou non.
  double densite = 1;
  double variation = 0.3;
  bool memeCategorie = true;

  PoliceCarte police = PoliceCarte.carte;
  double tailleTexte = 32;

  /// Calque où vont les nouveaux éléments (sinon le premier du bon type).
  String? calqueActif;

  /// Tampon ou texte sélectionné.
  String? selection;

  void regler(VoidCallback f) {
    f();
    notifyListeners();
  }

  // --- Historique ---------------------------------------------------------

  final List<ActionEditeur> _annulables = <ActionEditeur>[];
  final List<ActionEditeur> _retablissables = <ActionEditeur>[];
  static const int _maxHistorique = 80;

  bool get peutAnnuler => _annulables.isNotEmpty;
  bool get peutRetablir => _retablissables.isNotEmpty;

  void _empiler(ActionEditeur a) {
    _annulables.add(a);
    if (_annulables.length > _maxHistorique) _annulables.removeAt(0);
    _retablissables.clear();
    _modifie();
  }

  void annuler() {
    if (_annulables.isEmpty) return;
    final ActionEditeur a = _annulables.removeLast();
    _appliquer(a, inverse: true);
    _retablissables.add(a);
    _modifie();
  }

  void retablir() {
    if (_retablissables.isEmpty) return;
    final ActionEditeur a = _retablissables.removeLast();
    _appliquer(a, inverse: false);
    _annulables.add(a);
    _modifie();
  }

  void _appliquer(ActionEditeur a, {required bool inverse}) {
    switch (a) {
      case ActionTerrain(:final Map<int, DonneesTuile?> avant, :final apres):
        (inverse ? avant : apres).forEach(
          (int i, DonneesTuile? d) => masques.remplacer(
            i,
            d == null
                ? null
                : (a: Uint8List.fromList(d.a), b: Uint8List.fromList(d.b)),
          ),
        );
      case ActionDessin(:final DessinCarte avant, :final DessinCarte apres):
        _dessin = inverse ? avant : apres;
        if (_element(selection) == null) selection = null;
    }
  }

  /// Change le dessin (annulable).
  void modifierDessin(DessinCarte nouveau) {
    if (nouveau == _dessin) return;
    final DessinCarte avant = _dessin;
    _dessin = nouveau;
    _empiler(ActionDessin(avant, nouveau));
  }

  // --- Calques ------------------------------------------------------------

  /// Calque où l'outil écrit : le calque actif s'il est du bon type, sinon
  /// le premier calque de ce type (créé au besoin).
  CalqueCarte calquePour(TypeCalque type) {
    final CalqueCarte? actif = calqueActif == null
        ? null
        : _dessin.calque(calqueActif!);
    if (actif != null && actif.type == type) return actif;
    for (final CalqueCarte c in _dessin.calques.reversed) {
      if (c.type == type) return c;
    }
    final CalqueCarte nouveau = CalqueCarte(id: _id('c'), type: type);
    modifierDessin(
      _dessin.copier(calques: <CalqueCarte>[..._dessin.calques, nouveau]),
    );
    return nouveau;
  }

  void ajouterCalque(TypeCalque type, {String nom = ''}) {
    final CalqueCarte c = CalqueCarte(id: _id('c'), type: type, nom: nom);
    modifierDessin(
      _dessin.copier(calques: <CalqueCarte>[..._dessin.calques, c]),
    );
    calqueActif = c.id;
  }

  void modifierCalque(CalqueCarte c) => modifierDessin(
    _dessin.copier(
      calques: <CalqueCarte>[
        for (final CalqueCarte x in _dessin.calques)
          if (x.id == c.id) c else x,
      ],
    ),
  );

  /// Déplace le calque de [de] à [vers] (indices de la liste, du bas vers
  /// le haut).
  void deplacerCalque(int de, int vers) {
    final List<CalqueCarte> l = <CalqueCarte>[..._dessin.calques];
    if (de < 0 || de >= l.length) return;
    final CalqueCarte c = l.removeAt(de);
    l.insert(vers.clamp(0, l.length), c);
    modifierDessin(_dessin.copier(calques: l));
  }

  /// Supprime un calque et son contenu ; le terrain et les repères
  /// restent (il en faut un).
  void supprimerCalque(String id) {
    final CalqueCarte? c = _dessin.calque(id);
    if (c == null ||
        c.type == TypeCalque.terrain ||
        c.type == TypeCalque.reperes) {
      return;
    }
    modifierDessin(
      _dessin.copier(
        calques: <CalqueCarte>[
          for (final CalqueCarte x in _dessin.calques)
            if (x.id != id) x,
        ],
        tampons: <TamponPose>[
          for (final TamponPose t in _dessin.tampons)
            if (t.calque != id) t,
        ],
        textes: <TexteCarte>[
          for (final TexteCarte t in _dessin.textes)
            if (t.calque != id) t,
        ],
      ),
    );
    if (calqueActif == id) calqueActif = null;
  }

  bool _verrouille(TypeCalque type) => calquePour(type).verrouille;

  // --- Pinceau, gomme, dispersion ------------------------------------------

  Map<int, DonneesTuile?>? _avantTrait;
  Offset? _dernier;
  DessinCarte? _dessinAvantTrait;

  /// Le geste en cours change-t-il quelque chose ?
  bool get traitEnCours => _dernier != null;

  /// Début d'un geste de l'outil courant au point [p] (pixels de la carte).
  void debutTrait(Offset p) {
    _dernier = p;
    switch (outil) {
      case OutilEditeur.pinceau:
        if (_verrouille(TypeCalque.terrain)) return;
        _avantTrait = <int, DonneesTuile?>{};
        _touche(p);
      case OutilEditeur.gomme:
        _dessinAvantTrait = _dessin;
        _avantTrait = <int, DonneesTuile?>{};
        _gommer(p);
      case OutilEditeur.dispersion:
        _dessinAvantTrait = _dessin;
        _disperser(p);
      case OutilEditeur.tampon ||
          OutilEditeur.texte ||
          OutilEditeur.selection ||
          OutilEditeur.main:
        break;
    }
    notifyListeners();
  }

  /// Suite du geste : touches régulières entre le point précédent et [p].
  void continuerTrait(Offset p) {
    final Offset? dernier = _dernier;
    if (dernier == null) return;
    final double d = (p - dernier).distance;
    final double pas = switch (outil) {
      OutilEditeur.dispersion => _pasDispersion(),
      _ => math.max(1, taille * 0.25),
    };
    if (d < pas) return;
    final int n = (d / pas).floor();
    for (int k = 1; k <= n; k++) {
      final Offset q = Offset.lerp(dernier, p, k * pas / d)!;
      switch (outil) {
        case OutilEditeur.pinceau:
          if (_avantTrait != null) _touche(q);
        case OutilEditeur.gomme:
          _gommer(q);
        case OutilEditeur.dispersion:
          _disperser(q);
        case OutilEditeur.tampon ||
            OutilEditeur.texte ||
            OutilEditeur.selection ||
            OutilEditeur.main:
          break;
      }
    }
    _dernier = Offset.lerp(dernier, p, n * pas / d);
    notifyListeners();
  }

  /// Fin du geste : une seule action à annuler.
  void finTrait() {
    final Map<int, DonneesTuile?>? avant = _avantTrait;
    final DessinCarte? dessinAvant = _dessinAvantTrait;
    _avantTrait = null;
    _dessinAvantTrait = null;
    _dernier = null;
    if (avant != null && avant.isNotEmpty) {
      _empiler(
        ActionTerrain(avant, <int, DonneesTuile?>{
          for (final int i in avant.keys) i: masques.copie(i),
        }),
      );
    }
    if (dessinAvant != null && dessinAvant != _dessin) {
      _empiler(ActionDessin(dessinAvant, _dessin));
    }
    notifyListeners();
  }

  void _touche(Offset p, {TerrainCarte? t}) => masques.peindre(
    p,
    taille,
    t ?? terrain,
    durete: durete,
    opacite: opacite,
    avant: (int i, DonneesTuile? Function() copie) =>
        _avantTrait!.putIfAbsent(i, copie),
  );

  /// Gomme : sur le terrain, rend le fond (l'eau) ; sur un calque de
  /// tampons ou de textes, retire ce qui est sous le pinceau.
  void _gommer(Offset p) {
    final CalqueCarte? actif = calqueActif == null
        ? null
        : _dessin.calque(calqueActif!);
    final TypeCalque type = actif?.type ?? TypeCalque.terrain;
    switch (type) {
      case TypeCalque.terrain:
        if (!_verrouille(TypeCalque.terrain)) {
          _touche(p, t: masques.fond);
        }
      case TypeCalque.tampons:
        if (actif!.verrouille) return;
        _dessin = _dessin.copier(
          tampons: <TamponPose>[
            for (final TamponPose t in _dessin.tampons)
              if (t.calque != actif.id || (t.position - p).distance > taille) t,
          ],
        );
      case TypeCalque.textes:
        if (actif!.verrouille) return;
        final TexteCarte? t = rendu.texteSous(
          _dessin,
          p,
          calque: actif.id,
          marge: taille,
        );
        if (t != null) {
          _dessin = _dessin.copier(
            textes: <TexteCarte>[
              for (final TexteCarte x in _dessin.textes)
                if (x.id != t.id) x,
            ],
          );
        }
      case TypeCalque.effets || TypeCalque.reperes:
        break;
    }
  }

  double _tailleAsset(String? cle) {
    final AssetTampon? a = cle == null ? null : rendu.asset(cle);
    return math.max(a?.largeur ?? 64, a?.hauteur ?? 64) * echelleTampon;
  }

  double _pasDispersion() =>
      math.max(4, _tailleAsset(asset) / math.max(0.1, densite));

  /// Pose un tampon au hasard près de [p] (dispersion).
  void _disperser(Offset p) {
    final String? choisi = _assetDisperse();
    if (choisi == null) return;
    final CalqueCarte c = calquePour(TypeCalque.tampons);
    if (c.verrouille) return;
    final double r = taille;
    final double angle = _hasard.nextDouble() * math.pi * 2;
    final double d = math.sqrt(_hasard.nextDouble()) * r;
    final double v = variation;
    _dessin = _dessin.copier(
      tampons: <TamponPose>[
        ..._dessin.tampons,
        TamponPose(
          id: _id('t'),
          calque: c.id,
          asset: choisi,
          position: p + Offset(math.cos(angle), math.sin(angle)) * d,
          rotation: rotationTampon + (_hasard.nextDouble() - 0.5) * v * 0.6,
          echelle: echelleTampon * (1 + (_hasard.nextDouble() - 0.5) * v),
          miroir: v > 0 ? _hasard.nextBool() : miroirTampon,
        ),
      ],
    );
  }

  String? _assetDisperse() {
    final String? cle = asset;
    if (cle == null) return null;
    if (!memeCategorie) return cle;
    final AssetTampon? a = rendu.asset(cle);
    if (a == null) return cle;
    final List<String> voisins = <String>[
      for (final PackTampons p in rendu.packs)
        for (final AssetTampon t in p.tampons)
          if (t.categorie == a.categorie && t.nom == a.nom) p.cle(t),
    ];
    return voisins.isEmpty ? cle : voisins[_hasard.nextInt(voisins.length)];
  }

  /// Pose le tampon choisi en [p].
  TamponPose? poserTampon(Offset p) {
    final String? cle = asset;
    if (cle == null) return null;
    final CalqueCarte c = calquePour(TypeCalque.tampons);
    if (c.verrouille) return null;
    final TamponPose t = TamponPose(
      id: _id('t'),
      calque: c.id,
      asset: cle,
      position: p,
      rotation: rotationTampon,
      echelle: echelleTampon,
      miroir: miroirTampon,
    );
    modifierDessin(
      _dessin.copier(tampons: <TamponPose>[..._dessin.tampons, t]),
    );
    selection = t.id;
    return t;
  }

  /// Pose un texte horizontal centré en [p].
  TexteCarte? poserTexte(Offset p, String texte) {
    final String propre = texte.trim();
    if (propre.isEmpty) return null;
    final CalqueCarte c = calquePour(TypeCalque.textes);
    if (c.verrouille) return null;
    final double demi = math.max(
      tailleTexte,
      propre.length * tailleTexte * (police == PoliceCarte.titre ? 0.42 : 0.3),
    );
    final TexteCarte t = TexteCarte(
      id: _id('x'),
      calque: c.id,
      texte: propre,
      points: <Offset>[p - Offset(demi, 0), p + Offset(demi, 0)],
      police: police,
      taille: tailleTexte,
    );
    modifierDessin(_dessin.copier(textes: <TexteCarte>[..._dessin.textes, t]));
    selection = t.id;
    return t;
  }

  // --- Sélection ------------------------------------------------------------

  /// Tampon ou texte d'un calque visible et non verrouillé sous [p].
  String? choisir(Offset p) {
    bool libre(String calque) {
      final CalqueCarte? c = _dessin.calque(calque);
      return c != null && c.visible && !c.verrouille;
    }

    final TexteCarte? t = rendu.texteSous(_dessin, p);
    final TamponPose? s = rendu.tamponSous(_dessin, p);
    selection = t != null && libre(t.calque)
        ? t.id
        : (s != null && libre(s.calque) ? s.id : null);
    notifyListeners();
    return selection;
  }

  Object? _element(String? id) {
    if (id == null) return null;
    for (final TamponPose t in _dessin.tampons) {
      if (t.id == id) return t;
    }
    for (final TexteCarte t in _dessin.textes) {
      if (t.id == id) return t;
    }
    return null;
  }

  TamponPose? get tamponSelectionne => switch (_element(selection)) {
    final TamponPose t => t,
    _ => null,
  };

  TexteCarte? get texteSelectionne => switch (_element(selection)) {
    final TexteCarte t => t,
    _ => null,
  };

  DessinCarte? _avantDeplacement;

  /// Déplace la sélection de [delta] pendant un glissé (une seule action
  /// à annuler, enregistrée par [finDeplacement]). [poignee] : indice du
  /// point de texte déplacé seul.
  void deplacerSelection(Offset delta, {int? poignee}) {
    _avantDeplacement ??= _dessin;
    final Object? e = _element(selection);
    switch (e) {
      case final TamponPose t:
        _dessin = _remplacerTampon(t.copier(position: t.position + delta));
      case final TexteCarte t:
        _dessin = _remplacerTexte(
          t.copier(
            points: <Offset>[
              for (int i = 0; i < t.points.length; i++)
                if (poignee == null || poignee == i)
                  t.points[i] + delta
                else
                  t.points[i],
            ],
          ),
        );
    }
    notifyListeners();
  }

  void finDeplacement() {
    final DessinCarte? avant = _avantDeplacement;
    _avantDeplacement = null;
    if (avant != null && avant != _dessin) {
      _empiler(ActionDessin(avant, _dessin));
    }
  }

  /// Point de contrôle du texte sélectionné sous [p] (rayon [marge]).
  int? poigneeSous(Offset p, double marge) {
    final TexteCarte? t = texteSelectionne;
    if (t == null) return null;
    for (int i = 0; i < t.points.length; i++) {
      if ((t.points[i] - p).distance <= marge) return i;
    }
    return null;
  }

  DessinCarte _remplacerTampon(TamponPose n) => _dessin.copier(
    tampons: <TamponPose>[
      for (final TamponPose t in _dessin.tampons)
        if (t.id == n.id) n else t,
    ],
  );

  DessinCarte _remplacerTexte(TexteCarte n) => _dessin.copier(
    textes: <TexteCarte>[
      for (final TexteCarte t in _dessin.textes)
        if (t.id == n.id) n else t,
    ],
  );

  void modifierTampon(TamponPose n) => modifierDessin(_remplacerTampon(n));
  void modifierTexte(TexteCarte n) => modifierDessin(_remplacerTexte(n));

  void supprimerSelection() {
    final String? id = selection;
    if (id == null) return;
    modifierDessin(
      _dessin.copier(
        tampons: <TamponPose>[
          for (final TamponPose t in _dessin.tampons)
            if (t.id != id) t,
        ],
        textes: <TexteCarte>[
          for (final TexteCarte t in _dessin.textes)
            if (t.id != id) t,
        ],
      ),
    );
    selection = null;
    notifyListeners();
  }

  // --- Génération -----------------------------------------------------------

  bool generationEnCours = false;

  /// Remplace le terrain par une île ou un continent (annulable).
  Future<void> generer(DepartCarte depart, {int? graine}) async {
    if (_verrouille(TypeCalque.terrain)) return;
    generationEnCours = true;
    notifyListeners();
    try {
      final MasquesGeneres g = await genererTerrain(
        largeurMasque: masques.largeurMasque,
        hauteurMasque: masques.hauteurMasque,
        depart: depart,
        style: _dessin.style,
        graine: graine ?? _hasard.nextInt(1 << 30),
      );
      final Map<int, DonneesTuile?> avant = <int, DonneesTuile?>{
        for (int i = 0; i < masques.nombreTuiles; i++) i: masques.copie(i),
      };
      masques.remplirDepuis(g.a, g.b);
      _empiler(
        ActionTerrain(avant, <int, DonneesTuile?>{
          for (int i = 0; i < masques.nombreTuiles; i++) i: masques.copie(i),
        }),
      );
    } finally {
      generationEnCours = false;
      notifyListeners();
    }
  }

  // --- Enregistrement -------------------------------------------------------

  Timer? _sauvegarde;
  bool _ecriture = false;
  bool _ferme = false;

  /// Modifications pas encore écrites sur le disque.
  bool get nonEnregistre => _sauvegarde != null || _ecriture;

  /// Appelé après l'écriture (pour rafraîchir la liste des cartes).
  VoidCallback? apresEnregistrement;

  void _modifie() {
    notifyListeners();
    if (_ferme) return;
    _sauvegarde?.cancel();
    _sauvegarde = Timer(
      const Duration(milliseconds: 1500),
      () => unawaited(enregistrer()),
    );
  }

  /// Écrit `carte.json` et les tuiles modifiées.
  Future<Result<Carte>> enregistrer({bool apercu = false}) async {
    _sauvegarde?.cancel();
    _sauvegarde = null;
    _ecriture = true;
    try {
      final Set<int> tuiles = <int>{...masques.nonEnregistrees};
      masques.nonEnregistrees.clear();
      if (tuiles.isNotEmpty) {
        await StockageDessin.enregistrerTuiles(
          depot.absolu(_carte.chemin),
          masques,
          tuiles,
        );
      }
      final Result<Carte> r = await depot.enregistrer(
        _carte.copier(dessin: _dessin),
      );
      if (r case Succes<Carte>(:final Carte valeur)) _carte = valeur;
      if (apercu) await _ecrireApercu();
      apresEnregistrement?.call();
      return r;
    } finally {
      _ecriture = false;
      if (!_ferme) notifyListeners();
    }
  }

  /// Miniature de la liste des cartes (terrain, tampons et textes).
  Future<void> _ecrireApercu() async {
    try {
      const int l = 320;
      final Uint8List px = await rendreRgba(
        rendu: rendu,
        dessin: _dessin,
        largeur: l,
      );
      final int h = (_dessin.hauteur * l / _dessin.largeur).round();
      await EcritureAtomique.ecrireOctets(
        depot.apercu(_carte),
        img.encodePng(
          img.Image.fromBytes(
            width: l,
            height: h,
            bytes: px.buffer,
            numChannels: 4,
          ),
          level: 4,
        ),
      );
    } on Object {
      // Miniature facultative : l'ancienne reste.
    }
  }

  /// Ferme l'éditeur : enregistre ce qui reste, miniature comprise.
  Future<void> fermer() async {
    await enregistrer(apercu: true);
    _ferme = true;
  }

  @override
  void dispose() {
    _ferme = true;
    _sauvegarde?.cancel();
    rendu.dispose();
    super.dispose();
  }

  int _compteur = 0;
  String _id(String prefixe) =>
      '$prefixe${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${(_compteur++).toRadixString(36)}';
}
