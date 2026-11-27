import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/afficher_echec_reglage.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Choix du thème (sombre, clair ou système).
class SelecteurTheme extends ConsumerWidget {
  const SelecteurTheme({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ModeTheme mode = ref.watch(
      preferencesControleurProvider.select((p) => p.modeTheme),
    );

    return SectionParametre(
      titre: l10n.parametresTheme,
      child: SegmentedButton<ModeTheme>(
        showSelectedIcon: false,
        segments: <ButtonSegment<ModeTheme>>[
          for (final ModeTheme option in ModeTheme.values)
            ButtonSegment<ModeTheme>(
              value: option,
              icon: Icon(_icone(option)),
              label: Text(_libelle(l10n, option)),
            ),
        ],
        selected: <ModeTheme>{mode},
        onSelectionChanged: (Set<ModeTheme> selection) async {
          final Result<void> resultat = await ref
              .read(preferencesControleurProvider.notifier)
              .changerModeTheme(selection.single);
          if (context.mounted) afficherEchecReglage(context, resultat);
        },
      ),
    );
  }

  String _libelle(AppLocalizations l10n, ModeTheme mode) => switch (mode) {
    ModeTheme.sombre => l10n.parametresThemeSombre,
    ModeTheme.clair => l10n.parametresThemeClair,
    ModeTheme.systeme => l10n.parametresThemeSysteme,
  };

  IconData _icone(ModeTheme mode) => switch (mode) {
    ModeTheme.sombre => Icons.dark_mode_outlined,
    ModeTheme.clair => Icons.light_mode_outlined,
    ModeTheme.systeme => Icons.brightness_auto_outlined,
  };
}
