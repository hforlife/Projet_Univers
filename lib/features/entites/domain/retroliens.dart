import 'package:flutter/foundation.dart';

/// Une fiche qui cite la fiche courante par des `[[liens]]`.
@immutable
class Retrolien {
  const new({
    required this.sourceId,
    required this.titre,
    required this.chemin,
    required this.nombre,
  });

  final String sourceId;
  final String titre;
  final String chemin;

  /// Nombre de liens de cette fiche vers la fiche courante.
  final int nombre;

  @override
  bool operator ==(Object other) =>
      other is Retrolien &&
      other.sourceId == sourceId &&
      other.titre == titre &&
      other.chemin == chemin &&
      other.nombre == nombre;

  @override
  int get hashCode => Object.hash(sourceId, titre, chemin, nombre);
}

/// Une relation déclarée par une autre fiche vers la fiche courante.
@immutable
class RelationEntrante {
  const new({
    required this.sourceId,
    required this.titre,
    required this.chemin,
    required this.type,
    this.libelle,
  });

  final String sourceId;
  final String titre;
  final String chemin;

  /// Code de la relation, vue depuis la SOURCE (`parent_de`) : l'écran
  /// affiche son inverse (`enfant_de`).
  final String type;
  final String? libelle;

  @override
  bool operator ==(Object other) =>
      other is RelationEntrante &&
      other.sourceId == sourceId &&
      other.type == type &&
      other.libelle == libelle &&
      other.titre == titre &&
      other.chemin == chemin;

  @override
  int get hashCode => Object.hash(sourceId, type, libelle, titre, chemin);
}

/// Nom sous lequel une fiche peut être visée (titre ou alias), pour
/// l'autocomplétion des liens.
@immutable
class NomFiche {
  const new({
    required this.nom,
    required this.titre,
    required this.chemin,
    this.estAlias = false,
  });

  /// Texte à insérer dans le lien.
  final String nom;
  final String titre;
  final String chemin;
  final bool estAlias;

  @override
  bool operator ==(Object other) =>
      other is NomFiche &&
      other.nom == nom &&
      other.titre == titre &&
      other.chemin == chemin &&
      other.estAlias == estAlias;

  @override
  int get hashCode => Object.hash(nom, titre, chemin, estAlias);
}
