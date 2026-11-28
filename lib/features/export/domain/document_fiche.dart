import 'package:flutter/foundation.dart';

/// Tout ce qu'il faut pour imprimer une fiche, déjà traduit et résolu :
/// la génération du PDF ne dépend ni de l'interface ni des fichiers (elle
/// peut tourner dans un isolate).
@immutable
class DocumentFiche {
  const new({
    required this.titre,
    required this.sousTitre,
    required this.corps,
    this.champs = const <(String, String)>[],
    this.relations = const <(String, String)>[],
    this.tags = const <String>[],
    this.couverture,
    this.images = const <String, Uint8List>{},
    this.pied = '',
    this.libelleRelations = 'Relations',
    this.libelleTags = 'Tags',
  });

  final String titre;

  /// Type de la fiche (« Personnage »).
  final String sousTitre;

  /// Corps Markdown (liens `[[…]]` compris).
  final String corps;

  /// Champs remplis : (libellé, valeur en texte).
  final List<(String, String)> champs;

  /// Relations : (type traduit, fiche visée).
  final List<(String, String)> relations;
  final List<String> tags;

  /// Image de la fiche (octets), affichée sous le titre.
  final Uint8List? couverture;

  /// Images citées par le corps (`![[carte.png]]`, `![](Medias/x.png)`),
  /// par cible telle qu'écrite.
  final Map<String, Uint8List> images;

  /// Texte du pied de page (coffre, date).
  final String pied;

  final String libelleRelations;
  final String libelleTags;
}
