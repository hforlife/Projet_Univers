import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/aide/application/aide_providers.dart';
import 'package:projet_univers/features/aide/presentation/aide.dart';
import 'package:projet_univers/features/aide/presentation/guide_screen.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Paramètres : ouvrir l'aide, réafficher les bulles de premier usage.
class SectionAide extends ConsumerWidget {
  const new({super.key});

  static const Key revoir = Key('parametres.revoirBulles');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SectionParametre(
      titre: l10n.aideTitre,
      child: Wrap(
        spacing: Espacements.s,
        runSpacing: Espacements.s,
        children: <Widget>[
          FilledButton.tonalIcon(
            onPressed: () => unawaited(ouvrirAide(context)),
            icon: const Icon(Icons.help_outline),
            label: Text(l10n.aideOuvrir),
          ),
          OutlinedButton.icon(
            onPressed: () => ouvrirGuide(context),
            icon: const Icon(Icons.menu_book_outlined),
            label: Text(l10n.guideOuvrir),
          ),
          OutlinedButton.icon(
            key: revoir,
            onPressed: () async {
              await ref.read(bullesVuesProvider.notifier).reinitialiser();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(l10n.aideBullesRevues)));
            },
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(l10n.aideRevoirBulles),
          ),
        ],
      ),
    );
  }
}
