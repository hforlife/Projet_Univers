import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:projet_univers/features/manuscrit/domain/livre.dart';

/// Image PNG de test.
Uint8List pngExemple({int largeur = 64, int hauteur = 40}) {
  final img.Image i = img.Image(width: largeur, height: hauteur);
  img.fill(i, color: img.ColorRgb8(200, 140, 60));
  return img.encodePng(i);
}

/// Image JPEG de test.
Uint8List jpegExemple() {
  final img.Image i = img.Image(width: 120, height: 180);
  img.fill(i, color: img.ColorRgb8(30, 60, 120));
  return img.encodeJpg(i);
}

/// Corps varié : tout ce que le Markdown d'une fiche peut contenir.
String corpsExemple(int n) =>
    '''
Le griot ouvrit la séance au village de **Kirina**, sous le *grand* baobab.
C'était l'année $n de l'ère des ~~Rois~~ Mansas — « l'homme » & « la femme » < tous.

## La traversée du fleuve

> Une citation qui parle de [[Soundjata Keïta|Soundjata]] et de [[Niani#Histoire]].
> Sur deux lignes.

- Premier point avec `du code`
- Second point
  - Sous-point imbriqué
  - [lien externe](https://example.org/page?a=1&b=2)
1. Un
2. Deux

- [x] Fait
- [ ] À faire

| Nom | Rôle |
| --- | :---: |
| Sogolon | Mère |
| Balla Fasséké | Griot |

```
code brut <b>non interprété</b> & co
```

Une image intégrée : ![[carte.png]] et une autre ![Plan](Medias/plan.png) ;
une image absente : ![[absente.png]].

---

Texte avec un lien vers une ancre [plus bas](#note) et une note[^1].
<span>HTML brut</span> et un caractère de contrôle \u0007 retiré.

[^1]: La note de bas de page.

#### Titre profond

Dernière ligne : ɛ ɔ ŋ — 🌍.
''';

/// Manuscrit de [chapitres] chapitres avec couverture et images.
Livre livreExemple({int chapitres = 12, bool couverture = true}) => Livre(
  titre: 'L’Épopée de Kirina',
  sousTitre: 'Chroniques du Manden',
  auteur: 'Awa Traoré',
  identifiant: 'univers-test',
  date: DateTime.utc(2026, 12, 3, 10, 30),
  couverture: couverture ? jpegExemple() : null,
  images: <String, Uint8List>{
    'carte.png': pngExemple(),
    'Medias/plan.png': pngExemple(largeur: 30, hauteur: 30),
    // Format non intégrable : reste du texte.
    'schema.svg': Uint8List.fromList('<svg/>'.codeUnits),
  },
  chapitres: <ChapitreLivre>[
    for (int i = 1; i <= chapitres; i++)
      ChapitreLivre(
        titre: i == 3 ? '' : 'Chapitre $i : Le retour <du> roi & co',
        corps: i == 5 ? '' : corpsExemple(i),
      ),
  ],
);
