import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';

/// Libellé traduit d'un type de fiche.
extension LibelleTypeEntite on TypeEntite {
  String libelle(AppLocalizations l10n) => switch (this) {
    TypeEntite.personnage => l10n.typePersonnage,
    TypeEntite.lieu => l10n.typeLieu,
    TypeEntite.faction => l10n.typeFaction,
    TypeEntite.evenement => l10n.typeEvenement,
    TypeEntite.pouvoir => l10n.typePouvoir,
    TypeEntite.objet => l10n.typeObjet,
    TypeEntite.espece => l10n.typeEspece,
    TypeEntite.note => l10n.typeNote,
  };
}
