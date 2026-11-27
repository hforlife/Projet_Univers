import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Questions guides du type de la fiche, pour aider à écrire.
///
/// Masquables : le choix est mémorisé pour toutes les fiches.
class PanneauQuestions extends ConsumerWidget {
  const new({required this.type, super.key});

  final TypeFiche type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool masquees = ref.watch(questionsMasqueesProvider);
    final List<String> cles = type.clesQuestions;
    if (cles.isEmpty) return const SizedBox.shrink();

    if (masquees) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () =>
              ref.read(questionsMasqueesProvider.notifier).basculer(),
          icon: const Icon(Icons.lightbulb_outline),
          label: Text(l10n.ficheAfficherQuestions),
        ),
      );
    }

    return Card(
      color: theme.colorScheme.secondaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Espacements.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.lightbulb_outline,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: Espacements.s),
                Expanded(
                  child: Text(
                    l10n.ficheQuestions,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.ficheMasquerQuestions,
                  icon: const Icon(Icons.visibility_off_outlined),
                  color: theme.colorScheme.onSecondaryContainer,
                  onPressed: () =>
                      ref.read(questionsMasqueesProvider.notifier).basculer(),
                ),
              ],
            ),
            for (final String cle in cles)
              Padding(
                padding: const EdgeInsets.only(top: Espacements.xs),
                child: Text(
                  '• ${l10n.questionGuide(cle)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
