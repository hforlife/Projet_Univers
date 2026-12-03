import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/export/application/preparation_pdf.dart';
import 'package:projet_univers/features/manuscrit/data/generateur_docx.dart';
import 'package:projet_univers/features/manuscrit/data/generateur_epub.dart';
import 'package:projet_univers/features/manuscrit/data/generateur_pdf_livre.dart';
import 'package:projet_univers/features/manuscrit/domain/journal_ecriture.dart';
import 'package:projet_univers/features/manuscrit/domain/livre.dart';

/// Formats d'export du manuscrit.
enum FormatLivre {
  epub('epub'),
  pdf('pdf'),
  docx('docx');

  new(this.extension);

  final String extension;
}

/// Export du manuscrit : préparation (lecture des images), génération
/// dans un isolate avec progression.
abstract final class ExportManuscrit {
  /// Chapitres et réglages → [Livre] (images citées lues sur le disque).
  static Livre preparer({
    required List<Chapitre> chapitres,
    required ReglagesManuscrit reglages,
    required String titreParDefaut,
    required EntiteRepository depot,
    String? cheminCouverture,
    LibellesLivre libelles = const LibellesLivre(),
    DateTime? date,
  }) {
    final Map<String, Uint8List> images = <String, Uint8List>{};
    for (final Chapitre c in chapitres) {
      final ImagesCoffre lecteur = ImagesCoffre(depot, c.chemin);
      for (final String cible in PreparationPdf.imagesCitees(c.fiche.corps)) {
        if (images.containsKey(cible)) continue;
        if (lecteur.lire(cible) case final Uint8List o) images[cible] = o;
      }
    }
    Uint8List? couverture;
    if (cheminCouverture != null) {
      final File f = File(cheminCouverture);
      if (f.existsSync() && f.lengthSync() <= ImagesCoffre.tailleMax) {
        couverture = f.readAsBytesSync();
      }
    }
    return Livre(
      titre: reglages.titre ?? titreParDefaut,
      sousTitre: reglages.sousTitre,
      auteur: reglages.auteur,
      langue: reglages.langue,
      identifiant: depot.racine,
      date: date,
      couverture: couverture,
      images: images,
      libelles: libelles,
      chapitres: <ChapitreLivre>[
        for (final Chapitre c in chapitres)
          ChapitreLivre(titre: c.titre, corps: c.fiche.corps),
      ],
    );
  }

  /// Polices du PDF (Noto Serif), lues dans les ressources de l'appli.
  static Future<PolicesLivre> polices([AssetBundle? bundle]) async {
    final AssetBundle b = bundle ?? rootBundle;
    return (
      normale: await b.load('assets/polices/NotoSerif-Regular.ttf'),
      grasse: await b.load('assets/polices/NotoSerif-Bold.ttf'),
      italique: await b.load('assets/polices/NotoSerif-Italic.ttf'),
      grasseItalique: await b.load('assets/polices/NotoSerif-BoldItalic.ttf'),
    );
  }

  /// Génère le fichier dans un isolate ; [progression] reçoit 0 → 1.
  static Future<Uint8List> generer(
    FormatLivre format,
    Livre livre, {
    PolicesLivre? polices,
    Progression? progression,
  }) {
    final PolicesLivre? p = polices;
    if (format == FormatLivre.pdf && p == null) {
      throw ArgumentError('Polices requises pour le PDF.');
    }
    return enArrierePlan<Uint8List>(
      (Progression suivre) => switch (format) {
        FormatLivre.epub => GenerateurEpub.generer(livre, progression: suivre),
        FormatLivre.docx => GenerateurDocx.generer(livre, progression: suivre),
        FormatLivre.pdf => GenerateurPdfLivre.generer(
          livre,
          p!,
          progression: suivre,
        ),
      },
      progression: progression,
    );
  }
}

/// Exécute [tache] dans un isolate ; ses progrès reviennent par un port.
///
/// [tache] ne doit capturer que des valeurs transmissibles (données,
/// pas de widgets ni de callbacks de l'interface).
Future<T> enArrierePlan<T>(
  FutureOr<T> Function(Progression suivre) tache, {
  Progression? progression,
}) async {
  final ReceivePort port = ReceivePort();
  final SendPort envoi = port.sendPort;
  final StreamSubscription<Object?> abonnement = port.listen((Object? m) {
    if (m is double) progression?.call(m);
  });
  try {
    return await Isolate.run(() => tache(envoi.send));
  } finally {
    await abonnement.cancel();
    port.close();
  }
}
