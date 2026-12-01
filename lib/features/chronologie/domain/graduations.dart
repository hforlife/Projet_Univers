import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';

/// Unités de l'échelle de temps, de la plus fine à la plus large.
enum UniteTemps {
  jour,
  mois,
  annee,
  decennie,
  siecle,
  millenaire,
  dixMillenaires,
}

/// Une graduation de l'axe du temps.
@immutable
class Graduation {
  const new({required this.jour, required this.libelle, this.majeure = false});

  /// Jour absolu de la graduation.
  final int jour;
  final String libelle;

  /// Début d'une unité plus large (changement d'année, de siècle…).
  final bool majeure;
}

/// Une ère du calendrier d'affichage, en bande de fond.
typedef BandeEre = ({String nom, double debut, double fin, int rang});

/// Graduations et ères de la frise, dans un calendrier donné.
abstract final class Graduations {
  /// Écart minimal entre deux graduations, en pixels.
  static const double ecartMin = 80;

  /// Nombre maximal de graduations calculées (sécurité).
  static const int maximum = 400;

  /// Unité la plus fine dont deux graduations sont espacées d'au moins
  /// [ecartMin] pixels.
  static (UniteTemps, int) unite(CameraFrise camera, Calendrier c) {
    final double an = c.joursParAn + (c.bissextile?.moyenne ?? 0);
    final double pxJour = 1 / camera.joursParPixel;
    if (pxJour >= ecartMin) return (UniteTemps.jour, 1);
    for (final int pas in <int>[2, 5, 7]) {
      if (pxJour * pas >= ecartMin) return (UniteTemps.jour, pas);
    }
    final double mois = an / math.max(1, c.mois.length);
    if (pxJour * mois >= ecartMin) return (UniteTemps.mois, 1);
    if (pxJour * mois * 3 >= ecartMin) return (UniteTemps.mois, 3);
    final double pxAn = pxJour * an;
    for (final (UniteTemps u, int pas) in <(UniteTemps, int)>[
      (UniteTemps.annee, 1),
      (UniteTemps.annee, 2),
      (UniteTemps.annee, 5),
      (UniteTemps.decennie, 10),
      (UniteTemps.decennie, 20),
      (UniteTemps.decennie, 50),
      (UniteTemps.siecle, 100),
      (UniteTemps.siecle, 200),
      (UniteTemps.siecle, 500),
      (UniteTemps.millenaire, 1000),
      (UniteTemps.millenaire, 2000),
      (UniteTemps.millenaire, 5000),
    ]) {
      if (pxAn * pas >= ecartMin) return (u, pas);
    }
    return (UniteTemps.dixMillenaires, 10000);
  }

  /// Ère de référence pour compter les années (la première croissante).
  static Ere _reference(Calendrier c) => c.eres.firstWhere(
    (Ere e) => !e.decroissante,
    orElse: () => c.ereParDefaut,
  );

  /// Graduations visibles sur [largeur] pixels.
  static List<Graduation> calculer(
    CameraFrise camera,
    double largeur,
    Calendrier c,
    CatalogueCalendriers catalogue,
  ) {
    final (UniteTemps u, int pas) = unite(camera, c);
    final double d0 = camera.versJour(0);
    final double d1 = camera.versJour(largeur);
    final Ere ref = _reference(c);
    final List<Graduation> r = <Graduation>[];

    String annee(int abs) {
      final JourCalendrier j = c.depuisJours(abs);
      return catalogue.formater(
        DateUnivers(calendrier: c.code, ere: j.ere.code, annee: j.annee),
      );
    }

    int anneeRef(double abs) => c.depuisJours(abs.floor(), ere: ref).annee;

    switch (u) {
      case UniteTemps.jour:
        int j = (d0.floor() ~/ pas) * pas;
        if (j > d0) j -= pas;
        for (; j <= d1 && r.length < maximum; j += pas) {
          final JourCalendrier x = c.depuisJours(j);
          final bool debutMois = x.jour == 1;
          r.add(
            Graduation(
              jour: j,
              majeure: debutMois,
              libelle: debutMois
                  ? catalogue.formater(
                      DateUnivers(
                        calendrier: c.code,
                        ere: x.ere.code,
                        annee: x.annee,
                        mois: x.mois,
                        jour: 1,
                      ),
                    )
                  : '${x.jour}',
            ),
          );
        }
      case UniteTemps.mois:
        int y = anneeRef(d0) - 1;
        final int yFin = anneeRef(d1) + 1;
        for (; y <= yFin && r.length < maximum; y++) {
          for (int m = 1; m <= c.mois.length; m += pas) {
            final int abs = c.versJours(ref, y, m, 1);
            if (abs < d0 - 1 || abs > d1) continue;
            r.add(
              Graduation(
                jour: abs,
                majeure: m == 1,
                libelle: m == 1 ? annee(abs) : c.mois[m - 1].nom,
              ),
            );
          }
        }
      case UniteTemps.annee ||
          UniteTemps.decennie ||
          UniteTemps.siecle ||
          UniteTemps.millenaire ||
          UniteTemps.dixMillenaires:
        // Comptage « historique » sans an 0 quand une ère décroissante
        // part du même jour (av. / apr. J.-C.) : les graduations tombent
        // sur 1000 av. J.-C., 800 av. J.-C.… et non 1001, 801.
        final bool sansAnZero = c.eres.any(
          (Ere e) => e.decroissante && e.decalageJours == ref.decalageJours,
        );
        int historique(int astro) =>
            sansAnZero && astro <= 0 ? astro - 1 : astro;
        int astro(int h) => sansAnZero && h < 0 ? h + 1 : h;
        final int h0 = historique(anneeRef(d0));
        final int h1 = historique(anneeRef(d1));
        final int majeur = pas * 10;
        for (
          int h = (h0 / pas).floor() * pas;
          h <= h1 + pas && r.length < maximum;
          h += pas
        ) {
          // Pas d'an 0 : la graduation de l'origine est l'an 1.
          final int y = sansAnZero && h == 0 ? 1 : astro(h);
          final int abs = c.versJours(ref, y, 1, 1);
          if (abs > d1) break;
          if (abs < d0 - camera.joursParPixel * ecartMin) continue;
          r.add(
            Graduation(
              jour: abs,
              majeure: h % majeur == 0,
              libelle: annee(abs),
            ),
          );
        }
    }
    return r;
  }

  /// Bandes des ères de [c] (de la première à la dernière), y compris
  /// l'ère décroissante qui s'étend vers le passé.
  static List<BandeEre> eres(Calendrier c) {
    final List<Ere> croissantes = <Ere>[
      for (final Ere e in c.eres)
        if (!e.decroissante) e,
    ]..sort((Ere a, Ere b) => a.decalageJours.compareTo(b.decalageJours));
    final List<BandeEre> r = <BandeEre>[];
    for (final Ere e in c.eres.where((Ere e) => e.decroissante)) {
      r.add((
        nom: e.nom,
        debut: double.negativeInfinity,
        fin: e.decalageJours.toDouble(),
        rang: r.length,
      ));
    }
    for (int i = 0; i < croissantes.length; i++) {
      r.add((
        nom: croissantes[i].nom,
        debut: croissantes[i].decalageJours.toDouble(),
        fin: i + 1 < croissantes.length
            ? croissantes[i + 1].decalageJours.toDouble()
            : double.infinity,
        rang: r.length,
      ));
    }
    return r;
  }
}
