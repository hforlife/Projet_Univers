import 'package:flutter/material.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Carte titrée regroupant un réglage.
class SectionParametre extends StatelessWidget {
  const SectionParametre({
    required this.titre,
    required this.child,
    this.aide,
    super.key,
  });

  final String titre;
  final Widget child;
  final String? aide;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? texteAide = aide;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Espacements.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(titre, style: theme.textTheme.titleMedium),
            const SizedBox(height: Espacements.m),
            child,
            if (texteAide != null) ...<Widget>[
              const SizedBox(height: Espacements.s),
              Text(
                texteAide,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
