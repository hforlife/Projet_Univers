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
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/toiles/application/generateur_toiles.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/modeles_toile.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/presentation/generation_dialogue.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesToiles {
  static const Key nouvelle = Key('toiles.nouvelle');
  static const Key vide = Key('toiles.vide');
  static const Key generer = Key('toiles.generer');
  static Key modele(String code) => Key('toiles.modele.$code');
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

  static String libelleModele(AppLocalizations l10n, ModeleToile m) =>
      switch (m) {
        ModeleToile.alliances => l10n.modeleAlliances,
        ModeleToile.genealogie => l10n.modeleGenealogie,
        ModeleToile.troisActes => l10n.modeleTroisActes,
        ModeleToile.voyageHeros => l10n.modeleVoyageHeros,
        ModeleToile.conflitFactions => l10n.modeleConflit,
      };

  /// « Nouvelle toile » : vide, depuis un modèle, ou générée depuis une
  /// fiche.
  static Future<void> creer(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Future<void> Function()? choix =
        await showModalBottomSheet<Future<void> Function()>(
          context: context,
          showDragHandle: true,
          builder: (BuildContext feuille) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                ListTile(
                  key: ClesToiles.vide,
                  leading: const Icon(Icons.crop_square),
                  title: Text(l10n.toilesNouvelleVide),
                  onTap: () =>
                      Navigator.of(feuille).pop(() => _creerVide(context, ref)),
                ),
                ListTile(
                  key: ClesToiles.generer,
                  leading: const Icon(Icons.hub_outlined),
                  title: Text(l10n.toilesGenerer),
                  onTap: () =>
                      Navigator.of(feuille).pop(() => _generer(context, ref)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    l10n.toilesDepuisModele,
                    style: Theme.of(feuille).textTheme.titleSmall,
                  ),
                ),
                for (final ModeleToile m in ModeleToile.values)
                  ListTile(
                    key: ClesToiles.modele(m.code),
                    leading: const Icon(Icons.auto_awesome_mosaic_outlined),
                    title: Text(libelleModele(l10n, m)),
                    onTap: () =>
                        Navigator.of(feuille)
                            .pop(() => _depuisModele(context, ref, m)),
                  ),
              ],
            ),
          ),
        );
    if (choix != null && context.mounted) await choix();
  }

  static Future<void> _creerVide(BuildContext context, WidgetRef ref) async {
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
    final Result<String> r = await service.creer(titre);
    if (context.mounted) _ouvrirResultat(context, r);
  }

  static Future<void> _depuisModele(
    BuildContext context,
    WidgetRef ref,
    ModeleToile m,
  ) async {
    final GenerateurToiles? g = ref.read(generateurToilesProvider);
    if (g == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: libelleModele(l10n, m),
      libelle: l10n.toilesTitreChamp,
      messageVide: l10n.toilesTitreVide,
      valeurInitiale: libelleModele(l10n, m),
    );
    if (titre == null || !context.mounted) return;
    final Result<String> r = await g.creerDepuisModele(titre, m);
    if (context.mounted) _ouvrirResultat(context, r);
  }

  static Future<void> _generer(BuildContext context, WidgetRef ref) async {
    final GenerateurToiles? g = ref.read(generateurToilesProvider);
    if (g == null) return;
    final (String, ParametresGeneration)? choix =
        await DialogueGeneration.afficher(context);
    if (choix == null || !context.mounted) return;
    final Result<String> r = await g.creerDepuisFiche(
      choix.$1,
      choix.$2,
      libelles: libellesRelations(context, ref),
    );
    if (context.mounted) _ouvrirResultat(context, r);
  }

  /// Libellé de chaque type de relation du coffre (flèches générées).
  static Map<String, String> libellesRelations(
    BuildContext context,
    WidgetRef ref,
  ) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations c = ref.read(catalogueRelationsProvider);
    return <String, String>{
      for (final TypeRelation t in c.types)
        t.code: libelleRelation(l10n, c, t.code),
    };
  }

  static void _ouvrirResultat(BuildContext context, Result<String> r) {
    if (!context.mounted) return;
    switch (r) {
      case Succes<String>(:final String valeur):
        ouvrir(context, valeur);
      case Echec<String>(:final failure):
        afficherEchec(context, failure);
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
