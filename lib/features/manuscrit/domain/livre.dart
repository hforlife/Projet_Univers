import 'package:flutter/foundation.dart';

/// Un chapitre prêt à exporter.
@immutable
class ChapitreLivre {
  const new({required this.titre, required this.corps});

  final String titre;

  /// Corps Markdown (liens `[[…]]` compris).
  final String corps;
}

/// Textes fixes des exports, traduits par l'interface.
@immutable
class LibellesLivre {
  const new({
    this.tableDesMatieres = 'Table des matières',
    this.chapitre = 'Chapitre',
    this.par = 'par',
  });

  final String tableDesMatieres;

  /// Mot placé devant le numéro (« Chapitre 3 »).
  final String chapitre;

  /// « par » devant le nom de l'auteur, sur la page de titre.
  final String par;
}

/// Tout ce qu'il faut pour exporter le manuscrit, déjà lu et résolu : la
/// génération (EPUB, PDF, DOCX) ne dépend ni de l'interface ni des
/// fichiers et tourne dans un isolate.
@immutable
class Livre {
  const new({
    required this.titre,
    required this.chapitres,
    this.sousTitre,
    this.auteur,
    this.langue = 'fr',
    this.images = const <String, Uint8List>{},
    this.couverture,
    this.identifiant,
    this.date,
    this.libelles = const LibellesLivre(),
  });

  final String titre;
  final String? sousTitre;
  final String? auteur;

  /// Code de langue (BCP 47).
  final String langue;
  final List<ChapitreLivre> chapitres;

  /// Images citées par les chapitres, par cible telle qu'écrite.
  final Map<String, Uint8List> images;

  /// Image de couverture (PNG ou JPEG), facultative.
  final Uint8List? couverture;

  /// Identifiant stable du livre (EPUB) ; dérivé du titre sinon.
  final String? identifiant;

  /// Date de l'export (métadonnées).
  final DateTime? date;
  final LibellesLivre libelles;
}

/// Progression d'un export : 0 → 1.
typedef Progression = void Function(double fraction);
