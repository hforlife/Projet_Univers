import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';

/// Une date d'une fiche, placée sur l'axe des jours absolus (une ligne
/// de la table `evenements_dates`).
typedef DateFiche = ({
  String champ,
  String calendrier,
  int debut,
  int fin,
  PrecisionDate precision,
});

/// Calendriers du coffre : le grégorien, puis ceux de `config.json`.
@immutable
class CatalogueCalendriers {
  const new(this.calendriers);

  /// Entrées invalides ignorées (elles restent dans le fichier) ; un
  /// calendrier nommé `gregorien` remplace celui par défaut.
  factory depuisConfig(List<Object?> brut) {
    final Map<String, Calendrier> parCode = <String, Calendrier>{
      Calendrier.codeGregorien: Calendrier.gregorien,
    };
    final Set<String> vus = <String>{};
    for (final Object? e in brut) {
      final Calendrier? c = Calendrier.depuisJson(e);
      if (c == null || !vus.add(c.code)) continue;
      parCode[c.code] = c;
    }
    return CatalogueCalendriers(parCode.values.toList());
  }

  /// Grégorien seul (aucun calendrier inventé).
  static const CatalogueCalendriers defaut = CatalogueCalendriers(<Calendrier>[
    Calendrier.gregorien,
  ]);

  /// Clé synthétique de la période d'un événement (début → fin).
  static const String champPeriode = 'periode';
  static const String champDebut = 'date_debut';
  static const String champFin = 'date_fin';

  final List<Calendrier> calendriers;

  /// Calendriers inventés (sans le grégorien par défaut), pour
  /// `config.json`.
  List<Calendrier> get personnalises => <Calendrier>[
    for (final Calendrier c in calendriers)
      if (c != Calendrier.gregorien) c,
  ];

  Calendrier? calendrier(String code) {
    for (final Calendrier c in calendriers) {
      if (c.code == code) return c;
    }
    return null;
  }

  /// Vrai si [d] existe dans son calendrier (ère, mois et jour valides).
  bool estValide(DateUnivers d) {
    final Calendrier? c = calendrier(d.calendrier);
    if (c == null) return false;
    if (d.ere != null && c.ere(d.ere) == null) return false;
    final int? m = d.moisUtile;
    if (m == null) return true;
    if (m > c.mois.length) return false;
    final int? j = d.jourUtile;
    if (j == null) return true;
    final Ere e = c.ere(d.ere) ?? c.ereParDefaut;
    return j <= c.joursDansMois(Calendrier.anneeAstro(e, d.annee), m);
  }

  /// Jours absolus couverts par [d] ; `null` si la date est invalide.
  IntervalleJours? intervalle(DateUnivers d) {
    if (!estValide(d)) return null;
    final Calendrier c = calendrier(d.calendrier)!;
    final Ere e = c.ere(d.ere) ?? c.ereParDefaut;
    int premier(int annee) => c.versJours(e, annee, 1, 1);
    int dernier(int annee) {
      final int y = Calendrier.anneeAstro(e, annee);
      final int m = c.mois.length;
      return c.versJours(e, annee, m, c.joursDansMois(y, m));
    }

    IntervalleJours annees(int a, int b) {
      final int x = premier(a);
      final int y = premier(b);
      // Une ère décroissante remonte le temps : bornes réordonnées.
      return x <= y
          ? (debut: x, fin: dernier(b))
          : (debut: premier(b), fin: dernier(a));
    }

    switch (d.precision) {
      case PrecisionDate.jour:
        final int j = c.versJours(e, d.annee, d.mois!, d.jour!);
        return (debut: j, fin: j);
      case PrecisionDate.mois:
        final int y = Calendrier.anneeAstro(e, d.annee);
        final int x = c.versJours(e, d.annee, d.mois!, 1);
        return (debut: x, fin: x + c.joursDansMois(y, d.mois!) - 1);
      case PrecisionDate.annee || PrecisionDate.approximative:
        return annees(d.annee, d.annee);
      case PrecisionDate.siecle:
        final int s = FormatDate.siecle(d.annee);
        final (int a, int b) = s > 0
            ? ((s - 1) * 100 + 1, s * 100)
            : (s * 100 + 1, (s + 1) * 100);
        return annees(a, b);
    }
  }

