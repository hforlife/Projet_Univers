import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/widgets/liste_fiches.dart';

/// Espace de travail du coffre ouvert.
///
/// Au lot 1 : présentation du coffre, export ZIP et fermeture. Les fiches
/// arrivent au lot 2.
class EspaceScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CoffreOuvert? ouvert = ref.watch(coffreOuvertControleurProvider);

    if (ouvert == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.espaceTitre)),
        body: EtatVide(
          icone: Icons.inventory_2_outlined,
          titre: l10n.espaceAucunCoffre,
          detail: l10n.espaceAucunCoffreDetail,
          action: FilledButton.tonal(
            onPressed: () => context.go(RouteApp.accueil.chemin),
            child: Text(l10n.actionRetourAccueil),
          ),
        ),
      );
    }

    final Coffre coffre = ouvert.coffre;
    return Scaffold(
      appBar: AppBar(
        title: Text(coffre.nom),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.manuscritTitre,
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => context.push(RouteApp.manuscrit.chemin),
          ),
          IconButton(
            tooltip: l10n.espaceExporter,
            icon: const Icon(Icons.archive_outlined),
            onPressed: () => _exporter(context, ref, coffre),
          ),
          IconButton(
            tooltip: l10n.espaceFermer,
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(coffreOuvertControleurProvider.notifier).fermer();
              if (context.mounted) context.go(RouteApp.accueil.chemin);
            },
          ),
          IconButton(
            tooltip: l10n.actionParametres,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(RouteApp.parametres.chemin),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ActionsFiches.creer(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.ficheNouvelle),
      ),
      body: _CorpsCoffre(coffre: coffre),
    );
  }

  Future<void> _exporter(
    BuildContext context,
    WidgetRef ref,
    Coffre coffre,
  ) async {
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String nomZip = '${p.basename(coffre.racine)}.zip';
    final String? destination = plateforme.coffresDansDossierAppli
        ? p.join(await plateforme.dossierExports(), nomZip)
        : await plateforme.choisirDestinationZip(nomSuggere: nomZip);
    if (destination == null) return;

    final Result<String> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .exporterZip(destination);
    if (!context.mounted) return;
    switch (r) {
      case Succes<String>(:final String valeur):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).espaceExporte(valeur)),
          ),
        );
      case Echec<String>(:final failure):
        afficherEchec(context, failure);
    }
  }
}

class _CorpsCoffre extends StatelessWidget {
  const new({required this.coffre});

  final Coffre coffre;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String? couverture = coffre.cheminCouverture;
    final bool afficherCouverture =
        couverture != null && File(couverture).existsSync();

    return ListView(
      padding: const EdgeInsets.all(Espacements.l),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (afficherCouverture) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Rayons.grand),
                    child: Image.file(
                      File(couverture),
                      height: 200,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: Espacements.l),
                ],
                Text(coffre.nom, style: theme.textTheme.headlineMedium),
                if (coffre.config.description.isNotEmpty) ...<Widget>[
                  const SizedBox(height: Espacements.s),
                  Text(
                    coffre.config.description,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
                const SizedBox(height: Espacements.s),
                SelectableText(
                  l10n.espaceDossier(coffre.racine),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Espacements.xl),
                const ListeFiches(),
                // Place pour le bouton flottant.
                const SizedBox(height: Espacements.xxl * 2),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
