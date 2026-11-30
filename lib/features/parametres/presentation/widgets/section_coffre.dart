import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesSectionCoffre {
  static const Key sauvegardes = Key('coffre.sauvegardes');
  static const Key reindexer = Key('coffre.reindexer');
}

/// Paramètres : le coffre ouvert (dossier, sauvegardes, réindexation).
class SectionCoffre extends ConsumerWidget {
  const new({super.key});

  Future<void> _reindexer(BuildContext context, WidgetRef ref) async {
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (service == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context)
      ..showSnackBar(SnackBar(content: Text(l10n.espaceIndexEnCours)));
    final Result<BilanSynchronisation> r = await service.reconstruireIndex();
    if (!context.mounted) return;
    messager.hideCurrentSnackBar();
    switch (r) {
      case Succes<BilanSynchronisation>(:final BilanSynchronisation valeur):
        messager.showSnackBar(
          SnackBar(content: Text(l10n.espaceIndexReconstruit(valeur.indexees))),
        );
      case Echec<BilanSynchronisation>(:final failure):
        afficherEchec(context, failure);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final CoffreOuvert? ouvert = ref.watch(coffreOuvertControleurProvider);
    if (ouvert == null) return const SizedBox.shrink();
    return SectionParametre(
      titre: l10n.parametresCoffre(ouvert.coffre.nom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectableText(
            l10n.espaceDossier(ouvert.coffre.racine),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Espacements.m),
          Wrap(
            spacing: Espacements.s,
            runSpacing: Espacements.s,
            children: <Widget>[
              OutlinedButton.icon(
                key: ClesSectionCoffre.sauvegardes,
                onPressed: () =>
                    unawaited(context.push(RouteApp.sauvegardes.chemin)),
                icon: const Icon(Icons.history_outlined, size: 18),
                label: Text(l10n.sauvegardesTitre),
              ),
              OutlinedButton.icon(
                key: ClesSectionCoffre.reindexer,
                onPressed: () => unawaited(_reindexer(context, ref)),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l10n.espaceReconstruireIndex),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
