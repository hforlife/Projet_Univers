import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/export/application/preparation_pdf.dart';
import 'package:projet_univers/features/export/data/generateur_pdf.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';
import 'package:projet_univers/features/export/presentation/actions_export.dart';

/// Petite image PNG valide (2 × 2).
final Uint8List png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGPgOhEFRAwQCgAf'
  'ngSx9Vf3dAAAAABJRU5ErkJggg==',
);

const String corpsRiche = '''
# Sogolon

Mère de **Soundiata**, dite *la femme-buffle*. Elle vient du ~~Do~~ pays de
[[Lieux/Do|Do]] ; voir aussi [[Niani#Histoire]] et [un site](https://exemple.org).

Lettres ouest-africaines : ɛ ɔ ŋ ɲ Ɛ Ɔ — et du code `[[pas un lien]]`.

## Liste

1. Premier
2. Second
   - imbriqué
   - [x] fait
   - [ ] à faire

> Une citation
> sur deux lignes.

```
bloc de code
```

| Nom | Rôle |
| --- | --- |
| Sogolon | Mère |

---

![[portrait.png]]

![absente](inexistante.png)
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory coffre;
  setUp(() {
    coffre = Directory.systemTemp.createTempSync('pdf_');
    File(p.join(coffre.path, 'Medias', 'couverture.png'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(png);
    File(p.join(coffre.path, 'Pièces jointes', 'portrait.png'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(png);
  });
  tearDown(() => coffre.deleteSync(recursive: true));

  Entite fiche() => SerialiseurFiche.lire('''
---
id: S1
type: personnage
titre: Sogolon
aliases: [La femme-buffle]
statut: vivant
epithete: "[[Do|la femme du Do]]"
naissance_inconnue: true
image: Medias/couverture.png
tags: [mere, legende]
relations:
  - { type: parent_de, cible: "[[Soundiata]]" }
---
$corpsRiche''', chemin: 'Personnages/Sogolon.md').valeurOuNull!;

  DocumentFiche preparer() => PreparationPdf.preparer(
    fiche: fiche(),
    type: RegistreTypes.natif().type('personnage')!,
    depot: EntiteRepository(coffre.path),
    libelles: (
      type: 'Personnage',
      alias: 'Alias',
      relations: 'Relations',
      tags: 'Tags',
      oui: 'oui',
      non: 'non',
      champ: (DefinitionChamp c) => 'L:${c.cle}',
      option: (String v) => 'O:$v',
      relation: (String code) => 'R:$code',
    ),
    pied: 'Wagadu · 28 novembre 2026',
  );

  test('préparation : champs du type, autres clés, relations, images', () {
    final DocumentFiche doc = preparer();
    expect(doc.titre, 'Sogolon');
    expect(doc.champs.first, ('Alias', 'La femme-buffle'));
    final Map<String, String> champs = <String, String>{
      for (final (String l, String v) in doc.champs) l: v,
    };
    // Champ de choix traduit ; clés hors schéma gardées sous leur nom,
    // liens sans crochets.
    expect(champs['L:statut'], 'O:vivant');
    expect(champs['epithete'], 'la femme du Do');
    expect(champs['naissance_inconnue'], 'oui');
    expect(champs.keys, isNot(contains('id')));
    expect(doc.relations, <(String, String)>[('R:parent_de', 'Soundiata')]);
    expect(doc.tags, <String>['mere', 'legende']);
    expect(doc.couverture, png);
    // `![[portrait.png]]` retrouvé hors de Medias/ (par son nom).
    expect(doc.images.keys, <String>['portrait.png']);
  });

  test(
    'PDF valide, polices Unicode, Markdown complet, plusieurs pages',
    () async {
      final PolicesPdf polices = await chargerPolicesPdf();
      final DocumentFiche base = preparer();
      final Uint8List octets = await GenerateurPdf.generer(base, polices);
      expect(ascii.decode(octets.sublist(0, 5)), '%PDF-');

      // Long texte : le PDF passe sur plusieurs pages.
      final DocumentFiche long = DocumentFiche(
        titre: base.titre,
        sousTitre: base.sousTitre,
        corps: List<String>.filled(
          60,
          'Un paragraphe assez long sur la geste de Soundiata. ' * 6,
        ).join('\n\n'),
      );
      final String pdf = latin1.decode(
        await GenerateurPdf.genererEnArrierePlan(long, polices),
      );
      expect(RegExp(r'/Type\s*/Page\b').allMatches(pdf).length, greaterThan(2));
    },
  );
}
