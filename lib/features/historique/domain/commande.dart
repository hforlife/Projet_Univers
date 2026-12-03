import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/entites/application/edition_groupee.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';

/// Services du coffre ouvert, fournis au moment d'annuler ou de rétablir.
typedef ServicesCommande = ({
  EntiteService entites,
  RenommageService? renommage,
});

/// Effet d'une annulation ou d'un rétablissement sur le chemin d'une
/// fiche, pour mettre à jour les onglets ouverts : `nouveau` est `null` si la
/// fiche a disparu (remise à la corbeille).
typedef ChangementChemin = ({String ancien, String? nouveau});

/// Action annulable (patron Commande). L'action est déjà FAITE quand la
/// commande entre dans l'historique ; [annuler] la défait, [refaire] la
/// refait. Une commande garde l'état nécessaire (chemin courant, élément
/// de corbeille) d'un aller-retour à l'autre.
sealed class Commande {
  /// Nom de l'action, pour les menus (« suppression de « Awa » »).
  String libelle(AppLocalizations l10n);

  Future<Result<ChangementChemin>> annuler(ServicesCommande s);
  Future<Result<ChangementChemin>> refaire(ServicesCommande s);
}

/// Lit la fiche [chemin] puis la met à la corbeille.
Future<Result<ElementCorbeille>> _jeter(
  ServicesCommande s,
  String chemin,
) async {
  final Result<Entite> lue = await s.entites.lire(chemin);
  switch (lue) {
    case Succes<Entite>(:final Entite valeur):
      final Result<ElementCorbeille?> r = await s.entites.supprimer(valeur);
      return switch (r) {
        Succes<ElementCorbeille?>(valeur: final ElementCorbeille e) =>
          Succes<ElementCorbeille>(e),
        Succes<ElementCorbeille?>() => Echec<ElementCorbeille>(
          EchecFichier(message: 'Fiche sans fichier.', chemin: chemin),
        ),
        Echec<ElementCorbeille?>(:final Failure failure) =>
          Echec<ElementCorbeille>(failure),
      };
    case Echec<Entite>(:final Failure failure):
      return Echec<ElementCorbeille>(failure);
  }
}

/// Une fiche a été créée : l'annuler la met à la corbeille.
final class CommandeCreation extends Commande {
  new(this.chemin, this.titre);

  String chemin;
  final String titre;
  String? _idCorbeille;

  @override
  String libelle(AppLocalizations l10n) => l10n.actionCreationFiche(titre);

  @override
  Future<Result<ChangementChemin>> annuler(ServicesCommande s) async =>
      (await _jeter(s, chemin)).map((ElementCorbeille e) {
        _idCorbeille = e.id;
        return (ancien: chemin, nouveau: null);
      });

  @override
  Future<Result<ChangementChemin>> refaire(ServicesCommande s) async {
    final String? id = _idCorbeille;
    if (id == null) {
      return Echec<ChangementChemin>(
        EchecFichier(message: 'Rien à rétablir.', chemin: chemin),
      );
    }
    return (await s.entites.restaurer(id)).map((Entite e) {
      final String ancien = chemin;
      chemin = e.chemin!;
      _idCorbeille = null;
      return (ancien: ancien, nouveau: chemin);
    });
  }
}

/// Une fiche a été mise à la corbeille : l'annuler la restaure.
final class CommandeSuppression extends Commande {
  new(ElementCorbeille element)
    : _idCorbeille = element.id,
      chemin = element.chemin,
      titre = element.titre;

  String chemin;
  final String titre;
  String? _idCorbeille;

  @override
  String libelle(AppLocalizations l10n) => l10n.actionSuppressionFiche(titre);

  @override
  Future<Result<ChangementChemin>> annuler(ServicesCommande s) async {
    final String? id = _idCorbeille;
    if (id == null) {
      return Echec<ChangementChemin>(
        EchecFichier(message: 'Rien à restaurer.', chemin: chemin),
      );
    }
    return (await s.entites.restaurer(id)).map((Entite e) {
      final String ancien = chemin;
      chemin = e.chemin!;
      _idCorbeille = null;
      return (ancien: ancien, nouveau: chemin);
    });
  }

