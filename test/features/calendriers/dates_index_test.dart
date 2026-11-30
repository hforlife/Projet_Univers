import 'dart:io';

import 'package:drift/drift.dart' show QueryRow;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

const Calendrier kalaba = Calendrier(
  code: 'kalaba',
  nom: 'Kalaba',
  mois: <MoisCalendrier>[
    MoisCalendrier('Lunemort', 180),
    MoisCalendrier('Soleilhaut', 180),
  ],
  eres: <Ere>[
    Ere(
      code: 'ae',
      nom: 'Après l’Éclipse',
      abreviation: 'AE',
      decalageJours: 1000,
    ),
  ],
);

void main() {
  late Directory coffre;
  late IndexCoffre index;
  final RegistreTypes registre = RegistreTypes.natif();
  final CatalogueCalendriers catalogue = CatalogueCalendriers.depuisConfig(
    <Object?>[kalaba.versJson()],
  );

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('dates_');
    index = IndexCoffre.memoire();
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  EntiteService service(CatalogueCalendriers c) => EntiteService(
    depot: EntiteRepository(coffre.path),
    indexeur: IndexeurFiches(index, registre, calendriers: c),
  );

  Future<List<(String, String, int, int)>>
  dates() async => <(String, String, int, int)>[
    for (final QueryRow r
        in await index
            .customSelect(
              'SELECT e.titre, d.champ, d.debut_abs, d.fin_abs '
              'FROM evenements_dates d JOIN entites e ON e.id = d.entite_id '
              'ORDER BY d.debut_abs, e.titre, d.champ',
            )
            .get())
      (
        r.read<String>('titre'),
        r.read<String>('champ'),
        r.read<int>('debut_abs'),
        r.read<int>('fin_abs'),
      ),
  ];

  Future<Entite> creer(
    EntiteService s,
    String type,
    String titre,
    Map<String, Object?> champs,
  ) async {
    Entite e = (await s.creer(
      type: registre.type(type)!,
      titre: titre,
    )).valeurOuNull!;
    for (final MapEntry<String, Object?> c in champs.entries) {
      e = e.avecValeur(c.key, c.value);
    }
    return (await s.enregistrer(e)).valeurOuNull!;
  }

  test('les dates des fiches sont indexées et triées ensemble', () async {
    final EntiteService s = service(catalogue);
    await creer(s, 'evenement', 'Éclipse', <String, Object?>{
      'date_debut': const DateUnivers(
        calendrier: 'kalaba',
        ere: 'ae',
        annee: 1,
      ).versYaml(),
      'date_fin': const DateUnivers(
        calendrier: 'kalaba',
        ere: 'ae',
        annee: 2,
      ).versYaml(),
    });
    await creer(s, 'personnage', 'Awa', <String, Object?>{
      'naissance': const DateUnivers(annee: 2, mois: 1, jour: 1).versYaml(),
      // Pas une date : ignorée.
      'age': '24 ans',
    });
    expect(await dates(), <(String, String, int, int)>[
      ('Awa', 'naissance', 365, 365),
      ('Éclipse', 'date_debut', 1000, 1359),
      ('Éclipse', 'periode', 1000, 1719),
      ('Éclipse', 'date_fin', 1360, 1719),
    ]);

    // Fiche modifiée : ses lignes sont remplacées ; supprimée : retirées.
    final Entite awa = (await s.creer(
      type: registre.type('personnage')!,
      titre: 'Temp',
    )).valeurOuNull!;
    await s.supprimer(awa);
    expect(
      (await dates()).map(((String, String, int, int) d) => d.$1).toSet(),
      <String>{'Awa', 'Éclipse'},
    );
  });

  test(
    'calendriers modifiés : dates recalculées sans relire les fichiers',
    () async {
      final EntiteService s = service(catalogue);
      await creer(s, 'evenement', 'Éclipse', <String, Object?>{
        'date_debut': const DateUnivers(
          calendrier: 'kalaba',
          ere: 'ae',
          annee: 1,
        ).versYaml(),
      });
      // L'ère AE est décalée de 1 000 jours.
      final CatalogueCalendriers decale = CatalogueCalendriers.depuisConfig(
        <Object?>[
          const Calendrier(
            code: 'kalaba',
            nom: 'Kalaba',
            mois: <MoisCalendrier>[
              MoisCalendrier('Lunemort', 180),
              MoisCalendrier('Soleilhaut', 180),
            ],
            eres: <Ere>[Ere(code: 'ae', nom: 'AE', decalageJours: 2000)],
          ).versJson(),
        ],
      );
      expect(
        await IndexeurFiches(
          index,
          registre,
          calendriers: decale,
        ).recalculerDates(),
        2,
      );
      expect((await dates()).first, ('Éclipse', 'date_debut', 2000, 2359));
      // Calendrier supprimé : la date n'est plus placée.
      expect(await IndexeurFiches(index, registre).recalculerDates(), 0);
      expect(await dates(), isEmpty);
    },
  );

  test('migration v2 → v3 : la table des dates est créée', () async {
    final File fichier = File(p.join(coffre.path, 'index.sqlite'));
    IndexCoffre db = IndexCoffre.fichier(fichier);
    await db.verifierOuverture();
    await db.customStatement('DROP TABLE evenements_dates');
    await db.customStatement('PRAGMA user_version = 2');
    await db.close();

    db = IndexCoffre(NativeDatabase(fichier));
    await db.verifierOuverture();
    final List<QueryRow> t = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE name LIKE '%evenements_dates%' "
          "AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    expect(t.map((QueryRow r) => r.read<String>('name')).toSet(), <String>{
      'evenements_dates',
      'idx_evenements_dates_debut',
    });
    await db.close();
  });

  test('config.json : calendriers conservés, entrées invalides gardées', () {
    final ConfigCoffre c = ConfigCoffre(
      nom: 'Kalaba',
      calendriers: <Object?>[kalaba.versJson(), 'invalide'],
    );
    final ConfigCoffre relue = ConfigCoffre.depuisJson(c.versTexteJson())
        .valeurOuNull!;
    expect(relue, c);
    final CatalogueCalendriers cat = CatalogueCalendriers.depuisConfig(
      relue.calendriers,
    );
    expect(cat.calendriers.map((Calendrier x) => x.code), <String>[
      'gregorien',
      'kalaba',
    ]);
    expect(cat.personnalises, <Calendrier>[kalaba]);
  });
}
