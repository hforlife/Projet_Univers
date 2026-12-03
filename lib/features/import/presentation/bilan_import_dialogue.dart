import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/import/application/adoption_notes.dart';
import 'package:projet_univers/features/import/application/import_obsidian.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesImport {
  static const Key attente = Key('import.attente');
  static const Key bilan = Key('import.bilan');
}

/// Dialogue d'attente, non fermable, affiché pendant un travail.
abstract final class AttenteImport {
  static Future<T> pendant<T>(BuildContext context, Future<T> travail) async {
    final NavigatorState navigateur = Navigator.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          key: ClesImport.attente,
          content: Row(
            children: <Widget>[
              const CircularProgressIndicator(),
              const SizedBox(width: Espacements.l),
              Expanded(
                child: Text(
                  l10n.importEnCours(PorteeModeInterface.code(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    try {
      return await travail;
    } finally {
      navigateur.pop();
    }
  }
}

/// Résumé d'un import : notes, identifiants ajoutés, types déduits,
/// liens conservés, notes laissées telles quelles.
abstract final class BilanImportDialogue {
  static String _libelle(AppLocalizations l10n, String code) =>
      switch (RegistreTypes.natif().type(code)) {
        final TypeFiche t => ApparenceFiche.libelleType(l10n, t),
        null => code,
      };

  static Future<void> afficher(BuildContext context, BilanImport bilan) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BilanAdoption a = bilan.adoption;
    final List<String> types = <String>[
      for (final MapEntry<String, int> e in a.typesDeduits.entries)
        '${_libelle(l10n, e.key)} : ${e.value}',
    ];
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        key: ClesImport.bilan,
        title: Text(l10n.importBilanTitre(PorteeModeInterface.code(context))),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(l10n.importBilanNotes(a.notes, bilan.fichiers)),
              const SizedBox(height: Espacements.s),
              Text(l10n.importBilanIdentifiants(a.identifiantsAjoutes)),
              if (a.identifiantsRemplaces > 0)
                Text(l10n.importBilanDoublons(a.identifiantsRemplaces)),
              if (types.isNotEmpty)
                Text(l10n.importBilanTypes(types.join(', '))),
              const SizedBox(height: Espacements.s),
              Text(l10n.importBilanLiens(a.liens)),
              if (a.illisibles.isNotEmpty) ...<Widget>[
                const SizedBox(height: Espacements.s),
                Text(l10n.importBilanIllisibles(a.illisibles.length)),
                for (final String c in a.illisibles.take(10))
                  Text('• $c', style: Theme.of(context).textTheme.bodySmall),
              ],
              const SizedBox(height: Espacements.m),
              Text(
                l10n.importBilanOrigine(PorteeModeInterface.code(context)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionOk),
          ),
        ],
      ),
    );
  }
}
