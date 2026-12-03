import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/manuscrit/domain/statut_chapitre.dart';

/// Libellé d'un statut de chapitre.
String libelleStatut(AppLocalizations l10n, StatutChapitre s) => switch (s) {
  StatutChapitre.idee => l10n.statutChapitreIdee,
  StatutChapitre.brouillon => l10n.statutChapitreBrouillon,
  StatutChapitre.relu => l10n.statutChapitreRelu,
  StatutChapitre.termine => l10n.statutChapitreTermine,
};

/// Couleur d'un statut (lisible sur fond clair comme sombre).
Color couleurStatut(StatutChapitre s) => switch (s) {
  StatutChapitre.idee => const Color(0xFF8E7CC3),
  StatutChapitre.brouillon => const Color(0xFFD4A23A),
  StatutChapitre.relu => const Color(0xFF4A90C2),
  StatutChapitre.termine => const Color(0xFF4E9A5B),
};

IconData iconeStatut(StatutChapitre s) => switch (s) {
  StatutChapitre.idee => Icons.lightbulb_outline,
  StatutChapitre.brouillon => Icons.edit_note,
  StatutChapitre.relu => Icons.spellcheck,
  StatutChapitre.termine => Icons.check_circle_outline,
};

/// Clés des tests.
abstract final class ClesManuscrit {
  static const Key vueListe = Key('manuscrit.vue.liste');
  static const Key vueTableau = Key('manuscrit.vue.tableau');
  static const Key lire = Key('manuscrit.lire');
  static const Key exporter = Key('manuscrit.exporter');
  static const Key reglages = Key('manuscrit.reglages');
  static const Key bandeau = Key('manuscrit.bandeau');
  static Key carte(String chemin) => Key('manuscrit.carte.$chemin');
  static Key statut(String chemin) => Key('manuscrit.statut.$chemin');
  static Key menu(String chemin) => Key('manuscrit.menu.$chemin');
  static Key choixStatut(StatutChapitre s) => Key('manuscrit.statut.${s.name}');
  static Key format(String extension) => Key('manuscrit.format.$extension');
  static const Key champObjectif = Key('manuscrit.objectif');
  static const Key champObjectifJour = Key('manuscrit.objectifJour');
  static const Key champObjectifTome = Key('manuscrit.objectifTome');
  static const Key champTitreLivre = Key('manuscrit.titreLivre');
  static const Key champAuteur = Key('manuscrit.auteur');
  static const Key enregistrer = Key('manuscrit.enregistrer');
}

/// Pastille du statut d'un chapitre ; [surChoix] : un appui ouvre le
/// choix du statut.
class PastilleStatut extends StatelessWidget {
  const new({required this.statut, this.surChoix, this.cle, super.key});

  final StatutChapitre statut;
  final ValueChanged<StatutChapitre>? surChoix;

  /// Clé du bouton (tests).
  final Key? cle;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Color c = couleurStatut(statut);
    final Widget pastille = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(Rayons.tresGrand),
        border: Border.all(color: c.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(iconeStatut(statut), size: 14, color: c),
          const SizedBox(width: 4),
          Text(
            libelleStatut(l10n, statut),
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
    final ValueChanged<StatutChapitre>? choix = surChoix;
    if (choix == null) return pastille;
    return PopupMenuButton<StatutChapitre>(
      key: cle,
      tooltip: l10n.manuscritStatut,
      onSelected: choix,
      itemBuilder: (BuildContext context) => <PopupMenuEntry<StatutChapitre>>[
        for (final StatutChapitre s in StatutChapitre.values)
          CheckedPopupMenuItem<StatutChapitre>(
            key: ClesManuscrit.choixStatut(s),
            value: s,
            checked: s == statut,
            child: Text(libelleStatut(l10n, s)),
          ),
      ],
      child: pastille,
    );
  }
}

/// Mots d'un chapitre, avec une barre si un objectif est fixé.
class MotsChapitre extends StatelessWidget {
  const new({required this.mots, this.objectif, super.key});

  final int mots;
  final int? objectif;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final int? o = objectif;
    if (o == null) {
      return Text(l10n.compteurMots(mots), style: theme.textTheme.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.manuscritMotsObjectif(mots, o),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 3),
        SizedBox(
          width: 140,
          child: LinearProgressIndicator(
            value: (mots / o).clamp(0, 1),
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            color: mots >= o ? couleurStatut(StatutChapitre.termine) : null,
          ),
        ),
      ],
    );
  }
}
