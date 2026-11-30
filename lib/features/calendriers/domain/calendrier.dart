import 'package:flutter/foundation.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';

/// Une ère d'un calendrier (« Après l'Éclipse », « av. J.-C. »).
///
/// L'an 1 de l'ère commence au jour absolu [decalageJours]. Une ère
/// [decroissante] compte les années à rebours : son an 1 est l'année qui
/// PRÉCÈDE le jour [decalageJours] (comme « 1 av. J.-C. »).
@immutable
class Ere {
  const new({
    required this.code,
    required this.nom,
    this.abreviation = '',
    this.decalageJours = 0,
    this.decroissante = false,
  });

  /// Identifiant stable, écrit dans les fiches (`ere: ae`).
  final String code;
  final String nom;

  /// Affichée après l'année (« 1522 AE ») ; vide : rien n'est affiché.
  final String abreviation;
  final int decalageJours;
  final bool decroissante;

  static Ere? depuisJson(Object? brut) {
    if (brut is! Map<String, Object?>) return null;
    final Object? code = brut['code'];
    final Object? nom = brut['nom'];
    final Object? abr = brut['abreviation'];
    final Object? decalage = brut['decalage_jours'];
    if (code is! String || code.trim().isEmpty) return null;
    return Ere(
      code: code.trim(),
      nom: nom is String && nom.trim().isNotEmpty ? nom : code,
      abreviation: abr is String ? abr : '',
      decalageJours: decalage is num ? decalage.toInt() : 0,
      decroissante: brut['decroissante'] == true,
    );
  }

  Map<String, Object?> versJson() => <String, Object?>{
    'code': code,
    'nom': nom,
    'abreviation': abreviation,
    'decalage_jours': decalageJours,
    if (decroissante) 'decroissante': true,
  };

  @override
  bool operator ==(Object other) =>
      other is Ere &&
      other.code == code &&
      other.nom == nom &&
      other.abreviation == abreviation &&
      other.decalageJours == decalageJours &&
      other.decroissante == decroissante;

  @override
  int get hashCode =>
      Object.hash(code, nom, abreviation, decalageJours, decroissante);
}

/// Un mois : son nom et son nombre de jours (hors jour bissextile).
@immutable
class MoisCalendrier {
  const new(this.nom, this.jours);

  final String nom;
  final int jours;

  static MoisCalendrier? depuisJson(Object? brut) {
    if (brut is! Map<String, Object?>) return null;
    final Object? nom = brut['nom'];
    final Object? jours = brut['jours'];
    if (nom is! String || nom.trim().isEmpty) return null;
    if (jours is! num || jours < 1) return null;
    return MoisCalendrier(nom, jours.toInt());
  }

  Map<String, Object?> versJson() => <String, Object?>{
    'nom': nom,
    'jours': jours,
  };

  @override
  bool operator ==(Object other) =>
      other is MoisCalendrier && other.nom == nom && other.jours == jours;

  @override
  int get hashCode => Object.hash(nom, jours);
}

/// Années bissextiles, sur le modèle grégorien : une année divisible par
/// [tousLes] a un jour de plus au mois [mois], sauf si elle est divisible
/// par [saufTousLes], mais si elle l'est aussi par [maisTousLes].
///
/// Les années sont comptées comme l'astronomie (an 0 = 1 av. J.-C.).
@immutable
class RegleBissextile {
  const new({
    required this.mois,
    required this.tousLes,
    this.saufTousLes = 0,
    this.maisTousLes = 0,
  });

  /// Mois qui reçoit le jour en plus (1 = premier mois).
  final int mois;
  final int tousLes;

  /// 0 : pas d'exception.
  final int saufTousLes;
  final int maisTousLes;

  bool estBissextile(int annee) {
    if (annee % tousLes != 0) return false;
    if (saufTousLes == 0 || annee % saufTousLes != 0) return true;
    return maisTousLes != 0 && annee % maisTousLes == 0;
  }

  /// Nombre d'années bissextiles dans [a, b] (formule fermée).
  int compter(int a, int b) {
    if (a > b) return 0;
    int multiples(int p) => p == 0 ? 0 : _divEnt(b, p) - _divEnt(a - 1, p);
    return multiples(tousLes) - multiples(saufTousLes) + multiples(maisTousLes);
  }

  /// Jours bissextiles par an, en moyenne.
  double get moyenne =>
      1 / tousLes -
      (saufTousLes == 0 ? 0 : 1 / saufTousLes) +
      (maisTousLes == 0 ? 0 : 1 / maisTousLes);

  /// `null` si la règle est invalide (chaque exception doit être un
  /// multiple de la précédente, pour que le comptage reste exact).
  static RegleBissextile? depuisJson(Object? brut, int nombreMois) {
    if (brut is! Map<String, Object?>) return null;
    int lire(String cle) => switch (brut[cle]) {
      final num n => n.toInt(),
      _ => 0,
    };
    final RegleBissextile r = RegleBissextile(
      mois: lire('mois'),
      tousLes: lire('tous_les'),
      saufTousLes: lire('sauf_tous_les'),
      maisTousLes: lire('mais_tous_les'),
    );
    return r.estValide(nombreMois) ? r : null;
  }

