/// Types de relation livrés avec l'appli : (code, libellé, inverse).
///
/// Les codes font partie du format de fichier (champ `type` des
/// relations du front-matter) : ne jamais les renommer sans migration.
/// Les libellés affichés viennent des ARB ; ceux-ci servent à remplir la
/// table `types_relation` de l'index.
const List<(String, String, String)> relationsNatives =
    <(String, String, String)>[
      ('parent_de', 'Parent de', 'enfant_de'),
      ('enfant_de', 'Enfant de', 'parent_de'),
      ('allie_de', 'Allié de', 'allie_de'),
      ('ennemi_de', 'Ennemi de', 'ennemi_de'),
      ('membre_de', 'Membre de', 'a_pour_membre'),
      ('a_pour_membre', 'A pour membre', 'membre_de'),
      ('situe_a', 'Situé à', 'contient'),
      ('contient', 'Contient', 'situe_a'),
      ('possede', 'Possède', 'possede_par'),
      ('possede_par', 'Possédé par', 'possede'),
      ('participe_a', 'Participe à', 'a_pour_participant'),
      ('a_pour_participant', 'A pour participant', 'participe_a'),
    ];
