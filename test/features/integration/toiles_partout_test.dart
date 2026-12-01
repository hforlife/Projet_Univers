import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/requetes_liens.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/graphe/data/graphe_repository.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/recherche/data/recherche_repository.dart';
import 'package:projet_univers/features/recherche/domain/resultat_recherche.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late EntiteService fiches;
  late ToilesService toiles;
  final RegistreTypes registre = RegistreTypes.natif();

  setUp(() async {
    coffre = Directory.systemTemp.createTempSync('toiles_partout_');
    index = IndexCoffre.memoire();
    fiches = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, registre),
    );
    toiles = ToilesService(
      depot: ToileRepository(coffre.path),
      indexeur: IndexeurToiles(index),
    );
    final Entite awa = (await fiches.creer(
      type: registre.type('personnage')!,
      titre: 'Awa',
    )).valeurOuNull!;
    await fiches.enregistrer(
      awa.avecCorps('Voir [[Alliances]], [[Alliances.canvas]] et [[Absente]].'),
    );
    await toiles.creer(
      'Alliances',
      contenu: Toile(
        elements: <ElementToile>[
          const ElementTexte(
            id: 't1',
            x: 0,
            y: 0,
            largeur: 200,
            hauteur: 100,
            texte: 'Le pacte du baobab unit les clans.',
          ),
          ElementFichier(
            id: 'f1',
            x: 300,
            y: 0,
            largeur: 300,
            hauteur: 130,
            fichier: awa.chemin!,
            entiteId: awa.id,
          ),
        ],
      ),
    );
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  test('recherche plein texte : le texte des toiles', () async {
    final List<ResultatRecherche> r = await RechercheRepository(index)
        .rechercher('baobab');
    expect(r, hasLength(1));
    expect(r.single.type, RechercheRepository.typeToile);
    expect(r.single.chemin, 'Toiles/Alliances.canvas');
    expect(r.single.titre, 'Alliances');
    // Les fiches restent trouvées.
    expect(
      (await RechercheRepository(index).rechercher('Awa'))
          .map((ResultatRecherche x) => x.type),
      contains('personnage'),
    );
  });

  test('liens vers une toile : ni cassés, ni sans destination', () async {
    // Seul [[Absente]] est cassé.
    expect(await RequetesLiens(index).liensCasses().first, 1);
    final List<NomFiche> noms = <NomFiche>[
      ...await RequetesLiens(index).noms().first,
      const NomFiche(
        nom: 'Alliances',
        titre: 'Alliances',
        chemin: 'Toiles/Alliances.canvas',
      ),
      const NomFiche(
        nom: 'Alliances.canvas',
        titre: 'Alliances',
        chemin: 'Toiles/Alliances.canvas',
        estAlias: true,
      ),
    ];
    for (final String lien in <String>['Alliances', 'alliances.canvas']) {
      expect(
        ActionsFiches.cheminPourNom(noms, lien),
        'Toiles/Alliances.canvas',
      );
    }
  });

  test('graphe : les toiles comme nœuds, sur option', () async {
    final List<ResumeFiche> resumes = await RequetesLiens(index).fiches().first;
    final GrapheDonnees sans = await GrapheRepository(index).charger(resumes);
    expect(
      sans.noeuds.any((NoeudGraphe n) => n.type == GrapheRepository.typeToile),
      isFalse,
    );
    final GrapheDonnees avec = await GrapheRepository(index)
        .charger(resumes, avecToiles: true);
    final int t = avec.indiceDe('toile:Toiles/Alliances.canvas')!;
    final int a = avec.noeuds.indexWhere((NoeudGraphe n) => n.titre == 'Awa');
    // La toile contient Awa, et Awa cite la toile : une arête (fusionnée).
    expect(
      avec.aretes.where(
        (AreteGraphe x) =>
            (x.source == t && x.cible == a) || (x.source == a && x.cible == t),
      ),
      hasLength(1),
    );
  });

  test('toile supprimée : plus dans la recherche', () async {
    await toiles.supprimer('Toiles/Alliances.canvas');
    expect(await RechercheRepository(index).rechercher('baobab'), isEmpty);
  });
}
