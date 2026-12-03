import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/sauvegardes/application/sauvegardes_providers.dart';
import 'package:projet_univers/features/sauvegardes/domain/sauvegarde.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesSauvegardes {
  static const Key creer = Key('sauvegardes.creer');
  static Key restaurer(String chemin) => Key('sauvegardes.restaurer.$chemin');
}

/// Sauvegardes du coffre ouvert : liste, sauvegarde immédiate,
/// restauration.
class SauvegardesScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SauvegardesScreen> createState() => _SauvegardesScreenState();
}

class _SauvegardesScreenState extends ConsumerState<SauvegardesScreen> {
  bool _occupe = false;

  Future<void> _creer() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _occupe = true);
    final Result<Sauvegarde> r = await ref
        .read(listeSauvegardesProvider.notifier)
        .creer();
    if (!mounted) return;
    setState(() => _occupe = false);
    switch (r) {
      case Succes<Sauvegarde>():
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.sauvegardeCreee)));
      case Echec<Sauvegarde>(:final failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _restaurer(Sauvegarde s, String date) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.sauvegardeRestaurerTitre,
      message: l10n.sauvegardeRestaurerMessage(
        date,
        PorteeModeInterface.code(context),
      ),
      action: l10n.sauvegardeRestaurer,
    );
    if (!ok || !mounted) return;
    setState(() => _occupe = true);
    final Result<Sauvegarde> r = await ref
        .read(listeSauvegardesProvider.notifier)
        .restaurer(s);
    if (!mounted) return;
    setState(() => _occupe = false);
    switch (r) {
      case Succes<Sauvegarde>():
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.sauvegardeRestauree)));
        context.go(RouteApp.espace.chemin);
      case Echec<Sauvegarde>(:final failure):
        afficherEchec(context, failure);
    }
  }

  static String _taille(int octets, String locale) => octets < 1024 * 1024
      ? '${(octets / 1024).round()} Ko'
      : '${NumberFormat('0.0', locale).format(octets / (1024 * 1024))} Mo';

  static String _motif(AppLocalizations l10n, MotifSauvegarde m) => switch (m) {
    MotifSauvegarde.automatique => l10n.sauvegardeMotifAuto,
    MotifSauvegarde.manuelle => l10n.sauvegardeMotifManuelle,
    MotifSauvegarde.avantRestauration => l10n.sauvegardeMotifAvant,
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<Sauvegarde> liste = ref.watch(listeSauvegardesProvider);
    final String locale = Localizations.localeOf(context).toLanguageTag();
    final DateFormat format = DateFormat.yMMMMEEEEd(locale).add_Hms();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sauvegardesTitre),
        bottom: _occupe
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: ClesSauvegardes.creer,
        onPressed: _occupe ? null : _creer,
        icon: const Icon(Icons.save_alt_outlined),
        label: Text(l10n.sauvegardeMaintenant),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
          child: ListView(
            padding: const EdgeInsets.all(Espacements.m),
            children: <Widget>[
              Text(
                l10n.sauvegardesExplication(
                  sauvegardesConservees,
                  PorteeModeInterface.code(context),
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Espacements.m),
              if (liste.isEmpty)
                EtatVide(
                  icone: Icons.history_outlined,
                  titre: l10n.sauvegardesAucune,
                  detail: l10n.sauvegardesAucuneDetail(
                    PorteeModeInterface.code(context),
                  ),
                )
              else
                for (final Sauvegarde s in liste)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        s.motif == MotifSauvegarde.avantRestauration
                            ? Icons.restore_page_outlined
                            : Icons.inventory_2_outlined,
                      ),
                      title: Text(format.format(s.date)),
                      subtitle: Text(
                        '${_motif(l10n, s.motif)} · '
                        '${_taille(s.taille, locale)}',
                      ),
                      trailing: TextButton(
                        key: ClesSauvegardes.restaurer(s.chemin),
                        onPressed: _occupe
                            ? null
                            : () => _restaurer(s, format.format(s.date)),
                        child: Text(l10n.sauvegardeRestaurer),
                      ),
                    ),
                  ),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }
}
