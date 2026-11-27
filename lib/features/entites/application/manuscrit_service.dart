import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/compteur_mots.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Un chapitre du manuscrit.
@immutable
class Chapitre {
  const new({required this.fiche, required this.mots});

  final Entite fiche;
  final int mots;

  String get titre => fiche.titre;
  String get chemin => fiche.chemin!;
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
