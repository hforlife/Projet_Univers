import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/entites/domain/index_noms.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';

void main() {
  const List<NomFiche> noms = <NomFiche>[
    NomFiche(nom: 'Niani', titre: 'Niani', chemin: 'Lieux/Niani.md'),
    NomFiche(
      nom: 'Capitale',
      titre: 'Niani',
      chemin: 'Lieux/Niani.md',
      estAlias: true,
    ),
    NomFiche(nom: 'Soundiata', titre: 'Soundiata', chemin: 'Perso/Sunjata.md'),
    NomFiche(nom: 'Niani', titre: 'Niani', chemin: 'Notes/Vieux/Niani.md'),
    NomFiche(
      nom: 'Mari Djata',
      titre: 'Soundiata',
      chemin: 'Perso/Sunjata.md',
      estAlias: true,
    ),
    NomFiche(nom: 'Kaba', titre: 'Kaba', chemin: 'A/B/Kaba.md'),
    NomFiche(nom: 'Kaba bis', titre: 'Kaba bis', chemin: 'B/Kaba.md'),
  ];

  String? chemin(String nom) => IndexNoms.de(noms).chemin(nom);

  test('titre sans casse, le premier gagne', () {
    expect(chemin('niani'), 'Lieux/Niani.md');
    expect(chemin('  SOUNDIATA '), 'Perso/Sunjata.md');
  });

  test('alias, puis nom de fichier', () {
    expect(chemin('Capitale'), 'Lieux/Niani.md');
    expect(chemin('Mari Djata'), 'Perso/Sunjata.md');
    expect(chemin('sunjata'), 'Perso/Sunjata.md');
    expect(chemin('Sunjata.md'), 'Perso/Sunjata.md');
  });

  test('lien par chemin : la fiche la moins profonde', () {
    expect(chemin('Vieux/Niani'), 'Notes/Vieux/Niani.md');
    expect(chemin('/lieux/niani.md'), 'Lieux/Niani.md');
    expect(chemin(r'B\Kaba'), 'B/Kaba.md');
  });

  test('nom inconnu', () {
    expect(chemin('Tombouctou'), isNull);
    expect(chemin('X/Niani'), isNull);
  });

  test('index gardé pour la même liste', () {
    expect(identical(IndexNoms.de(noms), IndexNoms.de(noms)), isTrue);
  });
}
