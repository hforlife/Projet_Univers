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
  };

  Map<String, Object?> get autres => <String, Object?>{
    for (final MapEntry<String, Object?> e in brut.entries)
      if (!_clesConnues.contains(e.key)) e.key: e.value,
  };

  /// Copie avec un nouveau libellé et/ou un nouveau type de relation.
  ConnexionToile avec({String? libelle, String? relation}) => ConnexionToile(
    id: id,
    de: de,
    vers: vers,
    coteDe: coteDe,
    coteVers: coteVers,
    extremiteDe: extremiteDe,
    extremiteVers: extremiteVers,
    couleur: couleur,
    libelle: libelle ?? this.libelle,
    relation: relation ?? this.relation,
    brut: brut,
    invalides: invalides.difference(<String>{
      if (libelle != null) ClesCanvas.libelle,
      if (relation != null) ClesCanvas.relation,
    }),
  );
}
