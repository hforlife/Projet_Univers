import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Réglages du manuscrit : page de titre des exports et objectifs.
@immutable
class ReglagesManuscrit {
  const new({
    this.titre,
    this.sousTitre,
    this.auteur,
    this.langue = 'fr',
    this.objectifJour,
    this.objectifTome,
  });

  factory depuisJson(Map<String, Object?> j) => ReglagesManuscrit(
    titre: _texte(j['titre']),
    sousTitre: _texte(j['sousTitre']),
    auteur: _texte(j['auteur']),
    langue: _texte(j['langue']) ?? 'fr',
    objectifJour: _entier(j['objectifJour']),
    objectifTome: _entier(j['objectifTome']),
  );

  /// Titre du livre ; `null` : nom de l'univers.
  final String? titre;
  final String? sousTitre;
  final String? auteur;

  /// Langue du texte (code BCP 47 : `fr`, `en`…), pour l'EPUB.
  final String langue;

  /// Mots à écrire par jour.
  final int? objectifJour;

  /// Mots visés pour tout le manuscrit (le tome).
  final int? objectifTome;

  ReglagesManuscrit copier({
    String? Function()? titre,
    String? Function()? sousTitre,
    String? Function()? auteur,
    String? langue,
    int? Function()? objectifJour,
    int? Function()? objectifTome,
  }) => ReglagesManuscrit(
    titre: titre == null ? this.titre : titre(),
    sousTitre: sousTitre == null ? this.sousTitre : sousTitre(),
    auteur: auteur == null ? this.auteur : auteur(),
    langue: langue ?? this.langue,
    objectifJour: objectifJour == null ? this.objectifJour : objectifJour(),
    objectifTome: objectifTome == null ? this.objectifTome : objectifTome(),
  );

  Map<String, Object?> versJson() => <String, Object?>{
    'titre': ?titre,
    'sousTitre': ?sousTitre,
    'auteur': ?auteur,
    'langue': langue,
    'objectifJour': ?objectifJour,
    'objectifTome': ?objectifTome,
  };

