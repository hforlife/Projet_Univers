import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_parametre.dart';

/// Taille du texte de l'interface.
class SelecteurTailleTexte extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double taille = ref.watch(tailleTexteProvider);
    return SectionParametre(
      titre: l10n.parametresTailleTexte,
      aide: l10n.parametresTailleTexteAide,
      child: SegmentedButton<double>(
        showSelectedIcon: false,
        segments: <ButtonSegment<double>>[
          for (final double v in TailleTexte.valeurs)
            ButtonSegment<double>(
              value: v,
              label: Text('${(v * 100).round()} %'),
            ),
        ],
        selected: <double>{taille},
        onSelectionChanged: (Set<double> s) =>
            unawaited(ref.read(tailleTexteProvider.notifier).changer(s.single)),
      ),
    );
  }
}
