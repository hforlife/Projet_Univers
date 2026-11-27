import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';

/// Texte traduit à montrer à l'utilisateur pour un échec.
///
/// Le message technique de la [Failure] reste dans le journal ; on ne
/// l'affiche jamais tel quel.
String messageEchec(AppLocalizations l10n, Failure failure) =>
    switch (failure) {
      EchecValidation(champ: 'nom') => l10n.erreurDossierExiste,
      EchecValidation() => l10n.erreurValidation,
      EchecFichier(:final String chemin) => l10n.erreurFichier(chemin),
      EchecFormat() => l10n.erreurFormat,
      EchecIndex() => l10n.erreurIndex,
      EchecPreferences() => l10n.erreurPreferences,
      EchecInattendu() => l10n.erreurInattendue,
    };

/// Affiche un échec dans une barre en bas de l'écran.
void afficherEchec(BuildContext context, Failure failure) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(messageEchec(AppLocalizations.of(context), failure)),
    ),
  );
}
