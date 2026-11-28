import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';

/// Ordre des fiches dans l'explorateur.
enum TriFiches { titre, recent, type }

/// Un dossier de la vue « par dossier ».
@immutable
class NoeudDossier {
  const new({
    required this.chemin,
    required this.fiches,
    required this.sousDossiers,
  });

  /// Chemin relatif (`Lieux/Mali`), vide pour la racine du coffre.
  final String chemin;

  String get nom => chemin.isEmpty ? '' : chemin.split('/').last;

  final List<ResumeFiche> fiches;
  final List<NoeudDossier> sousDossiers;

  /// Nombre de fiches, sous-dossiers compris.
  int get total => sousDossiers.fold<int>(
    fiches.length,
    (int n, NoeudDossier d) => n + d.total,
  );
}

/// Logique de l'explorateur, testable sans interface.
abstract final class Explorateur {
  /// Filtre sur le titre (sans tenir compte de la casse ni des accents
  /// courants) et sur les types.
  static List<ResumeFiche> filtrer(
    List<ResumeFiche> fiches, {
    String texte = '',
    Set<String> types = const <String>{},
  }) {
    final String t = _sansAccents(Wikilien.normaliser(texte));
    return <ResumeFiche>[
      for (final ResumeFiche f in fiches)
        if ((types.isEmpty || types.contains(f.type)) &&
            (t.isEmpty ||
                _sansAccents(Wikilien.normaliser(f.titre)).contains(t)))
          f,
    ];
  }

  static List<ResumeFiche> trier(List<ResumeFiche> fiches, TriFiches tri) {
    // Ordre « du dictionnaire » : sans tenir compte des accents ni de la
    // casse (« Ève » avant « Zoro », pas après).
    int parTitre(ResumeFiche a, ResumeFiche b) =>
        cleTri(a.titre).compareTo(cleTri(b.titre));
    final List<ResumeFiche> copie = <ResumeFiche>[...fiches];
    switch (tri) {
      case TriFiches.titre:
        copie.sort(parTitre);
      case TriFiches.recent:
        copie.sort((ResumeFiche a, ResumeFiche b) {
          final DateTime ma = a.modifieLe ?? DateTime(0);
          final DateTime mb = b.modifieLe ?? DateTime(0);
          final int c = mb.compareTo(ma);
          return c != 0 ? c : parTitre(a, b);
        });
      case TriFiches.type:
        copie.sort((ResumeFiche a, ResumeFiche b) {
          final int c = a.type.compareTo(b.type);
          return c != 0 ? c : parTitre(a, b);
        });
    }
    return copie;
  }

  /// Arbre des dossiers : [dossiers] (y compris vides) et dossiers des
  /// [fiches], fiches rangées dans leur dossier (ordre conservé).
  static NoeudDossier arbre(List<String> dossiers, List<ResumeFiche> fiches) {
    final Set<String> tous = <String>{};
    void ajouter(String d) {
      if (d.isEmpty) return;
      final List<String> s = d.split('/');
      for (int i = 1; i <= s.length; i++) {
        tous.add(s.take(i).join('/'));
      }
    }

    dossiers.forEach(ajouter);
    for (final ResumeFiche f in fiches) {
      ajouter(f.dossier);
    }

    NoeudDossier noeud(String chemin) {
      final int profondeur = chemin.isEmpty ? 1 : chemin.split('/').length + 1;
      final List<String> enfants =
          tous
              .where(
                (String d) =>
                    d.split('/').length == profondeur &&
                    (chemin.isEmpty || d.startsWith('$chemin/')),
              )
              .toList()
            ..sort((String a, String b) => cleTri(a).compareTo(cleTri(b)));
      return NoeudDossier(
        chemin: chemin,
        fiches: <ResumeFiche>[
          for (final ResumeFiche f in fiches)
            if (f.dossier == chemin) f,
        ],
        sousDossiers: <NoeudDossier>[for (final String e in enfants) noeud(e)],
      );
    }

    return noeud('');
  }

  /// Clé de tri d'un texte : minuscules sans accents.
  static String cleTri(String texte) => _sansAccents(texte.toLowerCase());

  static const String _avec = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ';
  static const String _sans = 'aaaaaaceeeeiiiinooooouuuuyy';

  static String _sansAccents(String s) {
    final StringBuffer b = StringBuffer();
    for (final String c in s.split('')) {
      final int i = _avec.indexOf(c);
      b.write(i < 0 ? c : _sans[i]);
    }
    return b.toString();
  }
}
