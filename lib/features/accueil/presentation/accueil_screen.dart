import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/accueil/presentation/widgets/apercu_types_fiches.dart';

/// Écran d'accueil : point d'entrée vers les coffres.
///
/// Au lot 0, les actions sur les coffres sont visibles mais désactivées ;
/// elles seront branchées au lot 1.
class AccueilScreen extends StatelessWidget {
  const AccueilScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        actions: <Widget>[
          IconButton(
            tooltip: l10n.actionParametres,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(RouteApp.parametres.chemin),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Espacements.l),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.auto_stories_outlined,
                    size: 72,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: Espacements.m),
                  Text(
                    l10n.appTitre,
                    style: theme.textTheme.displaySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Espacements.s),
                  Text(
                    l10n.accueilSousTitre,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Espacements.xl),
                  Wrap(
                    spacing: Espacements.m,
                    runSpacing: Espacements.m,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      // Désactivés jusqu'au lot 1 (feature coffres).
                      FilledButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: Text(l10n.accueilCreerCoffre),
                      ),
                      OutlinedButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.folder_open_outlined),
                        label: Text(l10n.accueilOuvrirCoffre),
                      ),
                    ],
                  ),
                  const SizedBox(height: Espacements.s),
                  Text(
                    l10n.accueilBientot,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: () => context.push(RouteApp.espace.chemin),
                    child: Text(l10n.accueilApercuEspace),
                  ),
                  const SizedBox(height: Espacements.xl),
                  const ApercuTypesFiches(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
