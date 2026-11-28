import 'dart:io';

import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:ulid/ulid.dart';

/// Bilan de l'adoption des notes d'un coffre.
typedef BilanAdoption = ({
  /// Notes `.md` trouvées.
  int notes,

  /// Notes réécrites (identifiant et/ou type ajoutés).
  int modifiees,

  /// Identifiants ajoutés (notes qui n'en avaient pas).
  int identifiantsAjoutes,

  /// Identifiants REMPLACÉS : déjà pris par une autre note (doublon).
  int identifiantsRemplaces,

  /// Type déduit puis écrit, par code de type.
  Map<String, int> typesDeduits,

  /// Liens `[[…]]` trouvés dans les notes (aucun n'est modifié).
  int liens,

  /// Notes laissées telles quelles : en-tête YAML invalide ou fichier
  /// illisible (chemins relatifs).
  List<String> illisibles,
});

/// Prépare des notes venues d'ailleurs (Obsidian) pour l'index :
///
/// - ajoute un `id:` ULID aux notes qui n'en ont pas (ou dont l'id est
///   déjà pris par une autre note) ;
/// - ajoute un `type:` déduit (dossier, tags, sinon « note ») aux notes
///   qui n'en ont pas ;
/// - NE TOUCHE À RIEN D'AUTRE : les autres clés du front-matter gardent
///   leur forme et leurs commentaires, le corps (et donc chaque lien) est
///   gardé octet pour octet, BOM et fins de ligne compris.
///
/// Une note dont le `type:` est inconnu le garde : le registre la range
/// alors d'après son dossier, sans modifier le fichier. Relancer
/// l'adoption ne change plus rien.
class AdoptionNotes {
  const new(this.registre, {this.ecrire = EcritureAtomique.ecrireTexte});

  final RegistreTypes registre;

  /// Écriture d'un fichier (atomique par défaut).
  final Future<void> Function(String chemin, String texte) ecrire;

  Future<BilanAdoption> adopter(EntiteRepository depot) async {
    final List<String> chemins = depot.listerFiches();
    final List<String> illisibles = <String>[];
    final List<(String, Entite, String)> lues = <(String, Entite, String)>[];
    int liens = 0;

    for (final String chemin in chemins) {
      final String texte;
      try {
        texte = await File(depot.absolu(chemin)).readAsString();
      } on FileSystemException {
        illisibles.add(chemin);
        continue;
      } on FormatException {
        illisibles.add(chemin); // Pas en UTF-8.
        continue;
      }
      liens += Wikilien.extraire(texte).length;
      switch (SerialiseurFiche.lire(texte, chemin: chemin)) {
        case Succes<Entite>(:final Entite valeur):
          lues.add((chemin, valeur, texte));
        case Echec<Entite>():
          illisibles.add(chemin);
      }
    }

    // Identifiants déjà présents : le premier (ordre des chemins) garde
    // le sien, les doublons en reçoivent un nouveau.
    final Set<String> pris = <String>{};
    int ajoutes = 0;
    int remplaces = 0;
    int modifiees = 0;
    final Map<String, int> types = <String, int>{};

    for (final (String chemin, Entite e, String texte) in lues) {
      Entite adoptee = e;
      final String? id = e.id;
      if (id == null) {
        adoptee = adoptee.avecValeur(ClesFiche.id, Ulid().toBase32());
        ajoutes++;
      } else if (!pris.add(id)) {
        adoptee = adoptee.avecValeur(ClesFiche.id, Ulid().toBase32());
        remplaces++;
      }
      if (adoptee.id case final String nouveau) pris.add(nouveau);

      if (_sansValeur(e.donnees[ClesFiche.type])) {
        final String code = registre
            .typePourFiche(cheminRelatif: chemin, tags: e.tags)
            .code;
        adoptee = adoptee.avecValeur(ClesFiche.type, code);
        types[code] = (types[code] ?? 0) + 1;
      }
      if (identical(adoptee, e)) continue;
      final String nouveauTexte = SerialiseurFiche.ecrire(adoptee);
      if (nouveauTexte == texte) continue;
      await ecrire(depot.absolu(chemin), nouveauTexte);
      modifiees++;
    }

    return (
      notes: chemins.length,
      modifiees: modifiees,
      identifiantsAjoutes: ajoutes,
      identifiantsRemplaces: remplaces,
      typesDeduits: types,
      liens: liens,
      illisibles: illisibles,
    );
  }

  static bool _sansValeur(Object? v) =>
      v == null || (v is String && v.trim().isEmpty);
}
