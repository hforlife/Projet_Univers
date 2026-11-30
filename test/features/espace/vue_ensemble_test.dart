import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/schemas_natifs.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';

FicheDetaillee fiche(
  String id, {
  Map<String, Object?> champs = const <String, Object?>{},
  int liens = 0,
  int taille = 0,
}) => FicheDetaillee(
  resume: ResumeFiche(
    id: id,
    type: 'personnage',
    titre: id,
    chemin: 'Personnages/$id.md',
  ),
  champs: champs,
  liens: liens,
  taille: taille,
);

void main() {
  final TypeFiche p = SchemasNatifs.pour(TypeEntite.personnage);

  test('complétude : champs remplis, le texte compte double', () {
    expect(VueEnsemble.completude(fiche('vide'), p), 0);
    final FicheDetaillee f = fiche(
      'awa',
      champs: <String, Object?>{
        'statut': 'vivant',
        'age': '24 ans',
        'affiliation': <Object?>[],
        'objectif': '  ',
      },
      taille: 500,
    );
    // 2 champs remplis + 2 pour le texte, sur 11 + 2.
    expect(VueEnsemble.completude(f, p), closeTo(4 / 13, 1e-9));
  });

  test('champs affichés : remplis, courts, dans l’ordre du schéma', () {
    final FicheDetaillee f = fiche(
      'awa',
      champs: <String, Object?>{
        'apparence': 'grande',
        'origine': '[[Niani]]',
        'statut': 'vivant',
        'pouvoirs': <Object?>['[[Feu]]'],
      },
    );
    expect(
      VueEnsemble.champsAffiches(
        f,
        p,
        exclus: const <String>{'statut'},
      ).map((c) => c.cle),
      <String>['origine', 'pouvoirs'],
    );
  });

  test('santé : orphelines, sans objectif, à compléter', () {
    final List<FicheDetaillee> fiches = <FicheDetaillee>[
      fiche('seule'),
      fiche(
        'liee',
        liens: 3,
        taille: 400,
        champs: <String, Object?>{
          'objectif': 'Venger son père',
          'statut': 'vivant',
          'age': '30',
        },
      ),
    ];
    final SanteUnivers s = VueEnsemble.sante(fiches, (_) => p, liensCasses: 2);
    expect(s.orphelines.map((f) => f.id), <String>['seule']);
    expect(s.sansObjectif.map((f) => f.id), <String>['seule']);
    expect(s.aCompleter.map((f) => f.id), <String>['seule']);
    expect(s.liensCasses, 2);
  });
}
