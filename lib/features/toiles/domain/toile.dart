import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';

/// Version d'origine d'une toile lue sur le disque.
@immutable
class SourceToile {
  const new({required this.texte, required this.json});

  /// Texte exact du fichier.
  final String texte;

  /// Objet JSON lu (pour savoir si la toile a changé).
  final Map<String, Object?> json;
}

/// Une toile (tableau blanc), fichier `.canvas` au format JSON Canvas.
@immutable
class Toile {
  const new({
    this.elements = const <ElementToile>[],
    this.connexions = const <ConnexionToile>[],
    this.brut = const <String, Object?>{},
    this.source,
  });

  /// Toile vide (nouveau fichier).
  static const Toile vide = Toile();

  final List<ElementToile> elements;
  final List<ConnexionToile> connexions;

  /// Objet JSON de premier niveau d'origine (clés inconnues conservées).
  final Map<String, Object?> brut;
  final SourceToile? source;

  /// Titre d'une toile : le nom de son fichier, sans `.canvas`.
  static String titreDe(String chemin) =>
      p.posix.basenameWithoutExtension(chemin);

  static const String extension = '.canvas';

  ElementToile? element(String id) {
    for (final ElementToile e in elements) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Cartes qui pointent vers un fichier (fiche ou note).
  Iterable<ElementFichier> get cartesFichiers =>
      elements.whereType<ElementFichier>();

  Toile copier({
    List<ElementToile>? elements,
    List<ConnexionToile>? connexions,
    Map<String, Object?>? brut,
  }) => Toile(
    elements: elements ?? this.elements,
    connexions: connexions ?? this.connexions,
    brut: brut ?? this.brut,
    source: source,
  );

  /// Ajoute ou remplace (même id) un élément.
  Toile avecElement(ElementToile e) {
    final List<ElementToile> liste = <ElementToile>[...elements];
    final int i = liste.indexWhere((ElementToile x) => x.id == e.id);
    if (i < 0) {
      liste.add(e);
    } else {
      liste[i] = e;
    }
    return copier(elements: liste);
  }

  /// Retire un élément et les flèches qui le touchent.
  Toile sansElement(String id) => copier(
    elements: <ElementToile>[
      for (final ElementToile e in elements)
        if (e.id != id) e,
    ],
    connexions: <ConnexionToile>[
      for (final ConnexionToile c in connexions)
        if (c.de != id && c.vers != id) c,
    ],
  );

  /// Ajoute ou remplace (même id) une connexion.
  Toile avecConnexion(ConnexionToile c) {
    final List<ConnexionToile> liste = <ConnexionToile>[...connexions];
    final int i = liste.indexWhere((ConnexionToile x) => x.id == c.id);
    if (i < 0) {
      liste.add(c);
    } else {
      liste[i] = c;
    }
    return copier(connexions: liste);
  }

  /// Après le renommage ou le déplacement du fichier [ancien] vers
  /// [nouveau] : chemins des cartes mis à jour (fiches, images, fonds de
  /// groupe), et, si [cibleDe] est fourni, liens `[[…]]` des cartes texte
  /// réécrits. Renvoie la toile et le nombre de références modifiées.
  (Toile, int) apresDeplacement(
    String ancien,
    String nouveau, {
    String? Function(LienTrouve lien)? cibleDe,
  }) {
    int n = 0;
    bool meme(String c) => c.toLowerCase() == ancien.toLowerCase();
    final List<ElementToile> liste = <ElementToile>[
      for (final ElementToile e in elements)
        switch (e) {
          ElementFichier(:final String fichier) when meme(fichier) => () {
            n++;
            return e.avecFichier(nouveau);
          }(),
          ElementImage(:final String fichier) when meme(fichier) => () {
            n++;
            return e.avecFichier(nouveau);
          }(),
          ElementTexte(:final String texte) when cibleDe != null => () {
            final (String t, int k) = Wikilien.reecrire(texte, cibleDe);
            n += k;
            return k == 0 ? e : e.avecTexte(t);
          }(),
          _ => e,
        },
    ];
    return n == 0 ? (this, 0) : (copier(elements: liste), n);
  }
}
