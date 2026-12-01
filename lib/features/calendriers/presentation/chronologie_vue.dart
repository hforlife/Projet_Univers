import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/data/requetes_dates.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/chronologie/presentation/frise_vue.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesChronologie {
  static const Key vue = Key('chronologie.vue');
  static Key ligne(String id, String champ) => Key('chronologie.$id.$champ');
}

/// Section « Chronologie » : la frise (par défaut) ou la liste.
class ChronologieVue extends StatefulWidget {
  const new({super.key});

  @override
  State<ChronologieVue> createState() => _ChronologieVueState();
}

class _ChronologieVueState extends State<ChronologieVue> {
  bool _liste = false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Widget bascule = SegmentedButton<bool>(
      key: ClesChronologie.vue,
      showSelectedIcon: false,
      segments: <ButtonSegment<bool>>[
        ButtonSegment<bool>(
          value: false,
          icon: const Icon(Icons.view_timeline_outlined, size: 16),
          label: Text(l10n.friseVueFrise),
        ),
        ButtonSegment<bool>(
          value: true,
          icon: const Icon(Icons.list, size: 16),
          label: Text(l10n.friseVueListe),
        ),
      ],
      selected: <bool>{_liste},
      onSelectionChanged: (Set<bool> s) => setState(() => _liste = s.single),
    );
    if (!_liste) return FriseVue(actions: <Widget>[bascule]);
    return Stack(
      children: <Widget>[
        const Positioned.fill(child: ListeChronologie()),
        Positioned(right: Espacements.s, top: Espacements.s, child: bascule),
      ],
    );
  }
}

/// Liste chronologique : toutes les dates des fiches (événements,
/// naissances, morts…), tous calendriers confondus, dans l'ordre du temps.
class ListeChronologie extends ConsumerWidget {
  const new({super.key});

  /// Texte de la date d'une ligne, dans son propre calendrier.
  static String texteDate(CatalogueCalendriers c, DateChronologie d) {
    String? lire(String cle) => switch (DateUnivers.depuisYaml(d.champs[cle])) {
      final DateUnivers x => c.formater(x),
      null => null,
    };
    if (d.champ == CatalogueCalendriers.champPeriode) {
      return FormatDate.periode(
        lire(CatalogueCalendriers.champDebut) ?? '',
        lire(CatalogueCalendriers.champFin),
      );
    }
    return lire(d.champ) ?? '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final CatalogueCalendriers calendriers = ref.watch(
      catalogueCalendriersProvider,
    );
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final List<DateChronologie> dates =
        ref.watch(chronologieProvider).value ?? const <DateChronologie>[];

    if (dates.isEmpty) {
      return EtatVide(
        icone: Icons.timeline,
        titre: l10n.chronologieVide,
        detail: l10n.chronologieVideDetail,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(
        horizontal: Espacements.l,
        vertical: Espacements.m,
      ),
      itemCount: dates.length + 1,
      itemBuilder: (BuildContext context, int i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: Espacements.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.sectionChronologie,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: Espacements.xs),
                Text(
                  l10n.chronologieAide,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }
        final DateChronologie d = dates[i - 1];
        final TypeFiche t = registre.typePourFiche(
          code: d.type,
          cheminRelatif: d.chemin,
        );
        final Color couleur = ApparenceFiche.couleur(context, t);
        final DefinitionChamp? champ = t.champ(d.champ);
        final String quoi = d.champ == CatalogueCalendriers.champPeriode
            ? ApparenceFiche.libelleType(l10n, t)
            : (champ == null
                  ? d.champ
                  : ApparenceFiche.libelleChamp(l10n, champ));
        final bool premier = i == 1;
        final bool dernier = i == dates.length;
        return IntrinsicHeight(
          key: ClesChronologie.ligne(d.entiteId, d.champ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 28,
                child: Column(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        width: 2,
                        color: premier
                            ? Colors.transparent
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: couleur,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.scaffoldBackgroundColor,
                          width: 2,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        width: 2,
                        color: dernier
                            ? Colors.transparent
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Espacements.s),
              Expanded(
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Rayons.moyen),
                    onTap: () => ActionsFiches.ouvrir(context, d.chemin),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Espacements.m,
                        vertical: Espacements.s + 2,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  texteDate(calendriers, d),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  d.titre,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            quoi,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: couleur,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