  static String? _texte(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static int? _entier(Object? v) => switch (v) {
    final int n when n > 0 => n,
    final num n when n > 0 => n.round(),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is ReglagesManuscrit &&
      other.titre == titre &&
      other.sousTitre == sousTitre &&
      other.auteur == auteur &&
      other.langue == langue &&
      other.objectifJour == objectifJour &&
      other.objectifTome == objectifTome;

  @override
  int get hashCode =>
      Object.hash(titre, sousTitre, auteur, langue, objectifJour, objectifTome);
}

/// Mots écrits un jour donné.
typedef MotsDuJour = ({DateTime jour, int mots});

/// Journal d'écriture : mots connus de chaque chapitre et mots écrits
/// (solde net) par jour.
///
/// Chaque enregistrement d'un chapitre ajoute au jour la différence de
/// mots ; une synchronisation (chapitres modifiés dans Obsidian, ajoutés,
/// supprimés) ajoute la différence du total. Un jour où l'on a surtout
/// coupé compte zéro mot écrit, jamais un nombre négatif.
@immutable
class JournalEcriture {
  const new({
    this.mots = const <String, int>{},
    this.jours = const <String, int>{},
    this.initialise = false,
  });

  factory depuisJson(Map<String, Object?> j) => JournalEcriture(
    mots: <String, int>{
      if (j['mots'] case final Map<String, Object?> m)
        for (final MapEntry<String, Object?> e in m.entries)
          if (e.value case final int n) e.key: n,
    },
    jours: <String, int>{
      if (j['jours'] case final Map<String, Object?> m)
        for (final MapEntry<String, Object?> e in m.entries)
          if (e.value case final int n) e.key: n,
    },
    initialise: j['mots'] is Map<String, Object?>,
  );

  /// Jours gardés dans le journal.
  static const int joursGardes = 400;

  /// Mots de chaque chapitre (chemin → mots), au dernier passage.
  final Map<String, int> mots;

  /// Jour (`AAAA-MM-JJ`) → solde de mots écrits ce jour-là.
  final Map<String, int> jours;

  /// Faux tant que le journal n'a jamais vu le manuscrit : le premier
  /// passage pose le point de départ sans rien compter.
  final bool initialise;

  int get total => mots.values.fold<int>(0, (int a, int b) => a + b);

  static String cleJour(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Un chapitre enregistré : [avant] mots avant la modification (si le
  /// journal ne le connaît pas encore), [apres] mots maintenant.
  JournalEcriture chapitre(
    String chemin, {
    required int avant,
    required int apres,
    required DateTime date,
    String? ancienChemin,
  }) {
    final Map<String, int> m = <String, int>{...mots};
    final int connu = m.remove(ancienChemin) ?? m[chemin] ?? avant;
    m[chemin] = apres;
    return _avec(m, apres - connu, date);
  }

  /// Le manuscrit tel qu'il est ([actuels] : chemin → mots).
  JournalEcriture synchroniser(Map<String, int> actuels, DateTime date) {
    if (!initialise) {
      return JournalEcriture(
        mots: Map<String, int>.of(actuels),
        jours: jours,
        initialise: true,
      );
    }
    final int nouveau = actuels.values.fold<int>(0, (int a, int b) => a + b);
    if (nouveau == total && mapEquals(actuels, mots)) return this;
    return _avec(Map<String, int>.of(actuels), nouveau - total, date);
  }

  JournalEcriture _avec(Map<String, int> m, int ecart, DateTime date) {
    final SplayTreeMap<String, int> j = SplayTreeMap<String, int>.of(jours);
    if (ecart != 0) {
      final String cle = cleJour(date);
      j[cle] = (j[cle] ?? 0) + ecart;
    }
    // Ne garde que les derniers jours.
    while (j.length > joursGardes) {
      j.remove(j.firstKey());
    }
    return JournalEcriture(mots: m, jours: j, initialise: true);
  }

  /// Mots écrits le jour de [date] (jamais négatif).
  int motsDuJour(DateTime date) => math.max(0, jours[cleJour(date)] ?? 0);

  /// Les [n] derniers jours jusqu'à [aujourdhui] compris, du plus ancien
  /// au plus récent.
  List<MotsDuJour> derniersJours(DateTime aujourdhui, int n) {
    final DateTime j0 = DateTime(
      aujourdhui.year,
      aujourdhui.month,
      aujourdhui.day,
    );
    return <MotsDuJour>[
      for (int i = n - 1; i >= 0; i--)
        if (DateTime(j0.year, j0.month, j0.day - i) case final DateTime d)
          (jour: d, mots: motsDuJour(d)),
    ];
  }

  /// Série : jours consécutifs où l'on a écrit (au moins [objectif] mots
  /// s'il y en a un), jusqu'à aujourd'hui ou hier (la journée n'est pas
  /// finie : la série n'est pas perdue avant demain).
  int serie(DateTime aujourdhui, {int? objectif}) {
    final int seuil = math.max(1, objectif ?? 1);
    DateTime j = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
    if (motsDuJour(j) < seuil) j = DateTime(j.year, j.month, j.day - 1);
    int n = 0;
    while (motsDuJour(j) >= seuil) {
      n++;
      j = DateTime(j.year, j.month, j.day - 1);
    }
    return n;
  }

  /// Moyenne des mots écrits par jour d'écriture sur les [n] derniers
  /// jours (0 si aucun).
  int moyenne(DateTime aujourdhui, int n) {
    final List<int> ecrits = <int>[
      for (final MotsDuJour j in derniersJours(aujourdhui, n))
        if (j.mots > 0) j.mots,
    ];
    if (ecrits.isEmpty) return 0;
    return (ecrits.fold<int>(0, (int a, int b) => a + b) / ecrits.length)
        .round();
  }

  Map<String, Object?> versJson() => <String, Object?>{
    'mots': mots,
    'jours': jours,
  };

  @override
  bool operator ==(Object other) =>
      other is JournalEcriture &&
      other.initialise == initialise &&
      mapEquals(other.mots, mots) &&
      mapEquals(other.jours, jours);

  @override
  int get hashCode => Object.hash(
    initialise,
    Object.hashAllUnordered(mots.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(jours.entries.map((e) => (e.key, e.value))),
  );
}
