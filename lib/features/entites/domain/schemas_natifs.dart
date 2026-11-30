import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Schéma déclaratif des huit types natifs.
///
/// Les clés des champs et les valeurs des options font partie du format
/// de fichier (elles sont écrites dans le front-matter) : ne jamais les
/// renommer sans migration. Les libellés sont dans les ARB
/// (`champLibelle`, `optionChamp`).
abstract final class SchemasNatifs {
  /// Questions guides par type (ARB `questionGuide`).
  static const int questionsParType = 5;

  static TypeFiche pour(TypeEntite type) => TypeFiche(
    code: type.code,
    dossier: type.dossier,
    natif: type,
    champs: champsDe(type),
    nombreQuestions: questionsParType,
  );

  static List<TypeFiche> get tous => <TypeFiche>[
    for (final TypeEntite t in TypeEntite.values) pour(t),
  ];

  static List<DefinitionChamp> champsDe(TypeEntite type) => switch (type) {
    TypeEntite.personnage => const <DefinitionChamp>[
      DefinitionChamp(
        cle: 'statut',
        type: TypeChamp.choix,
        options: <String>['vivant', 'mort', 'inconnu'],
      ),
      DefinitionChamp(cle: 'age', type: TypeChamp.texte),
      DefinitionChamp(cle: 'naissance', type: TypeChamp.date),
      DefinitionChamp(cle: 'mort', type: TypeChamp.date),
      DefinitionChamp(cle: 'origine', type: TypeChamp.lien),
      DefinitionChamp(cle: 'affiliation', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'pouvoirs', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'apparence', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'personnalite', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'objectif', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'peur', type: TypeChamp.texteLong),
    ],
    TypeEntite.lieu => const <DefinitionChamp>[
      DefinitionChamp(
        cle: 'categorie',
        type: TypeChamp.choix,
        options: <String>[
          'royaume',
          'region',
          'ville',
          'village',
          'batiment',
          'nature',
          'autre',
        ],
      ),
      DefinitionChamp(cle: 'situe_dans', type: TypeChamp.lien),
      DefinitionChamp(cle: 'climat', type: TypeChamp.texte),
      DefinitionChamp(cle: 'population', type: TypeChamp.texte),
      DefinitionChamp(cle: 'gouvernance', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'description', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'histoire', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'dangers', type: TypeChamp.texteLong),
    ],
    TypeEntite.faction => const <DefinitionChamp>[
      DefinitionChamp(
        cle: 'categorie',
        type: TypeChamp.choix,
        options: <String>[
          'royaume',
          'clan',
          'guilde',
          'culte',
          'armee',
          'organisation',
          'autre',
        ],
      ),
      DefinitionChamp(cle: 'chef', type: TypeChamp.lien),
      DefinitionChamp(cle: 'siege', type: TypeChamp.lien),
      DefinitionChamp(cle: 'membres', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'allies', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'rivaux', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'objectifs', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'valeurs', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'ressources', type: TypeChamp.texteLong),
    ],
    TypeEntite.evenement => const <DefinitionChamp>[
      DefinitionChamp(cle: 'date_debut', type: TypeChamp.date),
      DefinitionChamp(cle: 'date_fin', type: TypeChamp.date),
      DefinitionChamp(cle: 'date', type: TypeChamp.texte),
      DefinitionChamp(cle: 'epoque', type: TypeChamp.texte),
      DefinitionChamp(
        cle: 'importance',
        type: TypeChamp.choix,
        options: <String>['mineure', 'majeure', 'cruciale'],
      ),
      DefinitionChamp(cle: 'lieu', type: TypeChamp.lien),
      DefinitionChamp(cle: 'participants', type: TypeChamp.listeLiens),
      // Couloirs de la chronologie (personnages, factions, lieux…).
      DefinitionChamp(cle: 'couloirs', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'causes', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'deroulement', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'consequences', type: TypeChamp.texteLong),
    ],
    TypeEntite.pouvoir => const <DefinitionChamp>[
      DefinitionChamp(
        cle: 'rarete',
        type: TypeChamp.choix,
        options: <String>['commune', 'rare', 'unique'],
      ),
      DefinitionChamp(cle: 'source', type: TypeChamp.texte),
      DefinitionChamp(cle: 'utilisateurs', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'fonctionnement', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'limites', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'cout', type: TypeChamp.texteLong),
    ],
    TypeEntite.objet => const <DefinitionChamp>[
      DefinitionChamp(
        cle: 'categorie',
        type: TypeChamp.choix,
        options: <String>[
          'arme',
          'artefact',
          'outil',
          'vetement',
          'document',
          'autre',
        ],
      ),
      DefinitionChamp(cle: 'proprietaire', type: TypeChamp.lien),
      DefinitionChamp(cle: 'origine', type: TypeChamp.lien),
      DefinitionChamp(cle: 'pouvoirs', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'apparence', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'histoire', type: TypeChamp.texteLong),
    ],
    TypeEntite.espece => const <DefinitionChamp>[
      DefinitionChamp(cle: 'habitat', type: TypeChamp.listeLiens),
      DefinitionChamp(cle: 'esperance_vie', type: TypeChamp.texte),
      DefinitionChamp(cle: 'apparence', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'societe', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'capacites', type: TypeChamp.texteLong),
      DefinitionChamp(cle: 'faiblesses', type: TypeChamp.texteLong),
    ],
    TypeEntite.note => const <DefinitionChamp>[
      DefinitionChamp(cle: 'resume', type: TypeChamp.texteLong),
    ],
  };
}
