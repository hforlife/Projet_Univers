import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:ulid/ulid.dart';

/// Note déposée dans `Notes/` à la création d'un coffre.
typedef NoteDepart = ({String fichier, String contenu});

/// Notes d'accompagnement de chaque modèle de départ.
///
/// Ce sont de vraies fiches au format du coffre (front-matter YAML avec
/// un ULID) : elles s'ouvrent dans Obsidian et seront indexées au lot 2.
abstract final class NotesDepart {
  static List<NoteDepart> pour(ModeleDepart modele, {required String nom}) =>
      switch (modele) {
        ModeleDepart.vide => const <NoteDepart>[],
        ModeleDepart.monUnivers => <NoteDepart>[
          _note(
            titre: 'Bienvenue',
            tags: 'guide',
            corps:
                '# Bienvenue dans $nom\n\n'
                'Ce coffre est un dossier ordinaire : chaque fiche est un '
                'fichier Markdown que tu peux aussi ouvrir avec Obsidian.\n\n'
                '- Commence par décrire ta [[Vision de l’univers]].\n'
                '- Crée ensuite un premier personnage, un premier lieu.\n'
                '- Relie-les avec des liens entre doubles crochets.\n',
          ),
          _note(
            titre: 'Vision de l’univers',
            tags: 'guide',
            corps:
                '# Vision de l’univers\n\n'
                '## En une phrase\n\n'
                '> De quoi parle ton univers ?\n\n'
                '## Ton et genre\n\n'
                '> Épique, intime, sombre, lumineux ?\n\n'
                '## Ce qui le rend unique\n\n'
                '> Qu’est-ce qu’on ne trouve nulle part ailleurs ?\n\n'
                '## Inspirations\n\n'
                '> Contes, histoire, lieux, œuvres qui t’inspirent.\n',
          ),
        ],
        ModeleDepart.universExistant => <NoteDepart>[
          _note(
            titre: 'Œuvre d’origine',
            tags: 'guide',
            corps:
                '# Œuvre d’origine\n\n'
                'Ce coffre cartographie un univers existant, pour un usage '
                'personnel.\n\n'
                '- **Œuvre** :\n'
                '- **Auteur(s)** :\n'
                '- **Jusqu’où je l’ai suivie** (tome, épisode, arc) :\n'
                '- **Ce que je veux cartographier** :\n',
          ),
        ],
      };

  static NoteDepart _note({
    required String titre,
    required String tags,
    required String corps,
  }) => (
    fichier: '$titre.md',
    contenu:
        '---\n'
        'id: ${Ulid().toBase32()}\n'
        'type: note\n'
        'titre: "$titre"\n'
        'tags: [$tags]\n'
        '---\n'
        '$corps',
  );
}