  bool estValide(int nombreMois) =>
      mois >= 1 &&
      mois <= nombreMois &&
      tousLes >= 1 &&
      saufTousLes >= 0 &&
      maisTousLes >= 0 &&
      (saufTousLes == 0 || saufTousLes % tousLes == 0) &&
      (maisTousLes == 0 ||
          (saufTousLes != 0 && maisTousLes % saufTousLes == 0));

  Map<String, Object?> versJson() => <String, Object?>{
    'mois': mois,
    'tous_les': tousLes,
    if (saufTousLes != 0) 'sauf_tous_les': saufTousLes,
    if (maisTousLes != 0) 'mais_tous_les': maisTousLes,
  };

  @override
  bool operator ==(Object other) =>
      other is RegleBissextile &&
      other.mois == mois &&
      other.tousLes == tousLes &&
      other.saufTousLes == saufTousLes &&
      other.maisTousLes == maisTousLes;

  @override
  int get hashCode => Object.hash(mois, tousLes, saufTousLes, maisTousLes);
}

/// Position d'un jour dans un calendrier.
typedef JourCalendrier = ({Ere ere, int annee, int mois, int jour});

/// Un calendrier (inventé ou grégorien), stocké dans `config.json`.
///
/// Tous les calendriers partagent un même axe : le nombre de jours
/// ABSOLU (entier signé). Le jour absolu 0 est le 1er janvier de l'an 1
/// du calendrier grégorien ; les ères d'un calendrier inventé se placent
/// sur cet axe par leur [Ere.decalageJours].
@immutable
class Calendrier {
  const new({
    required this.code,
    required this.nom,
    required this.mois,
    required this.eres,
    this.joursParSemaine = 7,
    this.bissextile,
  });

  final String code;
  final String nom;
  final List<MoisCalendrier> mois;
  final List<Ere> eres;
  final int joursParSemaine;
  final RegleBissextile? bissextile;

  static const String codeGregorien = 'gregorien';

  /// Calendrier grégorien proleptique, fourni par défaut.
  static const Calendrier gregorien = Calendrier(
    code: codeGregorien,
    nom: 'Grégorien',
    mois: <MoisCalendrier>[
      MoisCalendrier('janvier', 31),
      MoisCalendrier('février', 28),
      MoisCalendrier('mars', 31),
      MoisCalendrier('avril', 30),
      MoisCalendrier('mai', 31),
      MoisCalendrier('juin', 30),
      MoisCalendrier('juillet', 31),
      MoisCalendrier('août', 31),
      MoisCalendrier('septembre', 30),
      MoisCalendrier('octobre', 31),
      MoisCalendrier('novembre', 30),
      MoisCalendrier('décembre', 31),
    ],
    eres: <Ere>[
      Ere(code: 'apr_jc', nom: 'Après Jésus-Christ'),
      Ere(
        code: 'av_jc',
        nom: 'Avant Jésus-Christ',
        abreviation: 'av. J.-C.',
        decroissante: true,
      ),
    ],
    bissextile: RegleBissextile(
      mois: 2,
      tousLes: 4,
      saufTousLes: 100,
      maisTousLes: 400,
    ),
  );

  /// Jours d'une année ordinaire.
  int get joursParAn => mois.fold(0, (int s, MoisCalendrier m) => s + m.jours);

  /// Ère principale : la première de la liste.
  Ere get ereParDefaut => eres.first;

  Ere? ere(String? code) {
    if (code == null) return null;
    for (final Ere e in eres) {
      if (e.code == code) return e;
    }
    final String c = code.toLowerCase();
    for (final Ere e in eres) {
      if (e.code.toLowerCase() == c || e.abreviation.toLowerCase() == c) {
        return e;
      }
    }
    return null;
  }

  bool estBissextile(int anneeAstro) =>
      bissextile?.estBissextile(anneeAstro) ?? false;

  int joursDansAnnee(int anneeAstro) =>
      joursParAn + (estBissextile(anneeAstro) ? 1 : 0);

  /// Jours du mois [m] (1 = premier) de l'année [anneeAstro].
  int joursDansMois(int anneeAstro, int m) =>
      mois[m - 1].jours +
      (bissextile != null && bissextile!.mois == m && estBissextile(anneeAstro)
          ? 1
          : 0);

  /// Année « astronomique » de l'ère (an 1 = première année après le
  /// décalage, an 0 = celle d'avant, puis -1…).
  static int anneeAstro(Ere ere, int annee) =>
      ere.decroissante ? 1 - annee : annee;

  /// Jours entre le début de l'an 1 et le début de l'an [y] (négatif
  /// avant l'an 1).
  int debutAnnee(int y) {
    final RegleBissextile? b = bissextile;
    if (y >= 1) return (y - 1) * joursParAn + (b?.compter(1, y - 1) ?? 0);
    return -((1 - y) * joursParAn + (b?.compter(y, 0) ?? 0));
  }

