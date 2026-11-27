import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/domain/coffre_recent.dart';
import 'package:projet_univers/features/coffres/presentation/actions_coffres.dart';

/// Liste des coffres récents de l'écran d'accueil.
class SectionCoffresRecents extends ConsumerWidget {
  const SectionCoffresRecents({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<CoffreRecent> recents = ref.watch(coffresRecentsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.accueilCoffresRecents, style: theme.textTheme.titleMedium),
        const SizedBox(height: Espacements.s),
        if (recents.isEmpty)
          Text(
            l10n.accueilAucunRecent,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                for (final CoffreRecent recent in recents)
                  _TuileCoffreRecent(
                    key: ValueKey<String>(recent.racine),
                    recent: recent,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TuileCoffreRecent extends ConsumerWidget {
  const _TuileCoffreRecent({required this.recent, super.key});

  final CoffreRecent recent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    // Vérification synchrone : un simple stat, négligeable pour 10 entrées.
    final bool existe = Directory(recent.racine).existsSync();

    return ListTile(
      enabled: existe,
      leading: Icon(
        existe ? Icons.inventory_2_outlined : Icons.folder_off_outlined,
      ),
      title: Text(recent.nom),
      subtitle: Text(
        existe ? recent.racine : l10n.accueilCoffreIntrouvable,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: existe ? null : TextStyle(color: theme.colorScheme.error),
      ),
      onTap: () => ActionsCoffres.ouvrir(context, ref, recent.racine),
      trailing: IconButton(
        tooltip: l10n.accueilRetirerRecent,
        icon: const Icon(Icons.close),
        onPressed: () =>
            ref.read(coffresRecentsProvider.notifier).oublier(recent.racine),
      ),
    );
  }
}
