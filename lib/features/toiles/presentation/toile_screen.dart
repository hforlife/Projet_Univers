import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/editeur_toile_vue.dart';

/// Écran d'une toile : l'éditeur de tableau blanc, enregistré
/// automatiquement 2 s après la dernière modification.
class ToileScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, super.key});

  /// Chemin relatif du `.canvas`.
  final String chemin;

  @override
  ConsumerState<ToileScreen> createState() => _ToileScreenState();
}

class _ToileScreenState extends ConsumerState<ToileScreen> {
  EditeurToile? _editeur;
  Failure? _erreur;

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  @override
  void dispose() {
    // Les modifications en attente sont écrites par le contrôleur.
    _editeur?.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (service == null) return;
    final Result<Toile> r = await service.lire(widget.chemin);
    if (!mounted) return;
    setState(() {
      switch (r) {
        case Succes<Toile>(:final Toile valeur):
          _editeur = EditeurToile(
            toile: valeur,
            enregistrer: (Toile t) => service.enregistrer(widget.chemin, t),
          );
        case Echec<Toile>(:final Failure failure):
          _erreur = failure;
      }
    });
  }

  /// Toile modifiée hors de l'appli : relue si rien n'attend d'être
  /// enregistré ici.
  Future<void> _verifierExterne() async {
    final EditeurToile? e = _editeur;
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (e == null || service == null || e.modifiee) return;
    final Result<Toile> r = await service.lire(widget.chemin);
    if (r case Succes<Toile>(:final Toile valeur)
        when valeur.source?.texte != e.toile.source?.texte) {
      e.remplacer(valeur);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    ref.listen(changementsExternesProvider, (
      AsyncValue<LotChangements>? _,
      AsyncValue<LotChangements> lot,
    ) {
      if (lot.value?.chemins.contains(widget.chemin) ?? false) {
        unawaited(_verifierExterne());
      }
    });
    final EditeurToile? e = _editeur;
    final Failure? erreur = _erreur;
    return Scaffold(
      appBar: AppBar(
        title: Text(Toile.titreDe(widget.chemin)),
        actions: <Widget>[
          if (e != null)
            ListenableBuilder(
              listenable: e,
              builder: (BuildContext context, Widget? _) {
                final (
                  IconData icone,
                  String texte,
                ) = switch (e.etatSauvegarde) {
                  EtatSauvegardeToile.aJour => (
                    Icons.cloud_done_outlined,
                    l10n.toileEtatAJour,
                  ),
                  EtatSauvegardeToile.enAttente => (
                    Icons.edit_note,
                    l10n.toileEtatEnAttente,
                  ),
                  EtatSauvegardeToile.enCours => (
                    Icons.sync,
                    l10n.toileEtatEnCours,
                  ),
                  EtatSauvegardeToile.echec => (
                    Icons.error_outline,
                    l10n.toileEtatEchec,
                  ),
                };
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Espacements.m,
                  ),
                  child: Tooltip(
                    message: e.echec == null
                        ? texte
                        : '$texte : ${messageEchec(l10n, e.echec!)}',
                    child: Icon(icone, key: const Key('toile.etat')),
                  ),
                );
              },
            ),
        ],
      ),
      body: FondUnivers(
        intensite: 0.4,
        child: switch ((e, erreur)) {
          (null, null) => const Center(child: CircularProgressIndicator()),
          (null, final Failure f) => Center(
            child: Padding(
              padding: const EdgeInsets.all(Espacements.l),
              child: Text(messageEchec(l10n, f)),
            ),
          ),
          (final EditeurToile ed, _) => Stack(
            children: <Widget>[
              Positioned.fill(
                child: EditeurToileVue(
                  editeur: ed,
                  surOuvrirFichier: (String fichier) =>
                      unawaited(ActionsFiches.ouvrir(context, fichier)),
                ),
              ),
              Positioned(
                left: Espacements.m,
                bottom: Espacements.m,
                right: 240,
                child: IgnorePointer(
                  child: Text(
                    l10n.toileAide,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        },
      ),
    );
  }
}
