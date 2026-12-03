import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/domain/coffre_recent.dart';
import 'package:projet_univers/features/coffres/presentation/actions_coffres.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Liste des coffres récents de l'écran d'accueil.
class SectionCoffresRecents extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<CoffreRecent> recents = ref.watch(coffresRecentsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TitreSection(
          l10n.accueilCoffresRecents(PorteeModeInterface.code(context)),
        ),
        const SizedBox(height: Espacements.s),
        if (recents.isEmpty)
          Text(
            l10n.accueilAucunRecent(PorteeModeInterface.code(context)),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final int colonnes = (c.maxWidth / 340).floor().clamp(1, 3);
              final double largeur =
                  (c.maxWidth - (colonnes - 1) * Espacements.m) / colonnes;
              return Wrap(
                spacing: Espacements.m,
                runSpacing: Espacements.m,
                children: <Widget>[
                  for (final CoffreRecent recent in recents)
                    SizedBox(
                      width: largeur,
                      child: _CarteCoffreRecent(
                        key: ValueKey<String>(recent.racine),
                        recent: recent,
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Couleur stable tirée du nom d'un coffre (blason).
Color couleurBlason(String nom) {
  const List<Color> teintes = <Color>[
    Color(0xFF7D1E2C),
    Color(0xFF452C7E),
    Color(0xFF1E5B4A),
    Color(0xFF6B4A12),
    Color(0xFF1F4B7A),
    Color(0xFF6A2050),
  ];
  return teintes[nom.codeUnits.fold<int>(0, (int a, int b) => a + b) %
      teintes.length];
}

class _CarteCoffreRecent extends ConsumerWidget {
  const new({required this.recent, super.key});

  final CoffreRecent recent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    // Vérification synchrone : un simple stat, négligeable pour 10 entrées.
    final bool existe = Directory(recent.racine).existsSync();
    final String nom = recent.nom.replaceFirst(RegExp('^Démo - '), '');

    return CarteBordee(
      couleur: existe ? couleurBlason(recent.nom) : theme.colorScheme.error,
      padding: const EdgeInsets.fromLTRB(
        Espacements.m,
        Espacements.m,
        Espacements.xs,
        Espacements.m,
      ),
      surTap: existe
          ? () => ActionsCoffres.ouvrir(context, ref, recent.racine)
          : null,
      child: Row(
        children: <Widget>[
          Medaillon(
            couleur: existe
                ? couleurBlason(recent.nom)
                : theme.colorScheme.outline,
            texte: nom,
            icone: existe ? null : Icons.folder_off_outlined,
            taille: 52,
          ),
          const SizedBox(width: Espacements.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  recent.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  existe ? recent.racine : l10n.accueilCoffreIntrouvable,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: existe
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.error,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.accueilRetirerRecent,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => ref
                .read(coffresRecentsProvider.notifier)
                .oublier(recent.racine),
          ),
        ],
      ),
    );
  }
}
