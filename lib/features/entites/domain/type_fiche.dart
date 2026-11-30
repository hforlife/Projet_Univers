import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';

/// Un type de fiche utilisable dans un coffre : natif ([natif] non nul)
/// ou personnalisé (défini dans `config.json`).
@immutable
class TypeFiche {
  const new({
    required this.code,
    required this.dossier,
    required this.champs,
    this.natif,
    this.libelle,
    this.nombreQuestions = 0,
  });

  /// Valeur du champ `type:` du front-matter.
  final String code;

  /// Dossier où ranger les nouvelles fiches de ce type.
  final String dossier;

  /// Champs du formulaire, dans l'ordre d'affichage (natifs puis
  /// personnalisés).
  final List<DefinitionChamp> champs;

  /// Type natif correspondant ; `null` pour un type personnalisé.
  final TypeEntite? natif;

  /// Libellé d'un type personnalisé ; `null` pour un type natif (le
  /// libellé vient alors des ARB).
  final String? libelle;

  /// Nombre de questions guides (ARB `questionGuide`, clés
  /// `<code>_1` … `<code>_N`). Zéro pour un type personnalisé.
  final int nombreQuestions;

  bool get estPersonnalise => natif == null;

  /// Les deux champs montrés sur une carte de fiche (toile) : choisis
  /// pour chaque type natif, les deux premiers pour un type personnalisé.
  List<DefinitionChamp> get champsCles {
    final List<String> cles = switch (natif) {
      TypeEntite.personnage => const <String>['statut', 'affiliation'],
      TypeEntite.lieu => const <String>['categorie', 'situe_dans'],
      TypeEntite.faction => const <String>['categorie', 'chef'],
      TypeEntite.evenement => const <String>['date', 'lieu'],
      TypeEntite.pouvoir => const <String>['rarete', 'source'],
      TypeEntite.objet => const <String>['categorie', 'proprietaire'],
      TypeEntite.espece => const <String>['habitat', 'esperance_vie'],
      TypeEntite.note => const <String>['resume'],
      null => <String>[for (final DefinitionChamp c in champs.take(2)) c.cle],
    };
    return <DefinitionChamp>[
      for (final String c in cles)
        if (champ(c) case final DefinitionChamp d) d,
    ];
  }

  /// Clés des questions guides de ce type.
  List<String> get clesQuestions => <String>[
    for (int i = 1; i <= nombreQuestions; i++) '${code}_$i',
  ];

  DefinitionChamp? champ(String cle) {
    for (final DefinitionChamp c in champs) {
      if (c.cle == cle) return c;
    }
    return null;
  }

  TypeFiche avecChamps(List<DefinitionChamp> nouveaux) => TypeFiche(
    code: code,
    dossier: dossier,
    champs: nouveaux,
    natif: natif,
    libelle: libelle,
    nombreQuestions: nombreQuestions,
  );

  @override
  bool operator ==(Object other) =>
      other is TypeFiche &&
      other.code == code &&
      other.dossier == dossier &&
      other.natif == natif &&
      other.libelle == libelle &&
      listEquals(other.champs, champs);

  @override
  int get hashCode =>
      Object.hash(code, dossier, natif, libelle, Object.hashAll(champs));
}
