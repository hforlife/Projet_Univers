import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/domain/langue_app.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/afficher_echec_reglage.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Choix de la langue de l'interface.
class SelecteurLangue extends ConsumerWidget {
  const SelecteurLangue({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LangueApp langue = ref.watch(
      preferencesControleurProvider.select((p) => p.langue),
    );

    return SectionParametre(
      titre: l10n.parametresLangue,
      aide: l10n.parametresLangueAvertissement,
      child: SegmentedButton<LangueApp>(
        showSelectedIcon: false,
        segments: <ButtonSegment<LangueApp>>[
          for (final LangueApp option in LangueApp.values)
            ButtonSegment<LangueApp>(
              value: option,
              label: Text(_libelle(l10n, option)),
            ),
        ],
        selected: <LangueApp>{langue},
        onSelectionChanged: (Set<LangueApp> selection) async {
          final Result<void> resultat = await ref
              .read(preferencesControleurProvider.notifier)
              .changerLangue(selection.single);
          if (context.mounted) afficherEchecReglage(context, resultat);
        },
      ),
    );
  }

  String _libelle(AppLocalizations l10n, LangueApp langue) => switch (langue) {
    LangueApp.francais => l10n.parametresLangueFrancais,
    LangueApp.anglais => l10n.parametresLangueAnglais,
    LangueApp.systeme => l10n.parametresLangueSysteme,
  };
}
