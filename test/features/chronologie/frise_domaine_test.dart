import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/chronologie/application/frise_service.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/domain/graduations.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

const Calendrier kalaba = Calendrier(
  code: 'kalaba',
  nom: 'Kalaba',
  mois: <MoisCalendrier>[
    MoisCalendrier('Lunemort', 180),
    MoisCalendrier('Soleilhaut', 180),
  ],
  eres: <Ere>[
    Ere(code: 'ao', nom: 'Âge des Ombres', abreviation: 'AO'),
    Ere(
      code: 'ae',
      nom: 'Après l’Éclipse',
      abreviation: 'AE',
      decalageJours: 360 * 500,
    ),
  ],
);

ElementFrise element(
  String id, {
  String type = 'evenement',
  int debut = 0,
  int fin = 0,
  Map<String, Object?> champs = const <String, Object?>{},
  List<String> tags = const <String>[],
}) => ElementFrise(
  entiteId: id,
  champ: 'periode',
  titre: id,
  type: type,
  chemin: '$id.md',
  debut: debut,
  fin: fin,
  champs: champs,
  tags: tags,
);

void main() {
  final CatalogueCalendriers catalogue = CatalogueCalendriers.depuisConfig(
    <Object?>[kalaba.versJson()],
  );

  group('Caméra', () {
    test('le zoom garde le jour sous le pointeur', () {
      const CameraFrise c = CameraFrise(origine: 1000, joursParPixel: 10);
      final double avant = c.versJour(300);
      final CameraFrise z = c.zoomer(4, 300);
      expect(z.versJour(300), closeTo(avant, 1e-6));
      expect(z.joursParPixel, 2.5);
      // Bornes du zoom : une journée sur 400 px, 50 000 ans sur 1 000 px.
      expect(
        c.zoomer(1000000000, 0).joursParPixel,
        CameraFrise.minJoursParPixel,
      );
      expect(c.zoomer(1e-9, 0).joursParPixel, CameraFrise.maxJoursParPixel);
    });

    test('cadrer : tout l’intervalle tient dans la largeur', () {
      final CameraFrise c = CameraFrise.cadrer(-365000, 1460000, 1000);
      expect(c.versEcran(-365000), greaterThanOrEqualTo(0));
      expect(c.versEcran(1460000), lessThanOrEqualTo(1000));
    });
  });

  group('Graduations', () {
    const Calendrier g = Calendrier.gregorien;
    test('l’unité suit le zoom, du millénaire au jour', () {
      UniteTemps u(double jpp) =>
          Graduations.unite(CameraFrise(joursParPixel: jpp), g).$1;
      expect(u(1 / 100), UniteTemps.jour);
      expect(u(1), UniteTemps.mois);
      expect(u(20), UniteTemps.annee);
      expect(u(100), UniteTemps.decennie);
      expect(u(1000), UniteTemps.siecle);
      expect(u(10000), UniteTemps.millenaire);
    });

    test('graduations croissantes, espacées, dans la vue', () {
      for (final double jpp in <double>[0.01, 0.5, 5, 50, 400, 4000, 15000]) {
        final CameraFrise c = CameraFrise(
          origine: 700000 - 500 * jpp,
          joursParPixel: jpp,
        );
        final List<Graduation> gr = Graduations.calculer(c, 1000, g, catalogue);
        expect(gr, isNotEmpty, reason: 'jpp $jpp');
        for (int i = 1; i < gr.length; i++) {
          expect(gr[i].jour, greaterThan(gr[i - 1].jour));
          expect(
            c.versEcran(gr[i].jour) - c.versEcran(gr[i - 1].jour),
            greaterThan(Graduations.ecartMin * 0.85),
            reason: 'jpp $jpp',
          );
        }
      }
    });

    test('libellés lisibles : années, siècles avant J.-C., jours', () {
      // Autour de l'an 1 : -200…+200 ans.
      final List<Graduation> siecles = Graduations.calculer(
        const CameraFrise(origine: -200 * 365.25, joursParPixel: 100),
        1460,
        g,
        catalogue,
      );
      final List<String> l = siecles.map((Graduation x) => x.libelle).toList();
      expect(l, contains('100'));
      expect(l.any((String s) => s.endsWith('av. J.-C.')), isTrue);
      // Jours de juillet 1789.
      const int bastille = 653248;
      final List<Graduation> jours = Graduations.calculer(
        const CameraFrise(origine: bastille - 20, joursParPixel: 1 / 100),
        2000,
        g,
        catalogue,
      );
      expect(jours.map((Graduation x) => x.libelle), contains('14'));
      expect(
        jours.map((Graduation x) => x.libelle),
        contains('1er juillet 1789'),
      );
    });

    test('ères en bandes : décroissante vers le passé, puis dans l’ordre', () {
      final List<BandeEre> b = Graduations.eres(Calendrier.gregorien);
      expect(b.first.nom, 'Avant Jésus-Christ');
      expect(b.first.debut, double.negativeInfinity);
      expect(b.last.fin, double.infinity);
      final List<BandeEre> k = Graduations.eres(kalaba);
      expect(k.map((BandeEre x) => x.nom), <String>[
        'Âge des Ombres',
        'Après l’Éclipse',
      ]);
      expect(k.first.fin, 360 * 500);
    });
  });

  group('Couloirs', () {
    FicheCouloir? resoudre(String nom) => switch (nom) {
      'Awa' => (id: 'Awa', titre: 'Awa', type: 'personnage'),
      'Sékou' => (id: 'sekou', titre: 'Sékou', type: 'personnage'),
      'Niani' => (id: 'niani', titre: 'Niani', type: 'lieu'),
      _ => null,
    };
    final List<ElementFrise> elements = <ElementFrise>[
      element(
        'Bataille',
        debut: 50,
        fin: 60,
        champs: <String, Object?>{
          'participants': <Object?>['[[Awa]]', '[[Sékou]]'],
          'lieu': '[[Niani]]',
        },
        tags: <String>['guerre'],
      ),
      element(
        'Couronnement',
        debut: 10,
        champs: <String, Object?>{'participants': '[[Awa]]'},
      ),
      element('Awa', type: 'personnage'),
      element('Comète', debut: 70),
    ];

    test('un seul couloir, trié', () {
      final List<Couloir> c = Couloirs.calculer(
        elements,
        ModeCouloirs.unique,
        resoudre: resoudre,
      );
      expect(c, hasLength(1));
      expect(c.single.elements.map((ElementFrise e) => e.titre), <String>[
        'Awa',
        'Couronnement',
        'Bataille',
        'Comète',
      ]);
    });

    test('par personnage : chaque participant a son couloir, + Autres', () {
      final List<Couloir> c = Couloirs.calculer(
        elements,
        ModeCouloirs.personnages,
        resoudre: resoudre,
        libelleAutres: 'Autres',
      );
      expect(c.map((Couloir x) => x.libelle), <String>[
        'Awa',
        'Sékou',
        'Autres',
      ]);
      expect(c.first.elements.map((ElementFrise e) => e.titre), <String>[
        'Awa',
        'Couronnement',
        'Bataille',
      ]);
      expect(c.last.elements.map((ElementFrise e) => e.titre), <String>[
        'Comète',
      ]);
    });

    test('par lieu et par tag', () {
      expect(
        Couloirs.calculer(
          elements,
          ModeCouloirs.lieux,
          resoudre: resoudre,
        ).first.libelle,
        'Niani',
      );
      expect(
        Couloirs.calculer(
          elements,
          ModeCouloirs.tags,
          resoudre: resoudre,
        ).first.libelle,
        '#guerre',
      );
    });
  });

  group('Déplacer une date', () {
    final FriseService s = FriseService(
      fiches: EntiteService(
        depot: const EntiteRepository('/inutile'),
        indexeur: IndexeurFiches(IndexCoffre.memoire(), RegistreTypes.natif()),
      ),
      calendriers: catalogue,
    );

    test('au jour près, dans son calendrier et son ère', () {
      const DateUnivers d = DateUnivers(
        calendrier: 'kalaba',
        ere: 'ae',
        annee: 3,
        mois: 1,
        jour: 170,
      );
      expect(
        s.decaler(d, 20),
        const DateUnivers(
          calendrier: 'kalaba',
          ere: 'ae',
          annee: 3,
          mois: 2,
          jour: 10,
        ),
      );
    });

    test('à l’année près : la précision est gardée', () {
      const DateUnivers d = DateUnivers(annee: 1789);
      expect(s.decaler(d, 366 * 11), const DateUnivers(annee: 1800));
      expect(s.decaler(d, 366 * 11)!.versYaml().containsKey('mois'), isFalse);
    });

    test('avant J.-C. : l’ère décroissante reste correcte', () {
      const DateUnivers d = DateUnivers(ere: 'av_jc', annee: 10);
      final DateUnivers n = s.decaler(d, 366 * 20)!;
      expect((n.ere, n.annee), ('apr_jc', 11));
    });

    test('date au jour absolu, à la précision du zoom', () {
      expect(
        FriseService.dateAu(653248, Calendrier.gregorien),
        const DateUnivers(ere: 'apr_jc', annee: 1789, mois: 7, jour: 14),
      );
      expect(
        FriseService.dateAu(
          653248,
          Calendrier.gregorien,
          precision: PrecisionDate.annee,
        ).versYaml(),
        <String, Object?>{
          'calendrier': 'gregorien',
          'ere': 'apr_jc',
          'annee': 1789,
        },
      );
    });
  });
}
