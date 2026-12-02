import 'dart:collection';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/disposition.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Une relation de l'index entre deux fiches existantes.
typedef RelationEntreFiches = ({String source, String cible, String type});

/// Comment une toile a été générée (gardé dans la toile, champ
/// `univers_generation`, pour pouvoir la rafraîchir).
@immutable
class ParametresGeneration {
  const new({
    required this.racine,
    this.profondeur = 1,
    this.types = const <String>{},
    this.disposition = TypeDisposition.radiale,
  });

  /// Id de la fiche de départ.
  final String racine;

  /// Nombre de liens suivis depuis la fiche (1 à 3).
  final int profondeur;

  /// Types de relation suivis ; vide : tous.
  final Set<String> types;
  final TypeDisposition disposition;

  Map<String, Object?> versJson() => <String, Object?>{
    'racine': racine,
    'profondeur': profondeur,
    'types': <String>[...types]..sort(),
    'disposition': disposition.code,
  };

  static ParametresGeneration? depuisJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final Object? r = json['racine'];
    if (r is! String) return null;
    final Object? p = json['profondeur'];
    final Object? t = json['types'];
    return ParametresGeneration(
      racine: r,
      profondeur: p is int ? p.clamp(1, 3) : 1,
      types: <String>{
        if (t is List<Object?>)
          for (final Object? x in t)
            if (x is String) x,
      },
      disposition:
          TypeDisposition.depuisCode(json['disposition']) ??
          TypeDisposition.radiale,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ParametresGeneration &&
      other.racine == racine &&
      other.profondeur == profondeur &&
      setEquals(other.types, types) &&
      other.disposition == disposition;

  @override
  int get hashCode =>
      Object.hash(racine, profondeur, Object.hashAllUnordered(types));
}

/// Génération d'une toile à partir des relations d'une fiche, et son
/// rafraîchissement. Fonctions pures (utilisables dans un isolate).
abstract final class GenerationToile {
  /// Paramètres de génération (premier niveau de la toile).
  static const String cle = 'univers_generation';

  /// Élément ou flèche ajouté à la main sur une toile générée : jamais
  /// touché par un rafraîchissement.
  static const String cleManuel = 'univers_manuel';

  /// Taille des cartes de fiches générées.
  static const double largeurCarte = 300;
  // Titre, type et 2 champs : voir GeometrieToile.hauteurCarteFiche.
  static const double hauteurCarte = 130;
  static const double ecart = 60;

  /// Hauteur réservée à une carte : plus grande si la fiche a une image
  /// (bandeau en haut de la carte, dont la hauteur s'ajuste ensuite au
  /// contenu sans recouvrir ses voisines).
  static double hauteurDe(DonneesCarteFiche? f) =>
      switch (f?.champs[ClesFiche.image]) {
        final String i when i.isNotEmpty => hauteurCarte + hauteurImage,
        _ => hauteurCarte,
      };

  /// Bandeau d'image d'une carte de fiche, marge comprise.
  static const double hauteurImage = 150;

  static bool estManuel(Map<String, Object?> brut) => brut[cleManuel] == true;

  static ParametresGeneration? parametres(Toile t) =>
      ParametresGeneration.depuisJson(t.brut[cle]);

  /// Fiches atteintes depuis la racine en au plus `profondeur` liens
  /// (relations dans les deux sens, filtrées par type).
  static Set<String> sousGraphe(
    ParametresGeneration p,
    List<RelationEntreFiches> relations,
  ) {
    final Map<String, Set<String>> voisins = <String, Set<String>>{};
    for (final RelationEntreFiches r in relations) {
      if (p.types.isNotEmpty && !p.types.contains(r.type)) continue;
      (voisins[r.source] ??= <String>{}).add(r.cible);
      (voisins[r.cible] ??= <String>{}).add(r.source);
    }
    final Map<String, int> dist = <String, int>{p.racine: 0};
    final Queue<String> file = Queue<String>()..add(p.racine);
    while (file.isNotEmpty) {
      final String x = file.removeFirst();
      if (dist[x]! >= p.profondeur) continue;
      for (final String y in voisins[x] ?? const <String>{}) {
        if (dist.containsKey(y)) continue;
        dist[y] = dist[x]! + 1;
        file.add(y);
      }
    }
    return dist.keys.toSet();
  }

