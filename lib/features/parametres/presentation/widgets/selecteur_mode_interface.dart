import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/afficher_echec_reglage.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Choix du Mode Simple ou du Mode Avancé.
class SelecteurModeInterface extends ConsumerWidget {
  const new({super.key});

  /// Clé du sélecteur (tests).
  static const Key cle = Key('parametres.modeInterface');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ModeInterface mode = ref.watch(
      preferencesControleurProvider.select((p) => p.modeInterface),
    );

    return SectionParametre(
      titre: l10n.parametresModeInterface,
      aide: switch (mode) {
        ModeInterface.simple => l10n.parametresModeSimpleAide,
        ModeInterface.avance => l10n.parametresModeAvanceAide,
      },
      child: SegmentedButton<ModeInterface>(
        key: cle,
        showSelectedIcon: false,
        segments: <ButtonSegment<ModeInterface>>[
          for (final ModeInterface option in ModeInterface.values)
            ButtonSegment<ModeInterface>(
              value: option,
              icon: Icon(switch (option) {
                ModeInterface.simple => Icons.spa_outlined,
                ModeInterface.avance => Icons.tune,
              }),
              label: Text(switch (option) {
                ModeInterface.simple => l10n.parametresModeSimple,
                ModeInterface.avance => l10n.parametresModeAvance,
              }),
            ),
        ],
        selected: <ModeInterface>{mode},
        onSelectionChanged: (Set<ModeInterface> selection) async {
          final Result<void> resultat = await ref
              .read(preferencesControleurProvider.notifier)
              .changerModeInterface(selection.single);
          if (context.mounted) afficherEchecReglage(context, resultat);
        },
      ),
    );
  }
}
