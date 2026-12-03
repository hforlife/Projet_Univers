import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Texte traduit à montrer à l'utilisateur pour un échec.
///
/// Le message technique de la [Failure] reste dans le journal ; on ne
/// l'affiche jamais tel quel. [mode] : code du mode d'interface
/// (vocabulaire).
String messageEchec(
  AppLocalizations l10n,
  Failure failure, {
  String mode = 'simple',
}) => switch (failure) {
  EchecValidation(champ: 'nom') => l10n.erreurDossierExiste,
  EchecValidation() => l10n.erreurValidation,
  EchecFichier(:final String chemin) => l10n.erreurFichier(chemin),
  EchecFormat() => l10n.erreurFormat,
  EchecIndex() => l10n.erreurIndex(mode),
  EchecPreferences() => l10n.erreurPreferences,
  EchecInattendu() => l10n.erreurInattendue,
};

/// Affiche un échec dans une barre en bas de l'écran.
void afficherEchec(BuildContext context, Failure failure) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        messageEchec(
          AppLocalizations.of(context),
          failure,
          mode: PorteeModeInterface.code(context),
        ),
      ),
    ),
  );
}
