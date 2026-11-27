import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';

/// Espace de travail d'un coffre. Vide au lot 0.
class EspaceScreen extends StatelessWidget {
  const EspaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.espaceTitre)),
      body: EtatVide(
        icone: Icons.inventory_2_outlined,
        titre: l10n.espaceAucunCoffre,
        detail: l10n.espaceAucunCoffreDetail,
        action: FilledButton.tonal(
          onPressed: () => context.go(RouteApp.accueil.chemin),
          child: Text(l10n.actionRetourAccueil),
        ),
      ),
    );
  }
}