  int _debutMois(int y, int m) {
    int n = 0;
    for (int i = 1; i < m; i++) {
      n += joursDansMois(y, i);
    }
    return n;
  }

  /// Jour absolu du [jour] du [moisNum] de l'[annee] de l'[ere].
  int versJours(Ere ere, int annee, int moisNum, int jour) {
    final int y = anneeAstro(ere, annee);
    return ere.decalageJours +
        debutAnnee(y) +
        _debutMois(y, moisNum) +
        jour -
        1;
  }

  /// Ère dans laquelle afficher le jour absolu [abs] : la dernière ère
  /// croissante commencée ; avant toutes, une ère décroissante s'il y en
  /// a une, sinon la première ère (années négatives).
  Ere ereAuJour(int abs) {
    Ere? meilleure;
    for (final Ere e in eres) {
      if (e.decroissante || e.decalageJours > abs) continue;
      if (meilleure == null || e.decalageJours > meilleure.decalageJours) {
        meilleure = e;
      }
    }
    if (meilleure != null) return meilleure;
    Ere? avant;
    for (final Ere e in eres) {
      if (!e.decroissante) continue;
      if (avant == null || e.decalageJours < avant.decalageJours) avant = e;
    }
    return avant ?? ereParDefaut;
  }

  /// Date du jour absolu [abs], dans l'[ere] donnée ou celle de
  /// [ereAuJour].
  JourCalendrier depuisJours(int abs, {Ere? ere}) {
    final Ere e = ere ?? ereAuJour(abs);
    final int d = abs - e.decalageJours;
    final double moyenne = joursParAn + (bissextile?.moyenne ?? 0);
    int y = (d / moyenne).floor() + 1;
    while (debutAnnee(y) > d) {
      y--;
    }
    while (debutAnnee(y + 1) <= d) {
      y++;
    }
    int reste = d - debutAnnee(y);
    int m = 1;
    while (m < mois.length && reste >= joursDansMois(y, m)) {
      reste -= joursDansMois(y, m);
      m++;
    }
    return (
      ere: e,
      annee: e.decroissante ? 1 - y : y,
      mois: m,
      jour: reste + 1,
    );
  }

  /// Jour de la semaine (0 = premier) du jour absolu [abs].
  int jourSemaine(int abs) => abs % joursParSemaine;

  // --- JSON (config.json) ------------------------------------------------

  /// `null` si l'entrée est invalide (elle reste dans le fichier).
  static Calendrier? depuisJson(Object? brut) {
    if (brut is! Map<String, Object?>) return null;
    final Object? code = brut['code'];
    final Object? nom = brut['nom'];
    final Object? mois = brut['mois'];
    final Object? eres = brut['eres'];
    final Object? semaine = brut['jours_par_semaine'];
    if (code is! String || !DefinitionChamp.formeCle.hasMatch(code)) {
      return null;
    }
    if (mois is! List<Object?>) return null;
    final List<MoisCalendrier> listeMois = <MoisCalendrier>[
      for (final Object? m in mois) ?MoisCalendrier.depuisJson(m),
    ];
    if (listeMois.isEmpty || listeMois.length != mois.length) return null;
    final List<Ere> listeEres = <Ere>[];
    if (eres is List<Object?>) {
      for (final Object? e in eres) {
        final Ere? ere = Ere.depuisJson(e);
        if (ere != null && listeEres.every((Ere x) => x.code != ere.code)) {
          listeEres.add(ere);
        }
      }
    }
    return Calendrier(
      code: code,
      nom: nom is String && nom.trim().isNotEmpty ? nom : code,
      mois: listeMois,
      eres: listeEres.isEmpty
          ? const <Ere>[Ere(code: 'ere', nom: 'Ère')]
          : listeEres,
      joursParSemaine: semaine is num && semaine >= 1 ? semaine.toInt() : 7,
      bissextile: RegleBissextile.depuisJson(
        brut['bissextile'],
        listeMois.length,
      ),
    );
  }

  Map<String, Object?> versJson() => <String, Object?>{
    'code': code,
    'nom': nom,
    'jours_par_semaine': joursParSemaine,
    'mois': <Object?>[for (final MoisCalendrier m in mois) m.versJson()],
    'eres': <Object?>[for (final Ere e in eres) e.versJson()],
    if (bissextile case final RegleBissextile b) 'bissextile': b.versJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is Calendrier &&
      other.code == code &&
      other.nom == nom &&
      other.joursParSemaine == joursParSemaine &&
      other.bissextile == bissextile &&
      listEquals(other.mois, mois) &&
      listEquals(other.eres, eres);

  @override
  int get hashCode => Object.hash(
    code,
    nom,
    joursParSemaine,
    bissextile,
    Object.hashAll(mois),
    Object.hashAll(eres),
  );

  @override
  String toString() => 'Calendrier($code)';
}

/// Division entière arrondie vers le bas (aussi pour les négatifs ;
/// [b] > 0).
int _divEnt(int a, int b) {
  final int q = a ~/ b;
  return a < 0 && a % b != 0 ? q - 1 : q;
}
