// Critère de réception du lot 6 : un vrai coffre Obsidian est importé
// sans perte de liens.
//
// Le coffre de démonstration (test/fixtures/coffre_obsidian) réunit les
// cas difficiles : notes sans en-tête, en-tête en style « flow », BOM,
// fins de ligne Windows, commentaires YAML, `aliases:`, liens par chemin,
// avec `.md`, avec section, bloc ou alias, liens dans le code, images
// intégrées, pièces jointes, identifiants en double ou numériques, en-tête
// invalide, dossiers en anglais, `.obsidian/` et `.trash/`.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffre_service.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/import/application/adoption_notes.dart';
import 'package:projet_univers/features/import/application/import_obsidian.dart';

const String demo = 'test/fixtures/coffre_obsidian';

/// Empreinte de chaque fichier d'un dossier (chemins relatifs).
Map<String, String> empreintes(String racine) => <String, String>{
  for (final File f in Directory(
    racine,
  ).listSync(recursive: true, followLinks: false).whereType<File>())
    p.split(p.relative(f.path, from: racine)).join('/'): sha256
        .convert(f.readAsBytesSync())
        .toString(),
};

/// Résolution d'un lien PAR OBSIDIAN (référence indépendante du code
/// testé) : chemin complet, puis nom de fichier, puis fin de chemin ;
/// casse ignorée, `.md` facultatif.
String? cibleObsidian(String cible, List<String> notes) {
  String sansMd(String s) =>
      s.toLowerCase().endsWith('.md') ? s.substring(0, s.length - 3) : s;
  final String n = sansMd(cible.trim().toLowerCase());
  for (final String c in notes) {
    if (sansMd(c.toLowerCase()) == n) return c;
  }
  for (final String c in notes) {
    if (sansMd(p.posix.basename(c).toLowerCase()) == n) return c;
  }
  for (final String c in notes) {
    if (sansMd(c.toLowerCase()).endsWith('/$n')) return c;
  }
  return null;
}

