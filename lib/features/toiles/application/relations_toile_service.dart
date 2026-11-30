import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';

/// Une flèche entre deux cartes de fiches qui devient (ou cesse d'être)
/// une relation typée, écrite dans le `.md` de la fiche de départ.
///
/// Comme toute écriture de fiche : fichier (écriture atomique) puis
/// index, dans `EntiteService.enregistrer` ; la relation apparaît donc
/// dans la fiche, dans le graphe et dans les rétroliens.
class RelationsToileService {
  const new(this.fiches);

  final EntiteService fiches;

  /// Ajoute la relation [type] de la fiche [source] vers [cible] (chemins
  /// relatifs). Sans effet si elle existe déjà.
  Future<Result<Entite>> creer({
    required String source,
    required String cible,
    required String type,
    String? libelle,
  }) async {
    final Result<Entite> lue = await fiches.lire(source);
    if (lue case Echec<Entite>(:final Failure failure)) {
      return Echec<Entite>(failure);
    }
    final Entite e = lue.valeurOuNull!;
    final Set<String> nomsCible = await _noms(cible);
    final bool existe = e.relations.any(
      (RelationFiche r) =>
          r.type == type && nomsCible.contains(Wikilien.cleCible(r.nomCible)),
    );
    if (existe) return Succes<Entite>(e);
    return await fiches.enregistrer(
      e.avecRelations(<RelationFiche>[
        ...e.relations,
        RelationFiche(
          type: type,
          // Lien par nom de fichier, comme Obsidian : sûr même si deux
          // fiches ont le même titre.
          cible: '[[${p.posix.basenameWithoutExtension(cible)}]]',
          libelle: libelle,
        ),
      ]),
    );
  }

  /// Retire de la fiche [source] les relations [type] vers [cible].
  Future<Result<Entite>> supprimer({
    required String source,
    required String cible,
    required String type,
  }) async {
    final Result<Entite> lue = await fiches.lire(source);
    if (lue case Echec<Entite>(:final Failure failure)) {
      return Echec<Entite>(failure);
    }
    final Entite e = lue.valeurOuNull!;
    final Set<String> nomsCible = await _noms(cible);
    final List<RelationFiche> restantes = <RelationFiche>[
      for (final RelationFiche r in e.relations)
        if (!(r.type == type &&
            nomsCible.contains(Wikilien.cleCible(r.nomCible))))
          r,
    ];
    if (restantes.length == e.relations.length) return Succes<Entite>(e);
    return await fiches.enregistrer(e.avecRelations(restantes));
  }

  /// Noms sous lesquels une relation peut viser la fiche [chemin] : nom
  /// de fichier, chemin, titre, alias (clés normalisées).
  Future<Set<String>> _noms(String chemin) async {
    final Entite? c = (await fiches.lire(chemin)).valeurOuNull;
    return <String>{
      Wikilien.cleCible(p.posix.basenameWithoutExtension(chemin)),
      ...Wikilien.clesChemin(chemin),
      if (c != null) Wikilien.cleCible(c.titre),
      if (c != null)
        for (final String a in c.alias) Wikilien.cleCible(a),
    };
  }
}
