import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/l10n/libelles_type_entite.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/icones_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Libellés, couleurs et icônes des types et des champs de fiche.
abstract final class ApparenceFiche {
  /// Préfixe des clés du message ARB `champLibelle` (« date » est un mot
  /// réservé de la syntaxe ICU).
  static const String _prefixeChamp = 'c_';

  static String libelleType(AppLocalizations l10n, TypeFiche type) =>
      type.natif?.libelle(l10n) ?? type.libelle ?? type.code;

  /// Nom pluriel (« Personnages ») ; un type personnalisé garde son
  /// libellé.
  static String libelleTypePluriel(AppLocalizations l10n, TypeFiche type) =>
      type.natif == null
      ? libelleType(l10n, type)
      : l10n.typePluriel(type.natif!.code);

  static String libelleChamp(AppLocalizations l10n, DefinitionChamp champ) {
    final String? perso = champ.libelle;
    if (perso != null) return perso;
    final String traduit = l10n.champLibelle('$_prefixeChamp${champ.cle}');
    // Clé non traduite : on affiche la clé YAML elle-même.
    return traduit.startsWith(_prefixeChamp) ? champ.cle : traduit;
  }

  /// Libellé d'une valeur de choix ; une valeur inconnue (écrite à la
  /// main ou option personnalisée) s'affiche telle quelle.
  static String libelleOption(AppLocalizations l10n, String valeur) =>
      l10n.optionChamp(valeur);

  static String libelleTypeChamp(AppLocalizations l10n, TypeChamp t) =>
      switch (t) {
        TypeChamp.texte => l10n.typeChampTexte,
        TypeChamp.texteLong => l10n.typeChampTexteLong,
        TypeChamp.nombre => l10n.typeChampNombre,
        TypeChamp.choix => l10n.typeChampChoix,
        TypeChamp.liste => l10n.typeChampListe,
        TypeChamp.lien => l10n.typeChampLien,
        TypeChamp.listeLiens => l10n.typeChampListeLiens,
        TypeChamp.date => l10n.typeChampDate,
      };

  static Color couleur(BuildContext context, TypeFiche type) {
    final ThemeData theme = Theme.of(context);
    final TypeEntite? natif = type.natif;
    if (natif != null) return CouleursEntite.de(context).pour(natif);
    return switch (theme.brightness) {
      Brightness.dark => JetonsDesign.couleurTypePersonnaliseSombre,
      Brightness.light => JetonsDesign.couleurTypePersonnaliseClair,
    };
  }

  static IconData icone(TypeFiche type) =>
      type.natif?.icone ?? Icons.category_outlined;
}