  /// Toile générée (ou rafraîchie si [existante] est donnée).
  ///
  /// Rafraîchir :
  /// - éléments et flèches marqués `univers_manuel` : gardés tels quels ;
  /// - cartes de fiches encore concernées : gardées À LEUR PLACE (avec
  ///   leurs champs propres) ; les autres sont retirées ;
  /// - nouvelles fiches : placées selon la disposition, puis décalées si
  ///   elles touchent un élément existant ;
  /// - flèches de relation : recalculées.
  static Toile generer({
    required ParametresGeneration parametres,
    required Map<String, DonneesCarteFiche> fiches,
    required List<RelationEntreFiches> relations,
    Map<String, String> libelles = const <String, String>{},
    Toile? existante,
  }) {
    final Set<String> ids = sousGraphe(parametres, relations)
      ..removeWhere((String id) => !fiches.containsKey(id));
    final List<RelationEntreFiches> retenues = <RelationEntreFiches>[
      for (final RelationEntreFiches r in relations)
        if (ids.contains(r.source) &&
            ids.contains(r.cible) &&
            r.source != r.cible &&
            (parametres.types.isEmpty || parametres.types.contains(r.type)))
          r,
    ];
    final List<String> ordre = <String>[...ids]..sort();
    final Map<String, Offset> positions = Disposition.calculer(
      parametres.disposition,
      <NoeudDispo>[
        for (final String id in ordre)
          NoeudDispo(id, largeurCarte, hauteurDe(fiches[id])),
      ],
      <LienDispo>[
        for (final RelationEntreFiches r in retenues)
          LienDispo(r.source, r.cible, r.type),
      ],
      racine: parametres.racine,
    );

    // Ce qu'on garde de la toile existante.
    final List<ElementToile> manuels = <ElementToile>[];
    final Map<String, ElementFichier> cartesGardees =
        <String, ElementFichier>{};
    for (final ElementToile e
        in existante?.elements ?? const <ElementToile>[]) {
      if (estManuel(e.brut)) {
        manuels.add(e);
      } else if (e case ElementFichier(:final String? entiteId)
          when entiteId != null && ids.contains(entiteId)) {
        cartesGardees[entiteId] = e;
      } else if (e is ElementFichier) {
        final String? id = _idParChemin(e.fichier, fiches, ids);
        if (id != null) cartesGardees[id] = e;
      }
    }

    // Décalage : la disposition est ancrée sur la carte racine gardée.
    Offset ancrage = Offset.zero;
    final ElementFichier? racineGardee = cartesGardees[parametres.racine];
    final Offset? posRacine = positions[parametres.racine];
    if (racineGardee != null && posRacine != null) {
      ancrage =
          Offset(racineGardee.x.toDouble(), racineGardee.y.toDouble()) -
          posRacine;
    }
    final List<Rect> occupes = <Rect>[
      for (final ElementToile e in <ElementToile>[
        ...manuels.where((ElementToile x) => x is! ElementGroupe),
        ...cartesGardees.values,
      ])
        GeometrieToile.rect(e),
    ];
    final Map<String, String> carteDe = <String, String>{};
    final List<ElementToile> cartes = <ElementToile>[];
    for (final String id in ordre) {
      final ElementFichier? gardee = cartesGardees[id];
      if (gardee != null) {
        cartes.add(gardee);
        carteDe[id] = gardee.id;
        continue;
      }
      Rect r = Rect.fromLTWH(
        positions[id]!.dx + ancrage.dx,
        positions[id]!.dy + ancrage.dy,
        largeurCarte,
        hauteurDe(fiches[id]),
      );
      // Place libre (les nouvelles cartes ne recouvrent rien).
      for (
        int i = 0;
        i < 200 && occupes.any((Rect o) => o.inflate(ecart / 2).overlaps(r));
        i++
      ) {
        r = r.shift(const Offset(largeurCarte + ecart, 0));
      }
      occupes.add(r);
      final DonneesCarteFiche f = fiches[id]!;
      final ElementFichier carte = ElementFichier(
        id: GeometrieToile.nouvelId(),
        x: r.left.round(),
        y: r.top.round(),
        largeur: largeurCarte.round(),
        hauteur: hauteurDe(f).round(),
        fichier: f.chemin,
        entiteId: f.id,
      );
      cartes.add(carte);
      carteDe[id] = carte.id;
    }

    final Set<String> idsCartes = <String>{
      for (final ElementToile e in <ElementToile>[...manuels, ...cartes]) e.id,
    };
    final List<ConnexionToile> fleches = <ConnexionToile>[
      for (final RelationEntreFiches r in retenues)
        ConnexionToile(
          id: GeometrieToile.nouvelId(),
          de: carteDe[r.source]!,
          vers: carteDe[r.cible]!,
          relation: r.type,
          libelle: libelles[r.type] ?? r.type,
        ),
      // Flèches ajoutées à la main dont les deux bouts restent.
      for (final ConnexionToile c
          in existante?.connexions ?? const <ConnexionToile>[])
        if (estManuel(c.brut) &&
            idsCartes.contains(c.de) &&
            idsCartes.contains(c.vers))
          c,
    ];
    return Toile(
      elements: <ElementToile>[...manuels, ...cartes],
      connexions: fleches,
      brut: <String, Object?>{...?existante?.brut, cle: parametres.versJson()},
      source: existante?.source,
    );
  }

  static String? _idParChemin(
    String chemin,
    Map<String, DonneesCarteFiche> fiches,
    Set<String> ids,
  ) {
    final String c = chemin.toLowerCase();
    for (final String id in ids) {
      if (fiches[id]!.chemin.toLowerCase() == c) return id;
    }
    return null;
  }
}