  @override
  Future<Result<ChangementChemin>> refaire(ServicesCommande s) async =>
      (await _jeter(s, chemin)).map((ElementCorbeille e) {
        _idCorbeille = e.id;
        return (ancien: chemin, nouveau: null);
      });
}

/// Une fiche a changé de dossier.
final class CommandeDeplacement extends Commande {
  new({required this.avant, required this.apres, required this.titre});

  String avant;
  String apres;
  final String titre;

  @override
  String libelle(AppLocalizations l10n) => l10n.actionDeplacementFiche(titre);

  /// Déplace la fiche [de] dans le dossier de [vers] ; renvoie son
  /// nouveau chemin.
  static Future<Result<String>> _deplacer(
    ServicesCommande s,
    String de,
    String vers,
  ) async {
    final Result<Entite> lue = await s.entites.lire(de);
    final Result<Entite> r = await lue.flatMapAsync(
      (Entite e) => s.entites.deplacer(e, p.posix.dirname(vers)),
    );
    return r.map((Entite e) => e.chemin!);
  }

  @override
  Future<Result<ChangementChemin>> annuler(ServicesCommande s) async =>
      (await _deplacer(s, apres, avant)).map((String c) {
        final String ancien = apres;
        avant = c;
        return (ancien: ancien, nouveau: c);
      });

  @override
  Future<Result<ChangementChemin>> refaire(ServicesCommande s) async =>
      (await _deplacer(s, avant, apres)).map((String c) {
        final String ancien = avant;
        apres = c;
        return (ancien: ancien, nouveau: c);
      });
}

/// Une fiche a été renommée (et les liens vers elle réécrits).
final class CommandeRenommage extends Commande {
  new({
    required this.chemin,
    required this.ancienTitre,
    required this.nouveauTitre,
  });

  /// Chemin courant de la fiche.
  String chemin;
  final String ancienTitre;
  final String nouveauTitre;

  @override
  String libelle(AppLocalizations l10n) =>
      l10n.actionRenommageFiche(ancienTitre);

  Future<Result<ChangementChemin>> _renommer(
    ServicesCommande s,
    String titre,
  ) async {
    final RenommageService? renommage = s.renommage;
    if (renommage == null) {
      return Echec<ChangementChemin>(
        EchecFichier(message: 'Aucun univers ouvert.', chemin: chemin),
      );
    }
    final Result<Entite> lue = await s.entites.lire(chemin);
    final Result<ResultatRenommage> r = await lue.flatMapAsync(
      (Entite e) => renommage.renommer(e, titre),
    );
    return r.map((ResultatRenommage v) {
      final String ancien = chemin;
      chemin = v.fiche.chemin!;
      return (ancien: ancien, nouveau: chemin);
    });
  }

  @override
  Future<Result<ChangementChemin>> annuler(ServicesCommande s) =>
      _renommer(s, ancienTitre);

  @override
  Future<Result<ChangementChemin>> refaire(ServicesCommande s) =>
      _renommer(s, nouveauTitre);
}

/// Plusieurs fiches modifiées d'un coup (tableau des fiches).
final class CommandeEditionGroupee extends Commande {
  new(this.changements);

  final List<ChangementFiche> changements;

  @override
  String libelle(AppLocalizations l10n) =>
      l10n.actionEditionGroupee(changements.length);

  Future<Result<ChangementChemin>> _appliquer(
    ServicesCommande s, {
    required bool inverse,
  }) async {
    final Result<List<ChangementFiche>> r = await EditionGroupee(s.entites)
        .appliquer(changements, inverse: inverse);
    // Aucun chemin ne change.
    final String c = changements.isEmpty ? '' : changements.first.chemin;
    return r.map((_) => (ancien: c, nouveau: c));
  }

  @override
  Future<Result<ChangementChemin>> annuler(ServicesCommande s) =>
      _appliquer(s, inverse: true);

  @override
  Future<Result<ChangementChemin>> refaire(ServicesCommande s) =>
      _appliquer(s, inverse: false);
}
