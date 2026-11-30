import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/export/data/generateur_pdf.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';

/// Textes traduits dont a besoin l'export (fournis par l'interface).
typedef LibellesPdf = ({
  String type,
  String alias,
  String relations,
  String tags,
  String oui,
  String non,
  String Function(DefinitionChamp champ) champ,
  String Function(String valeur) option,
  String Function(String code) relation,
});

/// Fiche → [DocumentFiche] : valeurs mises en texte, images lues.
///
/// Rien n'est perdu : les champs du type viennent d'abord, dans l'ordre
/// du schéma, puis toutes les autres clés du front-matter (clés
/// Obsidian, champs écrits à la main) sous leur nom.
abstract final class PreparationPdf {
  /// Clés affichées autrement (titre, sous-titre, sections dédiées) ou
  /// techniques.
  static const Set<String> _horsTableau = <String>{
    ClesFiche.id,
    ClesFiche.type,
    ClesFiche.titre,
    ClesFiche.alias,
    ClesFiche.aliasObsidian,
    ClesFiche.tags,
    ClesFiche.relations,
    ClesFiche.image,
    ClesFiche.galerie,
  };

  static DocumentFiche preparer({
    required Entite fiche,
    required TypeFiche type,
    required LibellesPdf libelles,
    required EntiteRepository depot,
    String pied = '',
    CatalogueCalendriers calendriers = CatalogueCalendriers.defaut,
  }) {
    final List<(String, String)> champs = <(String, String)>[
      if (fiche.alias.isNotEmpty) (libelles.alias, fiche.alias.join(', ')),
    ];
    final Set<String> vus = <String>{};
    for (final DefinitionChamp c in type.champs) {
      vus.add(c.cle);
      final String texte = enTexte(
        fiche.valeur(c.cle),
        option: c.type == TypeChamp.choix ? libelles.option : null,
        ouiNon: (libelles.oui, libelles.non),
        date: calendriers.formaterValeur,
      );
      if (texte.isNotEmpty) champs.add((libelles.champ(c), texte));
    }
    for (final MapEntry<String, Object?> e in fiche.donnees.entries) {
      if (vus.contains(e.key) || _horsTableau.contains(e.key)) continue;
      final String texte = enTexte(
        e.value,
        ouiNon: (libelles.oui, libelles.non),
        date: calendriers.formaterValeur,
      );
      if (texte.isNotEmpty) champs.add((e.key, texte));
    }

    final ImagesCoffre images = ImagesCoffre(depot, fiche.chemin);
    final Map<String, Uint8List> citees = <String, Uint8List>{};
    for (final String cible in imagesCitees(fiche.corps)) {
      if (images.lire(cible) case final Uint8List octets) {
        citees[cible] = octets;
      }
    }

    return DocumentFiche(
      titre: fiche.titre,
      sousTitre: libelles.type,
      corps: fiche.corps,
      champs: champs,
      relations: <(String, String)>[
        for (final RelationFiche r in fiche.relations)
          (
            libelles.relation(r.type),
            <String>[
              r.nomCible,
              if (r.libelle case final String l when l.trim().isNotEmpty) l,
            ].join(' — '),
          ),
      ],
      tags: fiche.tags,
      couverture: fiche.image == null ? null : images.lire(fiche.image!),
      images: citees,
      pied: pied,
      libelleRelations: libelles.relations,
      libelleTags: libelles.tags,
    );
  }

  /// Valeur du front-matter en texte lisible : liens sans crochets,
  /// listes séparées par des virgules, tables en « clé : valeur ».
  static String enTexte(
    Object? v, {
    String Function(String)? option,
    (String, String) ouiNon = ('oui', 'non'),
    String? Function(Object? valeur)? date,
  }) => switch (v) {
    null => '',
    // Une date (table YAML) : son texte lisible, « 12 Lunemort 1522 ».
    final Map<String, Object?> m when date?.call(m) != null => date!(m)!,
    final String s when option != null => option(s.trim()),
    final String s => _sansCrochets(s.trim()),
    final bool b => b ? ouiNon.$1 : ouiNon.$2,
    final num n => '$n',
    final List<Object?> l =>
      l
          .map((Object? e) => enTexte(e, option: option, ouiNon: ouiNon))
          .where((String t) => t.isNotEmpty)
          .join(', '),
    final Map<String, Object?> m =>
      m.entries
          .map(
            (MapEntry<String, Object?> e) =>
                '${e.key} : ${enTexte(e.value, ouiNon: ouiNon)}',
          )
          .join(' ; '),
    _ => '$v',
  };

  static String _sansCrochets(String s) =>
      Wikilien.reecrireEnTexte(s, texteDuLien).$1;

  static final RegExp _imageMarkdown = RegExp(
    r'!\[[^\]\n]*\]\(\s*<?([^)>\n]+?)>?(?:\s+"[^"]*")?\s*\)',
  );

  /// Cibles des images du corps : `![[carte.png]]` et `![](Medias/x.png)`.
  static List<String> imagesCitees(String corps) => <String>{
    for (final LienTrouve l in Wikilien.extraire(corps))
      if (l.integration && Wikilien.visePieceJointe(l.cible)) l.cible,
    for (final RegExpMatch m in _imageMarkdown.allMatches(corps))
      if (!m[1]!.contains('://')) Uri.decodeFull(m[1]!.trim()),
  }.toList();
}

/// Retrouve une image citée par une fiche, comme Obsidian : chemin
/// depuis la racine, depuis le dossier de la fiche, dans `Medias/`,
/// sinon premier fichier du coffre portant ce nom.
class ImagesCoffre {
  new(this.depot, this.cheminFiche);

  final EntiteRepository depot;
  final String? cheminFiche;
  Map<String, String>? _parNom;

  /// Au-delà, l'image n'est pas intégrée (PDF raisonnable).
  static const int tailleMax = 15 * 1024 * 1024;

  Uint8List? lire(String cible) {
    final String c = cible.replaceAll(r'\', '/');
    final String dossierFiche = cheminFiche == null
        ? ''
        : p.posix.dirname(cheminFiche!);
    final List<String> candidats = <String>[
      c,
      if (dossierFiche != '.' && dossierFiche.isNotEmpty)
        p.posix.normalize(p.posix.join(dossierFiche, c)),
      p.posix.join('Medias', c),
      ?_index()[p.posix.basename(c).toLowerCase()],
    ];
    for (final String rel in candidats) {
      if (rel.startsWith('..')) continue;
      final File f = File(depot.absolu(rel));
      try {
        if (f.existsSync() && f.lengthSync() <= tailleMax) {
          return f.readAsBytesSync();
        }
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  /// Nom de fichier (minuscules) → chemin relatif, pour tout le coffre
  /// hors dossiers cachés. Construit à la première image introuvable.
  Map<String, String> _index() {
    final Map<String, String>? deja = _parNom;
    if (deja != null) return deja;
    final Map<String, String> index = <String, String>{};
    void parcourir(Directory d) {
      for (final FileSystemEntity e in d.listSync(followLinks: false)) {
        final String nom = p.basename(e.path);
        if (nom.startsWith('.')) continue;
        if (e is Directory) {
          parcourir(e);
        } else if (e is File) {
          index.putIfAbsent(nom.toLowerCase(), () => depot.relatif(e.path));
        }
      }
    }

    final Directory racine = Directory(depot.racine);
    if (racine.existsSync()) parcourir(racine);
    return _parNom = index;
  }
}
