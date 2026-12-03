import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/edition_groupee.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/requetes_liens.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/graphe/domain/dispositions_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/historique/application/historique.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';

/// Service dont une écriture échoue (retour en arrière).
class ServiceFragile extends EntiteService {
  new(String racine, IndexCoffre index, RegistreTypes registre)
    : super(
        depot: EntiteRepository(racine),
        indexeur: IndexeurFiches(index, registre),
      );

  String? cheminEnPanne;

  @override
  Future<Result<Entite>> enregistrer(Entite entite) async {
    if (entite.chemin == cheminEnPanne) {
      return Echec<Entite>(
        EchecFichier(message: 'Disque plein.', chemin: entite.chemin!),
      );
    }
    return await super.enregistrer(entite);
  }
}

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late ServiceFragile service;
  final RegistreTypes registre = RegistreTypes.natif();

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('groupe_');
    index = IndexCoffre.memoire();
    service = ServiceFragile(coffre.path, index, registre);
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  Future<Entite> creer(String type, String titre) async => (await service.creer(
    type: registre.type(type)!,
    titre: titre,
  )).valeurOuNull!;
  Future<Entite> relire(Entite e) async =>
      (await service.lire(e.chemin!)).valeurOuNull!;

  test('statut, affiliation et tags de plusieurs fiches à la fois', () async {
    final Entite a = await creer('personnage', 'Awa');
    final Entite b = await creer('personnage', 'Bala');
    await service.enregistrer(
      b.avecCorps('Texte gardé.').avecValeur('affiliation', <String>[
        '[[Mali]]',
      ]),
    );
    final EditionGroupee g = EditionGroupee(service);
    final List<String> chemins = <String>[a.chemin!, b.chemin!];

    expect(
      (await g.modifier(
        chemins,
        EditionGroupee.champ('statut', 'mort'),
      )).valeurOuNull,
      hasLength(2),
    );
    await g.modifier(
      chemins,
      EditionGroupee.ajouterALaListe('affiliation', '[[Mali]]'),
    );
    await g.modifier(chemins, EditionGroupee.tag('#arc/guerre'));

    final Entite a2 = await relire(a);
    final Entite b2 = await relire(b);
    expect(a2.valeur('statut'), 'mort');
    expect(a2.valeur('affiliation'), <String>['[[Mali]]']);
    // Pas de doublon, texte intact.
    expect(b2.valeur('affiliation'), <String>['[[Mali]]']);
    expect(b2.corps.trim(), 'Texte gardé.');
    expect(b2.tags, <String>['arc/guerre']);

    // Rien à changer : rien n'est réécrit.
    expect(
      (await g.modifier(
        chemins,
        EditionGroupee.tag('arc/guerre'),
      )).valeurOuNull,
      isEmpty,
    );
    await g.modifier(chemins, EditionGroupee.tag('arc/guerre', retirer: true));
    expect((await relire(a)).tags, isEmpty);
  });

  test('tout ou rien : une écriture en échec défait les autres', () async {
    final Entite a = await creer('personnage', 'Awa');
    final Entite b = await creer('personnage', 'Bala');
    service.cheminEnPanne = b.chemin;
    final Result<List<ChangementFiche>> r = await EditionGroupee(service)
        .modifier(<String>[
          a.chemin!,
          b.chemin!,
        ], EditionGroupee.champ('statut', 'mort'));
    expect(r, isA<Echec<List<ChangementFiche>>>());
    expect((await relire(a)).valeur('statut'), isNull);
  });

  test('annulable en une fois', () async {
    final Entite a = await creer('personnage', 'Awa');
    final Entite b = await creer('lieu', 'Niani');
    final ProviderContainer c = ProviderContainer(
      overrides: [entiteServiceProvider.overrideWithValue(service)],
    );
    addTearDown(c.dispose);
    final List<ChangementFiche> ch = (await EditionGroupee(service).modifier(
      <String>[a.chemin!, b.chemin!],
      EditionGroupee.tag('arc/un'),
    )).valeurOuNull!;
    c.read(historiqueProvider.notifier).ajouter(CommandeEditionGroupee(ch));
    await c.read(historiqueProvider.notifier).annuler();
    expect((await relire(a)).tags, isEmpty);
    expect((await relire(b)).tags, isEmpty);
    await c.read(historiqueProvider.notifier).retablir();
    expect((await relire(b)).tags, <String>['arc/un']);
  });

  test('santé : fiches qui ont un lien ou une relation cassés', () async {
    final Entite a = await creer('personnage', 'Awa');
    final Entite b = await creer('personnage', 'Bala');
    await creer('lieu', 'Niani');
    await service.enregistrer(
      a.avecCorps('Née à [[Niani]], amie de [[Absent]].'),
    );
    await service.enregistrer(b.avecCorps('Vit à [[Niani]].'));
    final Set<String> ids = await RequetesLiens(index)
        .fichesAvecLiensCasses()
        .first;
    expect(ids, <String>{a.id!});
  });

  test('disposition calculée dans un isolat : même résultat', () async {
    final GrapheDonnees g = GrapheDonnees.construire(
      noeuds: <NoeudGraphe>[
        for (int i = 0; i < 500; i++)
          NoeudGraphe(
            id: '$i',
            titre: 'F$i',
            type: 'personnage',
            chemin: '$i.md',
          ),
      ],
      liens: <(String, String)>[
        for (int i = 1; i < 500; i++) ('${i ~/ 3}', '$i'),
      ],
      relations: const <(String, String, String)>[],
    );
    final Float32List isole = await Isolate.run(
      () => DispositionsGraphe.calculer(g, DispositionGraphe.hierarchie),
    );
    expect(isole, DispositionsGraphe.calculer(g, DispositionGraphe.hierarchie));
  });
}
