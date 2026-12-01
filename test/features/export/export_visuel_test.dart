import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/presentation/svg_frise.dart';
import 'package:projet_univers/features/export/application/export_visuel.dart';
import 'package:projet_univers/features/toiles/data/svg_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/ressources_toile.dart';
import 'package:xml/xml.dart';

void main() {
  const Toile toile = Toile(
    elements: <ElementToile>[
      ElementGroupe(
        id: 'g',
        x: -40,
        y: -60,
        largeur: 900,
        hauteur: 400,
        libelle: 'Alliés & rivaux',
      ),
      ElementTexte(
        id: 't',
        x: 0,
        y: 0,
        largeur: 260,
        hauteur: 140,
        texte:
            '# Le pacte\nSigné par **[[Awa]]** et '
            '[[Sékou|le forgeron]] <secret>.',
      ),
      ElementFichier(
        id: 'f',
        x: 400,
        y: 0,
        largeur: 300,
        hauteur: 130,
        fichier: 'Personnages/Awa.md',
      ),
    ],
    connexions: <ConnexionToile>[
      ConnexionToile(id: 'c', de: 't', vers: 'f', libelle: 'allié de'),
    ],
  );

  test('SVG d’une toile : XML valide, textes échappés et lisibles', () {
    final String svg = SvgToile.generer(
      toile,
      zone: const Rect.fromLTWH(-100, -120, 1000, 600),
      palette: PaletteUnivers.sombre,
      fiche: (String chemin) => chemin == 'Personnages/Awa.md'
          ? const ApercuCarteFiche(
              titre: 'Awa Kanté',
              libelleType: 'Personnage',
              couleur: Color(0xFFF28A4B),
              icone: Icons.person,
              champs: <(String, String)>[('Âge', '24 ans')],
            )
          : null,
    );
    final XmlDocument doc = XmlDocument.parse(svg);
    expect(doc.rootElement.name.local, 'svg');
    final String textes = doc
        .findAllElements('text')
        .map((XmlElement e) => e.innerText)
        .join(' | ');
    expect(textes, contains('Alliés & rivaux'));
    expect(textes, contains('Le pacte'));
    // Liens réécrits, Markdown retiré, < échappé (le XML se relit).
    expect(textes, contains('Signé par Awa et le forgeron'));
    expect(textes, contains('<secret>.'));
    expect(textes, contains('Awa Kanté'));
    expect(textes, contains('Âge : 24 ans'));
    expect(textes, contains('allié de'));
    expect(doc.findAllElements('path'), hasLength(1)); // la flèche
    expect(doc.findAllElements('polygon'), hasLength(1)); // sa pointe
  });

  test('SVG d’une toile, zone partielle : seul le visible', () {
    final String svg = SvgToile.generer(
      toile,
      zone: const Rect.fromLTWH(380, -20, 400, 200),
      palette: PaletteUnivers.clair,
    );
    expect(svg, isNot(contains('Le pacte')));
    expect(svg, contains('Awa'));
  });

  test('SVG de la frise : ères, graduations, événements', () {
    const List<ElementFrise> elements = <ElementFrise>[
      ElementFrise(
        entiteId: 'a',
        champ: 'periode',
        titre: 'Bataille de Kirina',
        type: 'evenement',
        chemin: 'a.md',
        debut: 450000,
        fin: 450000,
      ),
      ElementFrise(
        entiteId: 'b',
        champ: 'periode',
        titre: 'Règne de Soundiata',
        type: 'evenement',
        chemin: 'b.md',
        debut: 449000,
        fin: 458000,
      ),
    ];
    final List<Couloir> couloirs = Couloirs.calculer(
      elements,
      ModeCouloirs.unique,
      resoudre: (_) => null,
      libelleUnique: 'Toute l’histoire',
    );
    final String svg = SvgFrise.generer(
      couloirs: couloirs,
      camera: CameraFrise.cadrer(440000, 470000, 1200),
      taille: const Size(1400, 400),
      calendrier: Calendrier.gregorien,
      catalogue: CatalogueCalendriers.defaut,
      couleurDe: (_) => const Color(0xFFF2667A),
      couleurCouloir: (_) => const Color(0xFF9597A2),
      palette: PaletteUnivers.sombre,
    );
    final String textes = XmlDocument.parse(svg)
        .findAllElements('text')
        .map((XmlElement e) => e.innerText)
        .join(' | ');
    expect(textes, contains('Bataille de Kirina'));
    expect(textes, contains('Règne de Soundiata'));
    expect(textes, contains('Toute l’histoire'));
    expect(textes, contains('APRÈS JÉSUS-CHRIST'));
    expect(textes, contains('1250'));
  });

  test('PNG puis PDF : fichiers valides', () async {
    final Uint8List png = await ExportVisuel.png(
      taille: const Size(200, 100),
      dessiner: (Canvas c, Size s) =>
          c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFF28A4B)),
    );
    expect(png.sublist(0, 4), <int>[0x89, 0x50, 0x4E, 0x47]);
    final List<int> pdf = await ExportVisuel.pdf(
      png,
      const Size(200, 100),
      titre: 'Test',
    );
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
  });
}
