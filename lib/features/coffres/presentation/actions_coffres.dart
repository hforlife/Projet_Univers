import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/coffres/presentation/widgets/liste_coffres_locaux.dart';
import 'package:projet_univers/features/import/application/import_obsidian.dart';
import 'package:projet_univers/features/import/application/import_providers.dart';
import 'package:projet_univers/features/import/presentation/bilan_import_dialogue.dart';

/// Actions sur les coffres déclenchées depuis l'interface : dialogue,
/// opération, puis navigation ou message d'erreur.
abstract final class ActionsCoffres {
  /// Ouvre le coffre [racine] et va dans l'espace de travail.
  static Future<void> ouvrir(
    BuildContext context,
    WidgetRef ref,
    String racine,
  ) async {
    final Result<CoffreOuvert> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .ouvrir(racine);
    if (context.mounted) _apresOuverture(context, r);
  }

  /// Demande un coffre à ouvrir : sélecteur de dossier sur ordinateur,
  /// liste des coffres de l'appli sur Android.
  static Future<void> choisirEtOuvrir(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final Future<String?> choix = plateforme.coffresDansDossierAppli
        ? ListeCoffresLocaux.afficher(context)
        : plateforme.choisirDossier();
    final String? racine = await choix;
    if (racine == null || !context.mounted) return;
    await ouvrir(context, ref, racine);
  }

  /// Demande un ZIP, l'importe dans le dossier des coffres et l'ouvre.
  static Future<void> importerZip(BuildContext context, WidgetRef ref) async {
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String? zip = await plateforme.choisirZip();
    if (zip == null) return;
    final String parent = await plateforme.dossierCoffresParDefaut();
    final Result<CoffreOuvert> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .importerZip(zip: zip, dossierParent: parent);
    if (context.mounted) _apresOuverture(context, r);
  }

  /// Archive du coffre d'exemple livré avec l'appli.
  static const String archiveExemple = 'assets/exemples/terres-de-kalaba.zip';

  /// Installe une copie du coffre d'exemple dans le dossier des coffres
  /// et l'ouvre (une nouvelle copie à chaque fois : l'auteur peut la
  /// modifier librement).
  static Future<void> ouvrirExemple(BuildContext context, WidgetRef ref) async {
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final AssetBundle bundle = DefaultAssetBundle.of(context);
    final Directory tmp = await Directory.systemTemp.createTemp('univers');
    try {
      final ByteData octets = await bundle.load(archiveExemple);
      final File zip = File('${tmp.path}/Les Terres de Kalaba.zip');
      await zip.writeAsBytes(octets.buffer.asUint8List(), flush: true);
      final String parent = await plateforme.dossierCoffresParDefaut();
      final Result<CoffreOuvert> r = await ref
          .read(coffreOuvertControleurProvider.notifier)
          .importerZip(zip: zip.path, dossierParent: parent);
      if (context.mounted) _apresOuverture(context, r);
    } finally {
      await tmp.delete(recursive: true).catchError((_) => tmp);
    }
  }

  /// Demande un coffre Obsidian (dossier), le COPIE dans le dossier des
  /// coffres en adoptant ses notes, ouvre la copie et affiche le bilan.
  /// Le dossier d'origine n'est pas modifié.
  static Future<void> importerObsidian(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String? source = await plateforme.choisirDossier();
    if (source == null || !context.mounted) return;
    final String parent = await plateforme.dossierCoffresParDefaut();
    if (!context.mounted) return;
    final Result<BilanImport> r = await AttenteImport.pendant(
      context,
      ref.read(importeurObsidianProvider)(
        source: source,
        dossierParent: parent,
      ),
    );
    if (!context.mounted) return;
    switch (r) {
      case Echec<BilanImport>(:final failure):
        afficherEchec(context, failure);
      case Succes<BilanImport>(valeur: final BilanImport bilan):
        final Result<CoffreOuvert> ouvert = await ref
            .read(coffreOuvertControleurProvider.notifier)
            .ouvrir(bilan.racine);
        if (!context.mounted) return;
        _apresOuverture(context, ouvert);
        if (ouvert case Succes<CoffreOuvert>()) {
          await BilanImportDialogue.afficher(context, bilan);
        }
    }
  }

  static void _apresOuverture(BuildContext context, Result<CoffreOuvert> r) {
    switch (r) {
      case Succes<CoffreOuvert>():
        context.go(RouteApp.espace.chemin);
      case Echec<CoffreOuvert>(:final failure):
        afficherEchec(context, failure);
    }
  }
}
