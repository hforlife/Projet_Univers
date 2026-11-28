import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesToiles {
  static const Key nouvelle = Key('toiles.nouvelle');
  static Key carte(String chemin) => Key('toiles.carte.$chemin');
  static Key menu(String chemin) => Key('toiles.menu.$chemin');
}

/// Actions sur les toiles (création, ouverture, renommage…).
abstract final class ActionsToiles {
  static void ouvrir(BuildContext context, String chemin) => unawaited(
    context.push(
      Uri(
        path: RouteApp.toile.chemin,
        queryParameters: <String, String>{RouteApp.parametreChemin: chemin},
      ).toString(),
    ),
  );

  static Future<void> creer(BuildContext context, WidgetRef ref) async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (service == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.toilesNouvelle,
      libelle: l10n.toilesTitreChamp,
      messageVide: l10n.toilesTitreVide,
    );
    if (titre == null || !context.mounted) return;
    switch (await service.creer(titre)) {
      case Succes<String>(:final String valeur):
        if (context.mounted) ouvrir(context, valeur);
      case Echec<String>(:final failure):
        if (context.mounted) afficherEchec(context, failure);
    }
  }

  static Future<void> renommer(
    BuildContext context,
    WidgetRef ref,
    ResumeToile toile,
  ) async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (service == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.toileRenommer,
      libelle: l10n.toilesTitreChamp,
      messageVide: l10n.toilesTitreVide,
      valeurInitiale: toile.titre,
    );
    if (titre == null || !context.mounted) return;
    if (await service.renommer(toile.chemin, titre)
        case Echec<String>(:final failure) when context.mounted) {
      afficherEchec(context, failure);
    }
  }

  static Future<void> deplacer(
    BuildContext context,
    WidgetRef ref,
    ResumeToile toile,
  ) async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    final List<String> dossiers =
        ref.read(entiteServiceProvider)?.depot.listerDossiers() ??
        const <String>[];
    if (service == null) return;
    final String? dossier = await DialoguesFiche.choisirDossier(
      context,
      dossiers,
    );
    if (dossier == null || !context.mounted) return;
    if (await service.deplacer(toile.chemin, dossier)
        case Echec<String>(:final failure) when context.mounted) {
      afficherEchec(context, failure);
    }
  }

  static Future<void> supprimer(
    BuildContext context,
    WidgetRef ref,
    ResumeToile toile,
  ) async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (service == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.toileSupprimerTitre,
      message: l10n.toileSupprimerMessage(toile.titre),
      action: l10n.toileSupprimer,
    );
    if (!ok || !context.mounted) return;
    if (await service.supprimer(toile.chemin) case Echec<void>(:final failure)
        when context.mounted) {
      afficherEchec(context, failure);
    }
  }
}

/// Section « Toiles » de l'espace de travail : la liste des toiles du
/// coffre.
class ToilesVue extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<ResumeToile> toiles =
        ref.watch(toilesIndexeesProvider).value ?? const <ResumeToile>[];
    final DateFormat format = DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).add_Hm();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
        child: ListView(
          padding: const EdgeInsets.all(Espacements.l),
          children: <Widget>[
            TitreSection(
              l10n.sectionToiles,
              action: FilledButton.tonalIcon(
                key: ClesToiles.nouvelle,
                onPressed: () => ActionsToiles.creer(context, ref),
                icon: const Icon(Icons.add),
                label: Text(l10n.toilesNouvelle),
              ),
            ),
            Text(
              l10n.toilesExplication,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Espacements.m),
            if (toiles.isEmpty)
              EtatVide(
                icone: Icons.dashboard_outlined,
                titre: l10n.toilesAucune,
                detail: l10n.toilesAucuneDetail,
              )
            else
              for (final ResumeToile t in toiles)
                Padding(
                  padding: const EdgeInsets.only(bottom: Espacements.s),
                  child: CarteBordee(
                    key: ClesToiles.carte(t.chemin),
                    couleur: theme.colorScheme.secondary,
                    padding: const EdgeInsets.fromLTRB(
                      Espacements.m,
                      Espacements.s,
                      Espacements.xs,
                      Espacements.s,
                    ),
                    surTap: () => ActionsToiles.ouvrir(context, t.chemin),
                    child: Row(
                      children: <Widget>[
                        Medaillon(
                          couleur: theme.colorScheme.secondaryContainer,
                          icone: Icons.dashboard_outlined,
                          taille: 44,
                        ),
                        const SizedBox(width: Espacements.m),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(t.titre, style: theme.textTheme.titleLarge),
                              Text(
                                '${t.chemin} · '
                                '${l10n.toileCartesFiches(t.cartesFiches)} · '
                                '${format.format(t.modifieLe.toLocal())}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<VoidCallback>(
                          key: ClesToiles.menu(t.chemin),
                          onSelected: (VoidCallback a) => a(),
                          itemBuilder: (BuildContext _) =>
                              <PopupMenuEntry<VoidCallback>>[
                                PopupMenuItem<VoidCallback>(
                                  value: () => unawaited(
                                    ActionsToiles.renommer(context, ref, t),
                                  ),
                                  child: Text(l10n.toileRenommer),
                                ),
                                PopupMenuItem<VoidCallback>(
                                  value: () => unawaited(
                                    ActionsToiles.deplacer(context, ref, t),
                                  ),
                                  child: Text(l10n.toileDeplacer),
                                ),
                                PopupMenuItem<VoidCallback>(
                                  value: () => unawaited(
                                    ActionsToiles.supprimer(context, ref, t),
                                  ),
                                  child: Text(l10n.toileSupprimer),
                                ),
                              ],
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
