import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';

/// Calendrier inventé : 6 mois, semaine de 6 jours, un jour de plus tous
/// les 3 ans au 4e mois ; deux ères croissantes et une décroissante.
const Calendrier kalaba = Calendrier(
  code: 'kalaba',
  nom: 'Calendrier de Kalaba',
  joursParSemaine: 6,
  mois: <MoisCalendrier>[
    MoisCalendrier('Lunemort', 61),
    MoisCalendrier('Semailles', 60),
    MoisCalendrier('Grandsoleil', 61),
    MoisCalendrier('Récoltes', 60),
    MoisCalendrier('Brumes', 61),
    MoisCalendrier('Longuenuit', 60),
  ],
  eres: <Ere>[
    Ere(
      code: 'ae',
      nom: 'Après l’Éclipse',
      abreviation: 'AE',
      decalageJours: 300000,
    ),
    Ere(
      code: 'ao',
      nom: 'Âge des Ombres',
      abreviation: 'AO',
      decalageJours: -200000,
    ),
    Ere(
      code: 'avo',
      nom: 'Avant les Ombres',
      abreviation: 'av. O.',
      decalageJours: -200000,
      decroissante: true,
    ),
  ],
  bissextile: RegleBissextile(mois: 4, tousLes: 3),
);

/// Calendrier sans bissextile, 13 mois de 28 jours, une seule ère.
final Calendrier treize = Calendrier(
  code: 'treize',
  nom: 'Treize lunes',
  mois: <MoisCalendrier>[
    for (int i = 1; i <= 13; i++) const MoisCalendrier('Lune', 28),
  ],
  eres: const <Ere>[
    Ere(
      code: 'cl',
      nom: 'Compte long',
      abreviation: 'CL',
      decalageJours: -1000,
    ),
  ],
);

