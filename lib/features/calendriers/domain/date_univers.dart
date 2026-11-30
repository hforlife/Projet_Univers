import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';

/// Précision d'une date.
enum PrecisionDate {
  jour(code: 'jour'),
  mois(code: 'mois'),
  annee(code: 'annee'),
  siecle(code: 'siecle'),

  /// Année approximative (« vers -800 AE »).
  approximative(code: 'approximative');

  new({required this.code});

  final String code;

  static PrecisionDate? depuisCode(Object? code) {
    for (final PrecisionDate p in PrecisionDate.values) {
      if (p.code == code) return p;
    }
    return null;
  }
}

/// Intervalle de jours absolus couvert par une date (bornes incluses).
typedef IntervalleJours = ({int debut, int fin});

/// Une date d'un univers : calendrier, ère, année signée, mois et jour
/// facultatifs, précision.
///
/// Dans le front-matter, c'est une table YAML lisible :
///
/// ```yaml
/// date_debut:
///   calendrier: kalaba
///   ere: ae
///   annee: 1522
///   mois: 3
///   jour: 12
/// ```
///
/// `precision` n'est écrite que si elle diffère de celle qu'on déduit
/// des champs présents (jour, mois ou année).
@immutable
class DateUnivers {
  const new({
    required this.annee,
    this.calendrier = Calendrier.codeGregorien,
    this.ere,
    this.mois,
    this.jour,
    this._precision,
  });

  final String calendrier;

  /// Code de l'ère ; `null` : ère principale du calendrier.
  final String? ere;
  final int annee;

  /// 1 = premier mois.
  final int? mois;
  final int? jour;
  final PrecisionDate? _precision;

  /// Précision déduite des champs présents si elle n'est pas donnée.
  PrecisionDate get precision =>
      _precision ??
      (jour != null && mois != null
          ? PrecisionDate.jour
          : (mois != null ? PrecisionDate.mois : PrecisionDate.annee));

  /// Mois et jour réellement utilisés, selon la précision.
  int? get moisUtile => switch (precision) {
    PrecisionDate.jour || PrecisionDate.mois => mois,
    _ => null,
  };
  int? get jourUtile => precision == PrecisionDate.jour ? jour : null;

  static const Set<String> _cles = <String>{
    'calendrier',
    'ere',
    'annee',
    'mois',
    'jour',
    'precision',
  };

  /// Lit une valeur du front-matter ; `null` si ce n'est pas une date.
  ///
  /// Acceptés : la table YAML ci-dessus, une année seule (`1789`) ou une
  /// date ISO grégorienne (`"1789-07-14"`, `"-800"`).
  static DateUnivers? depuisYaml(Object? valeur) {
    switch (valeur) {
      case final int a:
        return DateUnivers(annee: a);
      case final String s:
        return _depuisIso(s.trim());
      case final Map<Object?, Object?> m:
        if (m.keys.any((Object? k) => k is! String || !_cles.contains(k))) {
          return null;
        }
        int? entier(Object? v) => switch (v) {
          final int n => n,
          final double d when d == d.roundToDouble() => d.toInt(),
          final String t => int.tryParse(t.trim()),
          _ => null,
        };
        final int? annee = entier(m['annee']);
        if (annee == null) return null;
        final Object? cal = m['calendrier'];
        final Object? ere = m['ere'];
        final int? mois = entier(m['mois']);
        final int? jour = entier(m['jour']);
        if (mois != null && mois < 1) return null;
        if (jour != null && (jour < 1 || mois == null)) return null;
        final PrecisionDate? p = PrecisionDate.depuisCode(m['precision']);
        if (p == PrecisionDate.jour && jour == null) return null;
        if (p == PrecisionDate.mois && mois == null) return null;
        return DateUnivers(
          calendrier: cal is String && cal.trim().isNotEmpty
              ? cal.trim()
              : Calendrier.codeGregorien,
          ere: ere is String && ere.trim().isNotEmpty ? ere.trim() : null,
          annee: annee,
          mois: mois,
          jour: jour,
          precision: p,
        );
      default:
        return null;
    }
  }

  static final RegExp _iso = RegExp(
    r'^(-?\d{1,9})(?:-(\d{1,2})(?:-(\d{1,2}))?)?$',
  );

  static DateUnivers? _depuisIso(String s) {
    final RegExpMatch? m = _iso.firstMatch(s);
    if (m == null) return null;
    final int annee = int.parse(m.group(1)!);
    final int? mois = m.group(2) == null ? null : int.parse(m.group(2)!);
    final int? jour = m.group(3) == null ? null : int.parse(m.group(3)!);
    if (mois != null && (mois < 1 || mois > 12)) return null;
    if (jour != null && (jour < 1 || jour > 31)) return null;
    return DateUnivers(annee: annee, mois: mois, jour: jour);
  }

  /// Table YAML (ordre de clés stable).
  Map<String, Object?> versYaml() => <String, Object?>{
    'calendrier': calendrier,
    'ere': ?ere,
    'annee': annee,
    if (precision == PrecisionDate.jour || precision == PrecisionDate.mois)
      'mois': ?mois,
    if (precision == PrecisionDate.jour) 'jour': ?jour,
    if (_precision != null && _precision != _precisionNaturelle)
      'precision': _precision.code,
  };

  PrecisionDate get _precisionNaturelle => jour != null && mois != null
      ? PrecisionDate.jour
      : (mois != null ? PrecisionDate.mois : PrecisionDate.annee);

  DateUnivers copier({
    String? calendrier,
    String? Function()? ere,
    int? annee,
    int? Function()? mois,
    int? Function()? jour,
    PrecisionDate? precision,
  }) => DateUnivers(
    calendrier: calendrier ?? this.calendrier,
    ere: ere == null ? this.ere : ere(),
    annee: annee ?? this.annee,
    mois: mois == null ? this.mois : mois(),
    jour: jour == null ? this.jour : jour(),
    precision: precision ?? _precision,
  );

  @override
  bool operator ==(Object other) =>
      other is DateUnivers &&
      other.calendrier == calendrier &&
      other.ere == ere &&
      other.annee == annee &&
      other.mois == mois &&
      other.jour == jour &&
      other.precision == precision;

  @override
  int get hashCode =>
      Object.hash(calendrier, ere, annee, mois, jour, precision);

  @override
  String toString() =>
      'DateUnivers($calendrier ${ere ?? ''} $annee-${mois ?? '?'}-'
      '${jour ?? '?'} ${precision.code})';
}