void main() {
  late Directory temp;
  late String source;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('import_obsidian_');
    // Le coffre de démo est copié : le test vérifie aussi que l'import ne
    // touche pas au dossier d'origine.
    source = p.join(temp.path, 'Wagadu (Obsidian)');
    for (final File f in Directory(
      demo,
    ).listSync(recursive: true).whereType<File>()) {
      final String cible = p.join(source, p.relative(f.path, from: demo));
      Directory(p.dirname(cible)).createSync(recursive: true);
      f.copySync(cible);
    }
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Future<BilanImport> importer() async {
    final Directory coffres = Directory(p.join(temp.path, 'Coffres'))
      ..createSync();
    final Result<BilanImport> r = await const ImportObsidian().importer(
      source: source,
      dossierParent: coffres.path,
    );
    expect(r.failureOuNull, isNull);
    return r.valeurOuNull!;
  }

  test('copie fidèle : origine intacte, fichiers non-notes identiques, '
      'corbeille ignorée', () async {
    final Map<String, String> avant = empreintes(source);
    final BilanImport bilan = await importer();

    expect(empreintes(source), avant, reason: 'origine modifiée');
    expect(p.basename(bilan.racine), 'Wagadu (Obsidian)');
    final Map<String, String> apres = empreintes(bilan.racine);
    expect(apres.keys.where((String c) => c.startsWith('.trash')), isEmpty);
    for (final MapEntry<String, String> e in avant.entries) {
      if (e.key.startsWith('.trash/')) continue;
      expect(apres.containsKey(e.key), isTrue, reason: 'absent : ${e.key}');
      if (!e.key.endsWith('.md')) {
        expect(apres[e.key], e.value, reason: 'modifié : ${e.key}');
      }
    }
    expect(bilan.fichiers, avant.length - 1);
    // Aucun dossier temporaire laissé derrière.
    expect(
      Directory(p.dirname(bilan.racine))
          .listSync()
          .map((FileSystemEntity e) => p.basename(e.path)),
      <String>['Wagadu (Obsidian)'],
    );
  });

  test('adoption : id et type ajoutés, RIEN d’autre de modifié', () async {
    final BilanImport bilan = await importer();
    final BilanAdoption a = bilan.adoption;
    expect(a.notes, 11);
    expect(a.illisibles, <String>['Notes/Brouillon cassé.md']);
    // Sans id : Accueil, Dinga, Bida, Kaya Maghan, Koumbi Saleh, Wagadu.
    expect(a.identifiantsAjoutes, 6);
    // `id: doublon` deux fois : le second (ordre des chemins) est remplacé.
    expect(a.identifiantsRemplaces, 1);
    // Toutes les notes valides : aucune n’avait de `type:` sauf Wagadu,
    // qui n’avait pas d’`id:`.
    expect(a.modifiees, 10);

    const String bom = '﻿';
    for (final String rel in EntiteRepository(bilan.racine).listerFiches()) {
      final String avant = File(p.join(source, rel)).readAsStringSync();
      final String apres = File(p.join(bilan.racine, rel)).readAsStringSync();
      final Result<Entite> lu = SerialiseurFiche.lire(avant, chemin: rel);
      if (lu case Echec<Entite>()) {
        expect(apres, avant, reason: 'note illisible réécrite : $rel');
        continue;
      }
      final Entite e0 = lu.valeurOuNull!;
      final Entite e1 = SerialiseurFiche.lire(apres, chemin: rel).valeurOuNull!;
      // Corps octet pour octet : chaque lien est conservé.
      expect(e1.corps, e0.corps, reason: rel);
      expect(apres.startsWith(bom), avant.startsWith(bom), reason: rel);
      if (avant.contains('\r\n')) {
        expect(
          RegExp(r'(?<!\r)\n').hasMatch(apres),
          isFalse,
          reason: 'fins de ligne Windows perdues : $rel',
        );
      }
      // Les clés d'origine gardent leur valeur (id remplacé seulement s'il
      // était en double) ; seuls `id` et `type` peuvent s'ajouter.
      for (final MapEntry<String, Object?> d in e0.donnees.entries) {
        if (d.key == ClesFiche.id && rel == 'Notes/Idées en vrac.md') continue;
        expect(e1.donnees[d.key], d.value, reason: '$rel : ${d.key}');
      }
      expect(
        e1.donnees.keys.toSet().difference(e0.donnees.keys.toSet()),
        everyElement(isIn(<String>[ClesFiche.id, ClesFiche.type])),
      );
      expect(e1.id, isNotNull, reason: rel);
      // Lignes d'origine de l'en-tête (commentaires compris) conservées.
      final String? brut = e0.source?.frontMatter;
      if (brut != null) {
        for (final String ligne in const LineSplitter().convert(brut)) {
          if (ligne.contains('id: doublon') &&
              rel == 'Notes/Idées en vrac.md') {
            continue;
          }
          // En-tête sur une ligne (`{…}`) : les clés s'ajoutent DANS les
          // accolades, le début de la ligne est inchangé.
          final String attendu = ligne.trimRight().endsWith('}')
              ? ligne.substring(0, ligne.lastIndexOf('}'))
              : ligne;
          expect(apres, contains(attendu), reason: '$rel : « $ligne »');
        }
      }
    }
    expect(
      File(p.join(bilan.racine, 'Clans/Cissé.md')).readAsStringSync(),
      contains('id: 42'),
    );

    // Relancer l'adoption ne change plus rien.
    final BilanAdoption encore = await AdoptionNotes(RegistreTypes.natif())
        .adopter(EntiteRepository(bilan.racine));
    expect(encore.modifiees, 0);
  });

  test('CRITÈRE : coffre ouvert et indexé sans perte de liens', () async {
    final BilanImport bilan = await importer();
    final Result<CoffreOuvert> ouvert = await CoffreService(
      depot: const CoffreRepository(),
      archive: const ArchiveCoffre(),
      ouvreurIndex: (File _) => IndexCoffre.memoire(),
    ).ouvrir(bilan.racine);
    final IndexCoffre index = ouvert.valeurOuNull!.index;
    addTearDown(index.close);
    expect(
      File(StructureCoffre.cheminConfig(bilan.racine)).existsSync(),
      isTrue,
    );

    final RegistreTypes registre = RegistreTypes.natif();
    final EntiteService service = EntiteService(
      depot: EntiteRepository(bilan.racine),
      indexeur: IndexeurFiches(index, registre),
    );
    final BilanSynchronisation synchro =
        (await service.synchroniser()).valeurOuNull!;
    expect(synchro.indexees, 10);
    expect(synchro.sansIdentifiant, 0);
    expect(synchro.illisibles, 1);

    final List<EntiteIndexee> fiches = await index.select(index.entites).get();
    final Map<String, String> cheminParId = <String, String>{
      for (final EntiteIndexee f in fiches) f.id: f.chemin,
    };
    final List<String> notes = EntiteRepository(bilan.racine).listerFiches();

    // Types : dossier (y compris en anglais, ou profond), `type:` non
    // natif mais parlant (« Royaume »), sinon note.
    expect(
      <String, String>{for (final EntiteIndexee f in fiches) f.chemin: f.type},
      <String, String>{
        'Accueil.md': 'note',
        'Characters/Kaya Maghan.md': 'personnage',
        'Clans/Cissé.md': 'faction',
        'Lieux/Koumbi Saleh.md': 'lieu',
        'Monde/Evenements/La sécheresse.md': 'evenement',
        'Monde/Royaumes/Wagadu.md': 'faction',
        'Notes/Autres idées.md': 'note',
        'Notes/Idées en vrac.md': 'note',
        'Personnages/Bida.md': 'personnage',
        'Personnages/Dinga.md': 'personnage',
      },
    );

    int total = 0;
    final List<String> casses = <String>[];
    for (final EntiteIndexee f in fiches) {
      final String texte = File(p.join(bilan.racine, f.chemin))
          .readAsStringSync();
      final List<LienTrouve> attendus = <LienTrouve>[
        for (final LienTrouve l in Wikilien.extraire(texte))
          if (l.cible.isNotEmpty && !Wikilien.visePieceJointe(l.cible)) l,
      ];
      final List<LienIndexe> indexes = await (index.select(
        index.liens,
      )..where(($LiensTable t) => t.sourceId.equals(f.id))).get();
      expect(
        indexes.length,
        attendus.length,
        reason: 'liens perdus dans ${f.chemin}',
      );
      final Map<int, LienIndexe> parPosition = <int, LienIndexe>{
        for (final LienIndexe l in indexes) l.position: l,
      };
      for (final LienTrouve l in attendus) {
        total++;
        final LienIndexe? x = parPosition[l.debut];
        expect(x, isNotNull, reason: '${f.chemin} : [[${l.cible}]]');
        final String? attendu = cibleObsidian(l.cible, notes);
        final String? obtenu = x!.cibleId == null
            ? null
            : cheminParId[x.cibleId];
        expect(
          obtenu,
          attendu,
          reason: '${f.chemin} : [[${l.cible}]] mal résolu',
        );
        if (obtenu == null) casses.add(l.cible);
      }
    }
    expect(total, 28);
    // Le seul lien cassé l'est aussi dans Obsidian (note pas écrite).
    expect(casses, <String>["Les mines d'or du Bambouk"]);
  });

  test('renommer une fiche réécrit aussi les liens par chemin', () async {
    final BilanImport bilan = await importer();
    final IndexCoffre index = IndexCoffre.memoire();
    addTearDown(index.close);
    final EntiteService service = EntiteService(
      depot: EntiteRepository(bilan.racine),
      indexeur: IndexeurFiches(index, RegistreTypes.natif()),
    );
    await service.synchroniser();
    final Entite koumbi = (await service.lire('Lieux/Koumbi Saleh.md'))
        .valeurOuNull!;
    final Result<ResultatRenommage> r = await RenommageService(
      depot: service.depot,
      indexeur: service.indexeur,
    ).renommer(koumbi, 'Koumbi');
    expect(r.failureOuNull, isNull);

    String lire(String rel) =>
        File(p.join(bilan.racine, rel)).readAsStringSync();
    expect(lire('Accueil.md'), contains('Capitale : [[Lieux/Koumbi]]'));
    expect(
      lire('Monde/Royaumes/Wagadu.md'),
      contains('[[Lieux/Koumbi|Koumbi]]'),
    );
    expect(lire('Notes/Idées en vrac.md'), contains('[[Lieux/Koumbi]]'));
    expect(lire('Personnages/Dinga.md'), contains('fondent [[Koumbi]].'));
    expect(lire('Characters/Kaya Maghan.md'), contains('depuis [[Koumbi]].'));
  });

  test('refus : nouveau coffre à l’intérieur du dossier importé', () async {
    final Result<BilanImport> r = await const ImportObsidian().importer(
      source: source,
      dossierParent: p.join(source, 'Notes'),
    );
    expect(r.failureOuNull, isNotNull);
  });

  test('un coffre Obsidian ZIPPÉ (Android) est adopté à l’import', () async {
    final String zip = p.join(temp.path, 'wagadu.zip');
    final ZipFileEncoder encodeur = ZipFileEncoder()..create(zip);
    await encodeur.addDirectory(Directory(source));
    await encodeur.close();
    final Directory coffres = Directory(p.join(temp.path, 'Coffres'))
      ..createSync();

    final Result<CoffreOuvert> r = await CoffreService(
      depot: const CoffreRepository(),
      archive: const ArchiveCoffre(),
      ouvreurIndex: (File _) => IndexCoffre.memoire(),
    ).importerZip(zip: zip, dossierParent: coffres.path);
    final CoffreOuvert ouvert = r.valeurOuNull!;
    addTearDown(ouvert.index.close);

    final String racine = ouvert.coffre.racine;
    for (final String rel in EntiteRepository(racine).listerFiches()) {
      if (rel == 'Notes/Brouillon cassé.md') continue;
      final Entite e = SerialiseurFiche.lire(
        File(p.join(racine, rel)).readAsStringSync(),
        chemin: rel,
      ).valeurOuNull!;
      expect(e.id, isNotNull, reason: rel);
    }
  });
}
