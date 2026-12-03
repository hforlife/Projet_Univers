import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Coffres présents dans le dossier de l'appli (Android), à choisir dans
/// une feuille du bas.
class ListeCoffresLocaux extends ConsumerWidget {
  const new({required this.racines, super.key});

  final List<String> racines;

  /// Affiche la feuille et renvoie la racine choisie (`null` si annulé).
  static Future<String?> afficher(BuildContext context) async {
    final ProviderContainer conteneur = ProviderScope.containerOf(context);
    final String parent = await conteneur
        .read(plateformeCoffresProvider)
        .dossierCoffresParDefaut();
    final List<String> racines = conteneur
        .read(coffreRepositoryProvider)
        .listerCoffres(parent);
    if (!context.mounted) return null;
    return await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => ListeCoffresLocaux(racines: racines),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
            child: Text(
              l10n.accueilChoisirCoffre(PorteeModeInterface.code(context)),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: Espacements.s),
          if (racines.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Espacements.m),
              child: Text(
                l10n.accueilAucunCoffreLocal(PorteeModeInterface.code(context)),
              ),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final String racine in racines)
                    ListTile(
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: Text(p.basename(racine)),
                      onTap: () => Navigator.of(context).pop(racine),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
