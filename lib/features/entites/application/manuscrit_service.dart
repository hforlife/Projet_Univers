import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/compteur_mots.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/manuscrit/data/manuscrit_repository.dart';
import 'package:projet_univers/features/manuscrit/domain/statut_chapitre.dart';

/// Début de [corps] en texte simple (sans Markdown, titres ni crochets
/// des liens), coupé à [longueur] caractères.
String extraitTexte(String corps, int longueur) {
  final String texte = Wikilien.reecrireEnTexte(
    corps,
    (LienTrouve l) => l.integration ? '' : (l.alias ?? l.cible),
  ).$1;
  final String brut = texte
      .split('\n')
      .where((String l) => !l.trimLeft().startsWith('#'))
      .map((String l) => l.replaceFirst(RegExp(r'^\s*(>+|[-*+]|\d+\.)\s*'), ''))
      .where((String l) => l.trim().isNotEmpty)
      .join(' ')
      .replaceAll(RegExp(r'[*_`~]|!?\[([^\]]*)\]\([^)]*\)'), r'$1')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return brut.length <= longueur
      ? brut
      : '${brut.substring(0, longueur).trimRight()}…';
}

/// Un chapitre du manuscrit.
@immutable
class Chapitre {
  const new({required this.fiche, required this.mots});

  final Entite fiche;
  final int mots;

  String get titre => fiche.titre;
  String get chemin => fiche.chemin!;

  StatutChapitre get statut => StatutChapitre.de(fiche);

  /// Objectif de mots du chapitre, ou `null`.
  int? get objectif => objectifChapitre(fiche);

  /// Résumé du chapitre : champ `resume`, sinon début du texte sans
  /// Markdown (cartes du tableau de liège).
  String get resume {
    if (fiche.valeur(cleResume) case final String r when r.trim().isNotEmpty) {
      return r.trim();
    }
    return extraitTexte(fiche.corps, longueurResume);
  }

  static const String cleResume = 'resume';
  static const int longueurResume = 220;
}

/// Manuscrit simple : les fiches du dossier `Chapitres/`, dans l'ordre
/// du champ `ordre` du front-matter.
///
/// Un chapitre sans `ordre` (ajouté dans Obsidian) vient après les autres,
/// par nom de fichier : rien n'est réécrit tant que l'auteur ne réordonne
/// pas.
class ManuscritService {
  const new(this.fiches);

  final EntiteService fiches;

  static const String cleOrdre = 'ordre';
  static const String codeType = 'chapitre';

  /// Type des chapitres (rangés dans `Chapitres/`).
  static const TypeFiche typeChapitre = TypeFiche(
    code: codeType,
    dossier: StructureCoffre.dossierChapitres,
    champs: <Never>[],
    libelle: 'Chapitre',
  );

  /// Chapitres dans l'ordre du manuscrit.
  Future<Result<List<Chapitre>>> lister() async {
    final List<Chapitre> chapitres = <Chapitre>[];
    for (final String c in fiches.depot.listerFiches()) {
      if (p.posix.split(c).first != StructureCoffre.dossierChapitres) continue;
      final Result<Entite> r = await fiches.lire(c);
      switch (r) {
        case Succes<Entite>(:final Entite valeur):
          chapitres.add(
            Chapitre(fiche: valeur, mots: CompteurMots.compter(valeur.corps)),
          );
        case Echec<Entite>(:final Failure failure):
          return Echec<List<Chapitre>>(failure);
      }
    }
    return Succes<List<Chapitre>>(chapitres..sort(_comparer));
  }

  static num? ordreDe(Entite e) => switch (e.valeur(cleOrdre)) {
    final num n => n,
    final String s => num.tryParse(s),
    _ => null,
  };

  static int _comparer(Chapitre a, Chapitre b) {
    final num? oa = ordreDe(a.fiche);
    final num? ob = ordreDe(b.fiche);
    if (oa != null && ob != null && oa != ob) return oa.compareTo(ob);
    if (oa != null && ob == null) return -1;
    if (oa == null && ob != null) return 1;
    return a.chemin.compareTo(b.chemin);
  }

  /// Crée un chapitre à la fin du manuscrit.
  Future<Result<Entite>> creer(String titre, List<Chapitre> actuels) async {
    final Result<Entite> r = await fiches.creer(
      type: typeChapitre,
      titre: titre,
    );
    if (r case Succes<Entite>(:final Entite valeur)) {
      return await fiches.enregistrer(
        valeur.avecValeur(cleOrdre, _ordreSuivant(actuels)),
      );
    }
    return r;
  }

  static int _ordreSuivant(List<Chapitre> chapitres) {
    num max = 0;
    for (final Chapitre c in chapitres) {
      final num? o = ordreDe(c.fiche);
      if (o != null && o > max) max = o;
    }
    return max.floor() + 1;
  }

  /// Réglages, journal d'écriture et versions (`.univers/`).
  ManuscritRepository get donnees => ManuscritRepository(fiches.depot.racine);

  /// Change le statut et/ou l'objectif d'un chapitre.
  Future<Result<Chapitre>> modifier(
    Chapitre c, {
    StatutChapitre? statut,
    int? Function()? objectif,
  }) async {
    Entite f = c.fiche;
    if (statut != null) f = f.avecValeur(StatutChapitre.cle, statut.name);
    if (objectif != null) f = f.avecValeur(cleObjectifChapitre, objectif());
    final Result<Entite> r = await fiches.enregistrer(f);
    return r.map((Entite e) => Chapitre(fiche: e, mots: c.mots));
  }

  /// Le journal d'écriture prend acte du manuscrit tel qu'il est (texte
  /// écrit dans Obsidian, chapitres ajoutés ou supprimés).
  Future<Result<EtatManuscrit>> synchroniserJournal(List<Chapitre> c) =>
      donnees.synchroniser(<String, int>{
        for (final Chapitre x in c) x.chemin: x.mots,
      });

  /// Enregistre l'ordre [nouvelOrdre] (1, 2, 3…) ; seuls les chapitres
  /// dont le numéro change sont réécrits.
  Future<Result<List<Chapitre>>> reordonner(List<Chapitre> nouvelOrdre) async {
    final List<Chapitre> resultat = <Chapitre>[];
    for (int i = 0; i < nouvelOrdre.length; i++) {
      final Chapitre c = nouvelOrdre[i];
      final int ordre = i + 1;
      if (ordreDe(c.fiche) == ordre) {
        resultat.add(c);
        continue;
      }
      final Result<Entite> r = await fiches.enregistrer(
        c.fiche.avecValeur(cleOrdre, ordre),
      );
      switch (r) {
        case Succes<Entite>(:final Entite valeur):
          resultat.add(Chapitre(fiche: valeur, mots: c.mots));
        case Echec<Entite>(:final Failure failure):
          return Echec<List<Chapitre>>(failure);
      }
    }
    return Succes<List<Chapitre>>(resultat);
  }
}