void main() {
  final CatalogueCalendriers catalogue = CatalogueCalendriers.depuisConfig(
    <Object?>[kalaba.versJson(), treize.versJson()],
  );

  group('Grégorien', () {
    test('identique à DateTime (proleptique, avant et après J.-C.)', () {
      const Calendrier g = Calendrier.gregorien;
      final DateTime origine = DateTime.utc(1);
      final math.Random r = math.Random(1);
      for (int i = 0; i < 10000; i++) {
        final int astro = r.nextInt(8000) - 3000;
        final int m = 1 + r.nextInt(12);
        final DateTime dt = DateTime.utc(astro, m, 1 + r.nextInt(28));
        final int attendu = dt.difference(origine).inDays;
        final Ere e = g.ere(astro >= 1 ? 'apr_jc' : 'av_jc')!;
        final int annee = astro >= 1 ? astro : 1 - astro;
        expect(g.versJours(e, annee, dt.month, dt.day), attendu);
        expect(g.depuisJours(attendu), (
          ere: e,
          annee: annee,
          mois: dt.month,
          jour: dt.day,
        ));
      }
      // Repères : 1er janvier 1970, 29 février 2000, 1 av. J.-C. bissextile.
      expect(g.versJours(g.ereParDefaut, 1970, 1, 1), 719162);
      expect(g.joursDansMois(2000, 2), 29);
      expect(g.joursDansMois(1900, 2), 28);
      expect(g.joursDansMois(Calendrier.anneeAstro(g.ere('av_jc')!, 1), 2), 29);
    });
  });

  for (final Calendrier c in <Calendrier>[
    Calendrier.gregorien,
    kalaba,
    treize,
  ]) {
    group('Propriétés — ${c.nom}', () {
      test('aller-retour sur 10 000 dates aléatoires', () {
        final math.Random r = math.Random(c.code.hashCode);
        for (int i = 0; i < 10000; i++) {
          final Ere e = c.eres[r.nextInt(c.eres.length)];
          final int annee = e.decroissante
              ? 1 + r.nextInt(20000)
              : r.nextInt(40000) - 20000;
          final int m = 1 + r.nextInt(c.mois.length);
          final int y = Calendrier.anneeAstro(e, annee);
          final int j = 1 + r.nextInt(c.joursDansMois(y, m));
          final int abs = c.versJours(e, annee, m, j);
          expect(c.depuisJours(abs, ere: e), (
            ere: e,
            annee: annee,
            mois: m,
            jour: j,
          ), reason: '${e.code} $annee-$m-$j → $abs');
        }
      });

      test('jour absolu → date → jour absolu (ère choisie seule)', () {
        final math.Random r = math.Random(c.code.hashCode + 1);
        for (int i = 0; i < 10000; i++) {
          final int abs = r.nextInt(20000000) - 10000000;
          final JourCalendrier d = c.depuisJours(abs);
          expect(c.versJours(d.ere, d.annee, d.mois, d.jour), abs);
          expect(d.annee, d.ere.decroissante ? greaterThan(0) : anything);
        }
      });

      test('jours consécutifs : aucune date sautée ni répétée', () {
        final Ere e = c.ereParDefaut;
        int precedent = c.versJours(e, -3, 1, 1) - 1;
        for (int a = -3; a <= 9; a++) {
          final int y = Calendrier.anneeAstro(e, a);
          for (int m = 1; m <= c.mois.length; m++) {
            for (int j = 1; j <= c.joursDansMois(y, m); j++) {
              final int abs = c.versJours(e, a, m, j);
              expect(abs, precedent + 1);
              precedent = abs;
            }
          }
        }
      });

      test('JSON : aller-retour', () {
        final Object? json = jsonDecode(jsonEncode(c.versJson()));
        expect(Calendrier.depuisJson(json), c);
      });
    });
  }

  group('Dates', () {
    test('YAML : table, forme courte, invalides', () {
      const DateUnivers d = DateUnivers(
        calendrier: 'kalaba',
        ere: 'ae',
        annee: 1522,
        mois: 1,
        jour: 12,
      );
      expect(d.versYaml(), <String, Object?>{
        'calendrier': 'kalaba',
        'ere': 'ae',
        'annee': 1522,
        'mois': 1,
        'jour': 12,
      });
      expect(DateUnivers.depuisYaml(d.versYaml()), d);
      const DateUnivers vers = DateUnivers(
        calendrier: 'kalaba',
        ere: 'ae',
        annee: -800,
        precision: PrecisionDate.approximative,
      );
      expect(vers.versYaml()['precision'], 'approximative');
      expect(DateUnivers.depuisYaml(vers.versYaml()), vers);
      expect(
        DateUnivers.depuisYaml('1789-07-14'),
        const DateUnivers(annee: 1789, mois: 7, jour: 14),
      );
      expect(DateUnivers.depuisYaml(1789), const DateUnivers(annee: 1789));
      expect(DateUnivers.depuisYaml('Il y a 800 ans'), isNull);
      expect(DateUnivers.depuisYaml(<String, Object?>{'annee': 'x'}), isNull);
      expect(
        DateUnivers.depuisYaml(<String, Object?>{'annee': 1, 'inconnu': 2}),
        isNull,
      );
      expect(
        DateUnivers.depuisYaml(<String, Object?>{'annee': 1, 'jour': 2}),
        isNull,
      );
    });

    test('formatage lisible en français', () {
      String f(DateUnivers d) => catalogue.formater(d);
      expect(
        f(
          const DateUnivers(
            calendrier: 'kalaba',
            ere: 'ae',
            annee: 1522,
            mois: 1,
            jour: 12,
          ),
        ),
        '12 Lunemort 1522 AE',
      );
      expect(
        f(
          const DateUnivers(
            calendrier: 'kalaba',
            ere: 'ae',
            annee: -800,
            precision: PrecisionDate.approximative,
          ),
        ),
        'vers -800 AE',
      );
      expect(
        f(const DateUnivers(annee: 1789, mois: 7, jour: 14)),
        '14 juillet 1789',
      );
      expect(
        f(const DateUnivers(annee: 1789, mois: 7, jour: 1)),
        '1er juillet 1789',
      );
      expect(f(const DateUnivers(annee: 1789, mois: 7)), 'juillet 1789');
      expect(f(const DateUnivers(ere: 'av_jc', annee: 44)), '44 av. J.-C.');
      expect(
        f(const DateUnivers(annee: 1450, precision: PrecisionDate.siecle)),
        'XVe siècle',
      );
      expect(
        f(const DateUnivers(annee: 50, precision: PrecisionDate.siecle)),
        'Ier siècle',
      );
      expect(
        f(
          const DateUnivers(calendrier: 'inconnu', ere: 'x', annee: 3, mois: 2),
        ),
        '2 3 x',
      );
    });

    test('intervalles selon la précision', () {
      const Calendrier g = Calendrier.gregorien;
      final Ere e = g.ereParDefaut;
      expect(catalogue.intervalle(const DateUnivers(annee: 2000, mois: 2)), (
        debut: g.versJours(e, 2000, 2, 1),
        fin: g.versJours(e, 2000, 2, 29),
      ));
      expect(catalogue.intervalle(const DateUnivers(annee: 2000)), (
        debut: g.versJours(e, 2000, 1, 1),
        fin: g.versJours(e, 2000, 12, 31),
      ));
      expect(
        catalogue.intervalle(
          const DateUnivers(annee: 1450, precision: PrecisionDate.siecle),
        ),
        (debut: g.versJours(e, 1401, 1, 1), fin: g.versJours(e, 1500, 12, 31)),
      );
      // Ve siècle av. J.-C. : de 500 à 401 av. J.-C.
      final Ere av = g.ere('av_jc')!;
      expect(
        catalogue.intervalle(
          const DateUnivers(
            ere: 'av_jc',
            annee: 450,
            precision: PrecisionDate.siecle,
          ),
        ),
        (debut: g.versJours(av, 500, 1, 1), fin: g.versJours(av, 401, 12, 31)),
      );
      // Invalides : jour hors du mois, ère ou calendrier inconnus.
      expect(
        catalogue.intervalle(const DateUnivers(annee: 2001, mois: 2, jour: 29)),
        isNull,
      );
      expect(
        catalogue.intervalle(const DateUnivers(annee: 1, ere: 'zz')),
        isNull,
      );
      expect(
        catalogue.intervalle(const DateUnivers(calendrier: 'zz', annee: 1)),
        isNull,
      );
    });

    test(
      'critère : 3 calendriers dans un coffre, événements triés ensemble',
      () {
        final Map<String, DateUnivers> evenements = <String, DateUnivers>{
          // Kalaba : l'ère AE commence au jour 300 000 (an 822 environ).
          'Éclipse': const DateUnivers(
            calendrier: 'kalaba',
            ere: 'ae',
            annee: 1,
            mois: 1,
            jour: 1,
          ),
          'Chute de Rome': const DateUnivers(annee: 476, mois: 9, jour: 4),
          'Fondation': const DateUnivers(
            calendrier: 'treize',
            ere: 'cl',
            annee: 1,
          ),
          'Guerre des Ombres': const DateUnivers(
            calendrier: 'kalaba',
            ere: 'ao',
            annee: 10,
          ),
          'Bastille': const DateUnivers(annee: 1789, mois: 7, jour: 14),
          'Exode': const DateUnivers(
            calendrier: 'kalaba',
            ere: 'avo',
            annee: 5,
          ),
          'Marignan': const DateUnivers(annee: 1515),
          'Grand Hiver': const DateUnivers(
            calendrier: 'treize',
            annee: 2000,
            precision: PrecisionDate.approximative,
          ),
        };
        final List<String> tries = evenements.keys.toList()
          ..sort(
            (String a, String b) => catalogue
                .intervalle(evenements[a]!)!
                .debut
                .compareTo(catalogue.intervalle(evenements[b]!)!.debut),
          );
        // Sur l'axe commun : Exode (≈ -201 800) < Guerre des Ombres
        // (≈ -196 700) < Fondation (-1 000) < Rome (≈ 173 600) < Éclipse
        // (300 000) < Marignan < Bastille < Grand Hiver (≈ 726 600).
        expect(tries, <String>[
          'Exode',
          'Guerre des Ombres',
          'Fondation',
          'Chute de Rome',
          'Éclipse',
          'Marignan',
          'Bastille',
          'Grand Hiver',
        ]);
      },
    );

    test('dates d’une fiche : champs de date et période d’un événement', () {
      final List<DateFiche> d = catalogue.datesDe(<String, Object?>{
        'date': 'Il y a 800 ans',
        'age': 24,
        'date_debut': <String, Object?>{
          'calendrier': 'kalaba',
          'ere': 'ae',
          'annee': 3,
        },
        'date_fin': <String, Object?>{
          'calendrier': 'kalaba',
          'ere': 'ae',
          'annee': 5,
        },
        'naissance': <String, Object?>{'annee': 1789, 'mois': 7, 'jour': 14},
        'mort': <String, Object?>{'annee': 1789, 'mois': 2, 'jour': 30},
      });
      expect(d.map((DateFiche x) => x.champ), <String>[
        'date_debut',
        'date_fin',
        'naissance',
        'periode',
      ]);
      final DateFiche p = d.last;
      expect(p.debut, d[0].debut);
      expect(p.fin, d[1].fin);
    });
  });
}
