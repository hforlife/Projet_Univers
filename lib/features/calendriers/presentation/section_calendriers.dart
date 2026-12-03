import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/presentation/editeur_calendrier.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesCalendriers {
  static const Key ajouter = Key('calendriers.ajouter');
  static Key calendrier(String code) => Key('calendriers.$code');
  static Key modifier(String code) => Key('calendriers.$code.modifier');
  static Key supprimer(String code) => Key('calendriers.$code.supprimer');
}

/// Paramètres : les calendriers du coffre ouvert.
class SectionCalendriers extends ConsumerWidget {
  const new({super.key});

  Future<void> _enregistrer(
    BuildContext context,
    WidgetRef ref,
    List<Calendrier> liste,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context);
    final Result<Object?> r = await enregistrerCalendriers(ref, liste);
    if (!context.mounted) return;
    switch (r) {
      case Succes<Object?>():
        messager.showSnackBar(
          SnackBar(content: Text(l10n.calendriersEnregistres)),
        );
      case Echec<Object?>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _editer(
    BuildContext context,
    WidgetRef ref, {
    Calendrier? initial,
  }) async {
    final List<Calendrier> actuels = ref
        .read(catalogueCalendriersProvider)
        .personnalises;
    final Calendrier? c = await EditeurCalendrier.afficher(
      context,
      initial: initial,
      codesPris: <String>{
        for (final Calendrier x in actuels)
          if (x.code != initial?.code) x.code,
      },
    );
    if (c == null || !context.mounted) return;
    await _enregistrer(context, ref, <Calendrier>[
      for (final Calendrier x in actuels)
        if (x.code == initial?.code) c else x,
      if (initial == null) c,
    ]);
  }

  Future<void> _supprimer(
    BuildContext context,
    WidgetRef ref,
    Calendrier c,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        content: Text(l10n.calendriersSupprimerConfirmer(c.nom)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: Text(MaterialLocalizations.of(d).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: Text(l10n.calendriersSupprimer),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _enregistrer(context, ref, <Calendrier>[
      for (final Calendrier x
          in ref.read(catalogueCalendriersProvider).personnalises)
        if (x.code != c.code) x,
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool ouvert = ref.watch(
      coffreOuvertControleurProvider.select((o) => o != null),
    );
    final CatalogueCalendriers catalogue = ref.watch(
      catalogueCalendriersProvider,
    );
    return SectionParametre(
      titre: l10n.calendriersTitre,
      aide: ouvert
          ? l10n.calendriersAide
          : l10n.calendriersAucunCoffre(PorteeModeInterface.code(context)),
      child: !ouvert
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final Calendrier c in catalogue.calendriers)
                  ListTile(
                    key: ClesCalendriers.calendrier(c.code),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.calendar_month_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(c.nom),
                    subtitle: Text(
                      [
                        l10n.calendriersResume(
                          c.mois.length,
                          c.joursParAn,
                          c.eres.length,
                        ),
                        EditeurCalendrier.aujourdhuiDans(c),
                      ].join(' · '),
                    ),
                    trailing: c == Calendrier.gregorien
                        ? Chip(label: Text(l10n.calendriersParDefaut))
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                key: ClesCalendriers.modifier(c.code),
                                tooltip: l10n.calendriersModifier,
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => unawaited(
                                  _editer(context, ref, initial: c),
                                ),
                              ),
                              IconButton(
                                key: ClesCalendriers.supprimer(c.code),
                                tooltip: l10n.calendriersSupprimer,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () =>
                                    unawaited(_supprimer(context, ref, c)),
                              ),
                            ],
                          ),
                  ),
                const SizedBox(height: Espacements.s),
                OutlinedButton.icon(
                  key: ClesCalendriers.ajouter,
                  onPressed: () => unawaited(_editer(context, ref)),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.calendriersAjouter),
                ),
              ],
            ),
    );
  }
}
