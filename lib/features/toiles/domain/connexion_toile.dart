import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';

/// Flèche entre deux éléments d'une toile.
///
/// Comme [ElementToile], la connexion garde son objet JSON d'origine
/// ([brut]) : les champs inconnus sont réécrits tels quels.
@immutable
class ConnexionToile {
  const new({
    required this.id,
    required this.de,
    required this.vers,
    this.coteDe,
    this.coteVers,
    this.extremiteDe,
    this.extremiteVers,
    this.couleur,
    this.libelle,
    this.relation,
    this.trace,
    this.brut = const <String, Object?>{},
    this.invalides = const <String>{},
  });

  final String id;

  /// Élément de départ (`fromNode`).
  final String de;

  /// Élément d'arrivée (`toNode`).
  final String vers;
  final CoteToile? coteDe;
  final CoteToile? coteVers;

  /// Extrémité au départ (par défaut : aucune).
  final ExtremiteToile? extremiteDe;

  /// Extrémité à l'arrivée (par défaut : flèche).
  final ExtremiteToile? extremiteVers;
  final CouleurToile? couleur;
  final String? libelle;

  /// Code du type de relation représenté (`univers_relation`).
  final String? relation;

  /// Tracé ; `null` : courbe (par défaut, comme Obsidian).
  final TraceFleche? trace;

  final Map<String, Object?> brut;
  final Set<String> invalides;

  static const Set<String> _clesConnues = <String>{
    ClesCanvas.id,
    ClesCanvas.de,
    ClesCanvas.vers,
    ClesCanvas.coteDe,
    ClesCanvas.coteVers,
    ClesCanvas.extremiteDe,
    ClesCanvas.extremiteVers,
    ClesCanvas.couleur,
    ClesCanvas.libelle,
    ClesCanvas.relation,
    ClesCanvas.trace,
  };

  Map<String, Object?> get autres => <String, Object?>{
    for (final MapEntry<String, Object?> e in brut.entries)
      if (!_clesConnues.contains(e.key)) e.key: e.value,
  };

  /// Copie modifiée. Pour EFFACER une valeur facultative, passer
  /// [effacer] avec les clés JSON concernées (`label`, `color`…).
  ConnexionToile avec({
    String? libelle,
    String? relation,
    CouleurToile? couleur,
    ExtremiteToile? extremiteDe,
    ExtremiteToile? extremiteVers,
    TraceFleche? trace,
    Set<String> effacer = const <String>{},
  }) {
    T? v<T>(T? nouveau, T? actuel, String cle) =>
        effacer.contains(cle) ? null : (nouveau ?? actuel);
    return ConnexionToile(
      id: id,
      de: de,
      vers: vers,
      coteDe: coteDe,
      coteVers: coteVers,
      extremiteDe: v(extremiteDe, this.extremiteDe, ClesCanvas.extremiteDe),
      extremiteVers: v(
        extremiteVers,
        this.extremiteVers,
        ClesCanvas.extremiteVers,
      ),
      couleur: v(couleur, this.couleur, ClesCanvas.couleur),
      libelle: v(libelle, this.libelle, ClesCanvas.libelle),
      relation: v(relation, this.relation, ClesCanvas.relation),
      trace: v(trace, this.trace, ClesCanvas.trace),
      brut: brut,
      invalides: invalides.difference(<String>{
        ...effacer,
        if (libelle != null) ClesCanvas.libelle,
        if (relation != null) ClesCanvas.relation,
        if (couleur != null) ClesCanvas.couleur,
        if (extremiteDe != null) ClesCanvas.extremiteDe,
        if (extremiteVers != null) ClesCanvas.extremiteVers,
        if (trace != null) ClesCanvas.trace,
      }),
    );
  }
}
