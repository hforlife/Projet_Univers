import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';

/// Écran affiché pour une route inconnue.
class PageIntrouvable extends StatelessWidget {
  const PageIntrouvable({required this.chemin, super.key});

  /// Chemin demandé, affiché pour aider au diagnostic.
  final String chemin;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.erreurPageIntrouvable)),
      body: EtatVide(
        icone: Icons.explore_off_outlined,
        titre: l10n.erreurPageIntrouvable,
        detail: chemin,
        action: FilledButton(
          onPressed: () => context.go(RouteApp.accueil.chemin),
          child: Text(l10n.actionRetourAccueil),
        ),
      ),
    );
  }
}
