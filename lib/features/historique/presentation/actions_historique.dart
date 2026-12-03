import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/historique/application/historique.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Annuler / rétablir depuis l'interface : rejoue la commande, met les
/// onglets à jour et affiche le résultat.
///
/// Tout passe par le [ProviderContainer] et le [ScaffoldMessengerState]
/// saisis à l'appel : l'action d'une barre de message fonctionne même
/// après la fermeture de l'écran qui l'a affichée (fiche supprimée).
abstract final class ActionsHistorique {
  static Future<void> annuler(BuildContext context) =>
      _rejouer(context, annulation: true);

  static Future<void> retablir(BuildContext context) =>
      _rejouer(context, annulation: false);

  /// Version « différée » : à appeler plus tard, contexte fermé ou non.
  static VoidCallback annulerPlusTard(BuildContext context) {
    final _Cible c = _Cible.de(context);
    return () => unawaited(c.rejouer(annulation: true));
  }

  static Future<void> _rejouer(
    BuildContext context, {
    required bool annulation,
  }) => _Cible.de(context).rejouer(annulation: annulation);

  /// Ajoute [commande] à l'historique.
  static void enregistrer(WidgetRef ref, Commande commande) =>
      ref.read(historiqueProvider.notifier).ajouter(commande);
}

/// Raccourci annuler / rétablir de l'espace de travail.
class IntentionHistorique extends Intent {
  const new({required this.annulation});

  static const IntentionHistorique annuler = IntentionHistorique(
    annulation: true,
  );
  static const IntentionHistorique retablir = IntentionHistorique(
    annulation: false,
  );

  final bool annulation;
}

/// Action de [IntentionHistorique], DÉSACTIVÉE quand un champ de texte a
/// le focus : la touche continue alors vers le champ (annulation de la
/// frappe), au lieu d'annuler la dernière action sur les fiches.
class ActionHistorique extends Action<IntentionHistorique> {
  new(this._surIntention);

  final void Function(IntentionHistorique) _surIntention;

  @override
  bool isEnabled(IntentionHistorique intent) => !_saisieEnCours();

  @override
  bool consumesKey(IntentionHistorique intent) => isEnabled(intent);

  @override
  Object? invoke(IntentionHistorique intent) {
    _surIntention(intent);
    return null;
  }

  static bool _saisieEnCours() {
    final BuildContext? c = FocusManager.instance.primaryFocus?.context;
    if (c == null) return false;
    return c.widget is EditableText ||
        c.findAncestorWidgetOfExactType<EditableText>() != null;
  }
}

/// Ce qu'il faut garder d'un contexte pour rejouer plus tard.
class _Cible {
  const new(this.container, this.messager, this.l10n, this.mode);

  factory de(BuildContext context) => _Cible(
    ProviderScope.containerOf(context, listen: false),
    ScaffoldMessenger.maybeOf(context),
    AppLocalizations.of(context),
    PorteeModeInterface.code(context),
  );

  final ProviderContainer container;
  final ScaffoldMessengerState? messager;
  final AppLocalizations l10n;
  final String mode;

  Future<void> rejouer({required bool annulation}) async {
    final Historique h = container.read(historiqueProvider.notifier);
    final Result<Rejeu>? r = annulation
        ? await h.annuler()
        : await h.retablir();
    final String texte;
    switch (r) {
      case null:
        texte = annulation ? l10n.historiqueRien : l10n.historiqueRienRetablir;
      case Succes<Rejeu>(valeur: (:final Commande commande, :final changement)):
        final Onglets onglets = container.read(ongletsProvider.notifier);
        if (changement.nouveau case final String nouveau) {
          onglets.remplacer(changement.ancien, nouveau);
        } else {
          onglets.fermer(changement.ancien);
        }
        final String action = commande.libelle(l10n);
        texte = annulation
            ? l10n.historiqueAnnule(action)
            : l10n.historiqueRetabli(action);
      case Echec<Rejeu>(:final Failure failure):
        texte = messageEchec(l10n, failure, mode: mode);
    }
    messager
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texte)));
  }
}
