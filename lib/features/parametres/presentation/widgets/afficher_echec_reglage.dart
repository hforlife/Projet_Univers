import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';

/// Affiche un message si l'enregistrement d'un réglage a échoué.
///
/// L'échec a déjà été consigné dans le journal par le contrôleur ;
/// ici, on prévient l'utilisateur.
void afficherEchecReglage(BuildContext context, Result<void> resultat) {
  if (resultat case Echec<void>()) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context).parametresEchecEnregistrement,
        ),
      ),
    );
  }
}
