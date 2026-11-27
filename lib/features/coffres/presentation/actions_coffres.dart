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

  static void _apresOuverture(BuildContext context, Result<CoffreOuvert> r) {
    switch (r) {
      case Succes<CoffreOuvert>():
        context.go(RouteApp.espace.chemin);
      case Echec<CoffreOuvert>(:final failure):
        afficherEchec(context, failure);
    }
  }
}
