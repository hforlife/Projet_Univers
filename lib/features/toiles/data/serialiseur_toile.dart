import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Fichier `.canvas` (JSON Canvas 1.0) ↔ [Toile], SANS PERTE.
///
/// ## Lecture
/// Chaque nœud, chaque flèche et l'objet de premier niveau gardent leur
/// JSON d'origine. Une valeur connue mais invalide (`"x": "dix"`) est
/// notée et sera réécrite telle quelle.
///
/// ## Écriture
/// - toile inchangée → texte d'origine, octet pour octet ;
/// - sinon, chaque objet repart de son JSON d'origine : seules les clés
///   connues sont mises à jour, À LEUR PLACE ; les clés inconnues restent
///   où elles étaient ; les nouvelles clés s'ajoutent à la fin ;
/// - mise en forme d'Obsidian : tabulations, un nœud et une flèche par
///   ligne (des différences lisibles dans git) ; fins de ligne Windows
///   respectées.
abstract final class SerialiseurToile {
  static const DeepCollectionEquality _egalite = DeepCollectionEquality();

  static Result<Toile> lire(String texte, {required String chemin}) {
    final Object? json;
    try {
      json = texte.trim().isEmpty
          ? <String, Object?>{}
          : jsonDecode(texte.startsWith('﻿') ? texte.substring(1) : texte);
    } on FormatException catch (erreur, pile) {
      return Echec<Toile>(
        EchecFormat(
          message: 'Toile illisible (JSON invalide) : ${erreur.message}',
          source: chemin,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
    if (json is! Map<String, Object?>) {
      return Echec<Toile>(
        EchecFormat(
          message: 'Une toile doit être un objet JSON.',
          source: chemin,
        ),
      );
    }
    final Object? noeuds = json[ClesCanvas.noeuds];
    final Object? fleches = json[ClesCanvas.connexions];
    if ((noeuds != null && noeuds is! List<Object?>) ||
        (fleches != null && fleches is! List<Object?>)) {
      return Echec<Toile>(
        EchecFormat(
          message: '« nodes » et « edges » doivent être des listes.',
          source: chemin,
        ),
      );
    }
    return Succes<Toile>(
      Toile(
        elements: <ElementToile>[
          for (final Object? n
              in (noeuds as List<Object?>?) ?? const <Object?>[])
            if (n is Map<String, Object?>) _element(n),
        ],
        connexions: <ConnexionToile>[
          for (final Object? c
              in (fleches as List<Object?>?) ?? const <Object?>[])
            if (c is Map<String, Object?>) _connexion(c),
        ],
        brut: json,
        source: SourceToile(texte: texte, json: json),
      ),
    );
  }

  /// Texte du fichier pour [toile].
  static String ecrire(Toile toile) {
    final Map<String, Object?> json = versJson(toile);
    final SourceToile? source = toile.source;
    if (source != null && _egalite.equals(json, source.json)) {
      return source.texte;
    }
    final String fin = (source?.texte.contains('\r\n') ?? false)
        ? '\r\n'
        : '\n';
    final bool bom = source?.texte.startsWith('﻿') ?? false;
    return '${bom ? '﻿' : ''}${_mettreEnForme(json, fin)}';
  }

  /// Objet JSON complet de la toile.
  static Map<String, Object?> versJson(Toile toile) {
    final Map<String, Object?> json = <String, Object?>{...toile.brut};
    // Des nœuds ou flèches illisibles (pas des objets) sont conservés à
    // la fin de leur liste.
    List<Object?> illisibles(String cle) => <Object?>[
      if (toile.brut[cle] case final List<Object?> l)
        for (final Object? e in l)
          if (e is! Map<String, Object?>) e,
    ];
    final List<Object?> noeuds = <Object?>[
      for (final ElementToile e in toile.elements) _jsonElement(e),
      ...illisibles(ClesCanvas.noeuds),
    ];
    final List<Object?> fleches = <Object?>[
      for (final ConnexionToile c in toile.connexions) _jsonConnexion(c),
      ...illisibles(ClesCanvas.connexions),
    ];
    // Une clé absente à l'origine n'est ajoutée que si elle sert : une
    // toile sans « edges » relue telle quelle reste identique. Une toile
    // neuve a toujours les deux listes, comme dans Obsidian.
    final bool neuve = toile.source == null;
    if (neuve || noeuds.isNotEmpty || json.containsKey(ClesCanvas.noeuds)) {
      json[ClesCanvas.noeuds] = noeuds;
    }
    if (neuve ||
        fleches.isNotEmpty ||
        json.containsKey(ClesCanvas.connexions)) {
      json[ClesCanvas.connexions] = fleches;
    }
    return json;
  }

  // ---------------------------------------------------------------------
  // Lecture

  static ElementToile _element(Map<String, Object?> n) {
    final _Lecteur l = _Lecteur(n);
    final String id = l.texte(ClesCanvas.id) ?? '';
    final num x = l.nombre(ClesCanvas.x);
    final num y = l.nombre(ClesCanvas.y);
    final num largeur = l.nombre(ClesCanvas.largeur);
    final num hauteur = l.nombre(ClesCanvas.hauteur);
    final String? couleurBrute = l.texte(ClesCanvas.couleur);
    final CouleurToile? couleur = couleurBrute == null
        ? null
        : CouleurToile(couleurBrute);
    final Object? type = n[ClesCanvas.type];
    switch (TypeNoeud.depuisCode(type)) {
      case TypeNoeud.texte:
        return ElementTexte(
          id: id,
          x: x,
          y: y,
          largeur: largeur,
          hauteur: hauteur,
          texte: l.texte(ClesCanvas.texte) ?? '',
          couleur: couleur,
          brut: n,
          invalides: l.invalides,
        );
      case TypeNoeud.fichier:
        final String fichier = l.texte(ClesCanvas.fichier) ?? '';
        final int point = fichier.lastIndexOf('.');
        final String ext = point < 0
            ? ''
            : fichier.substring(point + 1).toLowerCase();
        if (extensionsImages.contains(ext)) {
          return ElementImage(
            id: id,
            x: x,
            y: y,
            largeur: largeur,
            hauteur: hauteur,
            fichier: fichier,
            couleur: couleur,
            brut: n,
            invalides: l.invalides,
          );
        }
        return ElementFichier(
          id: id,
          x: x,
          y: y,
          largeur: largeur,
          hauteur: hauteur,
          fichier: fichier,
          sousChemin: l.texte(ClesCanvas.sousChemin),
          entiteId: l.texte(ClesCanvas.entiteId),
          couleur: couleur,
          brut: n,
          invalides: l.invalides,
        );
      case TypeNoeud.lien:
        return ElementLien(
          id: id,
          x: x,
          y: y,
          largeur: largeur,
          hauteur: hauteur,
          url: l.texte(ClesCanvas.url) ?? '',
          couleur: couleur,
          brut: n,
          invalides: l.invalides,
        );
      case TypeNoeud.groupe:
        return ElementGroupe(
          id: id,
          x: x,
          y: y,
          largeur: largeur,
          hauteur: hauteur,
          libelle: l.texte(ClesCanvas.libelle),
          fond: l.texte(ClesCanvas.fond),
          styleFond: l.enumeration(
            ClesCanvas.styleFond,
            StyleFondGroupe.depuisCode,
          ),
          couleur: couleur,
          brut: n,
          invalides: l.invalides,
        );
      case null:
        return ElementInconnu(
          id: id,
          x: x,
          y: y,
          largeur: largeur,
          hauteur: hauteur,
          codeType: type is String ? type : '',
          couleur: couleur,
          brut: n,
          invalides: l.invalides,
        );
    }
  }

  static ConnexionToile _connexion(Map<String, Object?> c) {
    final _Lecteur l = _Lecteur(c);
    final String? couleur = l.texte(ClesCanvas.couleur);
    return ConnexionToile(
      id: l.texte(ClesCanvas.id) ?? '',
      de: l.texte(ClesCanvas.de) ?? '',
      vers: l.texte(ClesCanvas.vers) ?? '',
      coteDe: l.enumeration(ClesCanvas.coteDe, CoteToile.depuisCode),
      coteVers: l.enumeration(ClesCanvas.coteVers, CoteToile.depuisCode),
      extremiteDe: l.enumeration(
        ClesCanvas.extremiteDe,
        ExtremiteToile.depuisCode,
      ),
      extremiteVers: l.enumeration(
        ClesCanvas.extremiteVers,
        ExtremiteToile.depuisCode,
      ),
      couleur: couleur == null ? null : CouleurToile(couleur),
      libelle: l.texte(ClesCanvas.libelle),
      relation: l.texte(ClesCanvas.relation),
      trace: l.enumeration(ClesCanvas.trace, TraceFleche.depuisCode),
      brut: c,
      invalides: l.invalides,
    );
  }

  // ---------------------------------------------------------------------
  // Écriture

  static Map<String, Object?> _jsonElement(ElementToile e) {
    final _Redacteur r = _Redacteur(e.brut, e.invalides)
      ..poser(ClesCanvas.id, e.id)
      ..poser(ClesCanvas.type, e.codeType);
    switch (e) {
      case ElementTexte(:final String texte):
        r.poser(ClesCanvas.texte, texte);
      case ElementFichier(
        :final String fichier,
        :final String? sousChemin,
        :final String? entiteId,
      ):
        r
          ..poser(ClesCanvas.fichier, fichier)
          ..poserOuRetirer(ClesCanvas.sousChemin, sousChemin)
          ..poserOuRetirer(ClesCanvas.entiteId, entiteId);
      case ElementImage(:final String fichier):
        r.poser(ClesCanvas.fichier, fichier);
      case ElementLien(:final String url):
        r.poser(ClesCanvas.url, url);
      case ElementGroupe(
        :final String? libelle,
        :final String? fond,
        :final StyleFondGroupe? styleFond,
      ):
        r
          ..poserOuRetirer(ClesCanvas.libelle, libelle)
          ..poserOuRetirer(ClesCanvas.fond, fond)
          ..poserOuRetirer(ClesCanvas.styleFond, styleFond?.code);
      case ElementInconnu():
        break;
    }
    r
      ..poser(ClesCanvas.x, e.x)
      ..poser(ClesCanvas.y, e.y)
      ..poser(ClesCanvas.largeur, e.largeur)
      ..poser(ClesCanvas.hauteur, e.hauteur)
      ..poserOuRetirer(ClesCanvas.couleur, e.couleur?.valeur);
    return r.json;
  }

  static Map<String, Object?> _jsonConnexion(ConnexionToile c) =>
      (_Redacteur(c.brut, c.invalides)
            ..poser(ClesCanvas.id, c.id)
            ..poser(ClesCanvas.de, c.de)
            ..poserOuRetirer(ClesCanvas.coteDe, c.coteDe?.code)
            ..poserOuRetirer(ClesCanvas.extremiteDe, c.extremiteDe?.code)
            ..poser(ClesCanvas.vers, c.vers)
            ..poserOuRetirer(ClesCanvas.coteVers, c.coteVers?.code)
            ..poserOuRetirer(ClesCanvas.extremiteVers, c.extremiteVers?.code)
            ..poserOuRetirer(ClesCanvas.couleur, c.couleur?.valeur)
            ..poserOuRetirer(ClesCanvas.libelle, c.libelle)
            ..poserOuRetirer(ClesCanvas.relation, c.relation)
            ..poserOuRetirer(ClesCanvas.trace, c.trace?.code))
          .json;

  /// Mise en forme d'Obsidian : tabulations, un élément par ligne.
  static String _mettreEnForme(Map<String, Object?> json, String fin) {
    final StringBuffer b = StringBuffer('{');
    final List<MapEntry<String, Object?>> entrees = json.entries.toList();
    for (int i = 0; i < entrees.length; i++) {
      final MapEntry<String, Object?> e = entrees[i];
      b
        ..write(fin)
        ..write('\t${jsonEncode(e.key)}:');
      final Object? v = e.value;
      if (v is List<Object?> && v.isNotEmpty) {
        b.write('[');
        for (int j = 0; j < v.length; j++) {
          b
            ..write(fin)
            ..write('\t\t${jsonEncode(v[j])}');
          if (j < v.length - 1) b.write(',');
        }
        b
          ..write(fin)
          ..write('\t]');
      } else {
        b.write(jsonEncode(v));
      }
      if (i < entrees.length - 1) b.write(',');
    }
    b
      ..write(fin)
      ..write('}');
    return b.toString();
  }
}

/// Lecture tolérante des clés connues d'un objet JSON.
class _Lecteur {
  new(this.json);

  final Map<String, Object?> json;
  final Set<String> invalides = <String>{};

  String? texte(String cle) {
    final Object? v = json[cle];
    if (v == null || v is String) return v as String?;
    invalides.add(cle);
    return null;
  }

  num nombre(String cle) {
    final Object? v = json[cle];
    if (v is num) return v;
    if (v != null) invalides.add(cle);
    return 0;
  }

  T? enumeration<T>(String cle, T? Function(Object?) depuisCode) {
    final Object? v = json[cle];
    if (v == null) return null;
    final T? e = depuisCode(v);
    if (e == null) invalides.add(cle);
    return e;
  }
}

/// Écriture au plus près : part du JSON d'origine, met à jour les clés
/// connues à leur place, n'écrase jamais une valeur invalide conservée.
class _Redacteur {
  new(Map<String, Object?> brut, this.invalides)
    : json = <String, Object?>{...brut};

  final Map<String, Object?> json;
  final Set<String> invalides;

  void poser(String cle, Object? valeur) {
    if (invalides.contains(cle)) return;
    json[cle] = valeur;
  }

  void poserOuRetirer(String cle, Object? valeur) {
    if (invalides.contains(cle)) return;
    if (valeur == null) {
      json.remove(cle);
    } else {
      json[cle] = valeur;
    }
  }
}