  /// Dates d'une fiche (front-matter sans `id`, `type`, `titre`), triées
  /// par champ : chaque valeur lisible comme [DateUnivers] et valide,
  /// plus la [champPeriode] d'un événement (`date_debut` → `date_fin`).
  List<DateFiche> datesDe(Map<String, Object?> champs) {
    final List<DateFiche> r = <DateFiche>[];
    final Map<String, (DateUnivers, IntervalleJours)> lues =
        <String, (DateUnivers, IntervalleJours)>{};
    final List<String> cles = champs.keys.toList()..sort();
    for (final String cle in cles) {
      final Object? v = champs[cle];
      // Seules les tables (ou, pour les champs de date connus, les
      // formes courtes) sont des dates : « date: Il y a 800 ans » n'en
      // est pas une, ni « age: 24 ».
      if (v is! Map && cle != champDebut && cle != champFin) continue;
      final DateUnivers? d = DateUnivers.depuisYaml(v);
      if (d == null) continue;
      final IntervalleJours? i = intervalle(d);
      if (i == null) continue;
      lues[cle] = (d, i);
      r.add((
        champ: cle,
        calendrier: d.calendrier,
        debut: i.debut,
        fin: i.fin,
        precision: d.precision,
      ));
    }
    final (DateUnivers, IntervalleJours)? debut = lues[champDebut];
    if (debut != null) {
      final IntervalleJours? fin = lues[champFin]?.$2;
      r.add((
        champ: champPeriode,
        calendrier: debut.$1.calendrier,
        debut: debut.$2.debut,
        fin: fin == null || fin.fin < debut.$2.debut ? debut.$2.fin : fin.fin,
        precision: debut.$1.precision,
      ));
    }
    return r;
  }

  /// Texte lisible de [d] ; une date dont le calendrier est inconnu
  /// reste affichée (sans noms de mois).
  String formater(DateUnivers d) =>
      FormatDate.formater(d, calendrier(d.calendrier));

  /// Texte lisible d'une valeur du front-matter, ou `null` si ce n'est
  /// pas une date.
  String? formaterValeur(Object? valeur) =>
      switch (DateUnivers.depuisYaml(valeur)) {
        final DateUnivers d when valeur is Map => formater(d),
        _ => null,
      };

  @override
  bool operator ==(Object other) =>
      other is CatalogueCalendriers &&
      listEquals(other.calendriers, calendriers);

  @override
  int get hashCode => Object.hashAll(calendriers);
}

/// Formatage lisible, en français : « 12 Lunemort 1522 AE »,
/// « vers -800 AE », « XVe siècle ».
abstract final class FormatDate {
  /// Siècle d'une année signée : 1 → 1, 100 → 1, 101 → 2 ; 0 → -1,
  /// -99 → -1, -100 → -2 (les années ≤ 0 forment des siècles négatifs).
  static int siecle(int annee) =>
      annee > 0 ? (annee - 1) ~/ 100 + 1 : -((-annee) ~/ 100 + 1);

  static String romain(int n) {
    const List<(int, String)> t = <(int, String)>[
      (1000, 'M'),
      (900, 'CM'),
      (500, 'D'),
      (400, 'CD'),
      (100, 'C'),
      (90, 'XC'),
      (50, 'L'),
      (40, 'XL'),
      (10, 'X'),
      (9, 'IX'),
      (5, 'V'),
      (4, 'IV'),
      (1, 'I'),
    ];
    if (n <= 0 || n >= 4000) return '$n';
    final StringBuffer b = StringBuffer();
    int r = n;
    for (final (int v, String s) in t) {
      while (r >= v) {
        b.write(s);
        r -= v;
      }
    }
    return b.toString();
  }

  static String formater(DateUnivers d, Calendrier? c) {
    final Ere? ere = c == null
        ? null
        : (c.ere(d.ere) ?? (d.ere == null ? c.ereParDefaut : null));
    final String suffixe = switch (ere) {
      final Ere e when e.abreviation.isNotEmpty => ' ${e.abreviation}',
      null when d.ere != null => ' ${d.ere}',
      _ => '',
    };
    String nomMois(int m) =>
        c != null && m >= 1 && m <= c.mois.length ? c.mois[m - 1].nom : '$m';
    switch (d.precision) {
      case PrecisionDate.jour:
        final int j = d.jour!;
        final String jj = j == 1 ? '1er' : '$j';
        return '$jj ${nomMois(d.mois!)} ${d.annee}$suffixe';
      case PrecisionDate.mois:
        return '${nomMois(d.mois!)} ${d.annee}$suffixe';
      case PrecisionDate.annee:
        return '${d.annee}$suffixe';
      case PrecisionDate.approximative:
        return 'vers ${d.annee}$suffixe';
      case PrecisionDate.siecle:
        final int s = siecle(d.annee);
        final String n = romain(s.abs());
        final String rang = s.abs() == 1 ? '${n}er' : '${n}e';
        return '${s < 0 ? '-' : ''}$rang siècle$suffixe';
    }
  }

  /// « 1522 – 1530 AE » : les deux dates, séparées par un tiret.
  static String periode(String debut, String? fin) =>
      fin == null || fin == debut ? debut : '$debut – $fin';
}
