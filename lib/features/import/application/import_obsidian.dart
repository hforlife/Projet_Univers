import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/import/application/adoption_notes.dart';
import 'package:ulid/ulid.dart';

/// Bilan d'un import : le dossier du nouveau coffre, le nombre de
/// fichiers copiés (notes, images, réglages d'Obsidian…) et l'adoption
/// des notes.
typedef BilanImport = ({String racine, int fichiers, BilanAdoption adoption});

/// Import d'un coffre Obsidian.
///
/// Le coffre d'origine n'est JAMAIS modifié : il est copié dans un
/// nouveau dossier de `dossierParent` (y compris `.obsidian/`, pour
/// pouvoir rouvrir la copie dans Obsidian), puis les notes de la copie
/// sont adoptées (`AdoptionNotes`) : `id:` ULID et `type:` déduit
/// ajoutés, rien d'autre de modifié, tous les liens conservés.
///
/// Le dossier n'apparaît sous son nom définitif qu'une fois la copie et
/// l'adoption terminées : un import interrompu ne laisse qu'un dossier
/// temporaire caché.
class ImportObsidian {
  const new();

  /// Dossiers jamais copiés : corbeille d'Obsidian, dépôt git, index
  /// d'un ancien import.
  static const Set<String> dossiersIgnores = <String>{'.trash', '.git'};

  /// Comme [importer], dans un isolate (l'interface ne gèle pas).
  static Future<Result<BilanImport>> importerEnArrierePlan({
    required String source,
    required String dossierParent,
  }) => Isolate.run(
    () => const ImportObsidian().importer(
      source: source,
      dossierParent: dossierParent,
    ),
  );

  Future<Result<BilanImport>> importer({
    required String source,
    required String dossierParent,
    RegistreTypes? registre,
  }) async {
    final String origine = p.normalize(p.absolute(source));
    final String parent = p.normalize(p.absolute(dossierParent));
    if (!Directory(origine).existsSync()) {
      return Echec<BilanImport>(
        EchecFichier(
          message: 'Le dossier à importer est introuvable.',
          chemin: origine,
        ),
      );
    }
    if (parent == origine || p.isWithin(origine, parent)) {
      return const Echec<BilanImport>(
        EchecValidation(
          message:
              'Le nouveau coffre ne peut pas être créé dans le dossier '
              'importé.',
          champ: 'dossierParent',
        ),
      );
    }

    final Directory temporaire = Directory(
      p.join(parent, '${EcritureAtomique.prefixeTemporaire}${Ulid()}'),
    );
    try {
      await temporaire.create(recursive: true);
      final int fichiers = await _copier(origine, temporaire.path);
      final BilanAdoption adoption = await AdoptionNotes(
        registre ?? RegistreTypes.natif(),
      ).adopter(EntiteRepository(temporaire.path));
      final String nom = CoffreRepository.nomDeDossier(p.basename(origine));
      final String destination = ArchiveCoffre.cheminLibre(
        parent,
        nom.isEmpty ? 'Coffre importé' : nom,
      );
      await temporaire.rename(destination);
      return Succes<BilanImport>((
        racine: destination,
        fichiers: fichiers,
        adoption: adoption,
      ));
    } on Object catch (erreur, pile) {
      try {
        if (temporaire.existsSync()) temporaire.deleteSync(recursive: true);
      } on FileSystemException {
        // Dossier caché laissé en place, sans effet sur les coffres.
      }
      return Echec<BilanImport>(
        EchecFichier(
          message: 'Import du coffre Obsidian impossible.',
          chemin: origine,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }

  /// Copie récursive (liens symboliques ignorés), sans l'index ni les
  /// sauvegardes d'un éventuel coffre Projet Univers. Renvoie le nombre
  /// de fichiers copiés.
  Future<int> _copier(String origine, String destination) async {
    int n = 0;
    Future<void> parcourir(Directory dossier) async {
      for (final FileSystemEntity e in dossier.listSync(followLinks: false)) {
        final String relatif = p
            .split(p.relative(e.path, from: origine))
            .join('/');
        if (dossiersIgnores.contains(p.basename(e.path)) ||
            ArchiveCoffre.estExclu(relatif) ||
            relatif ==
                '${StructureCoffre.dossierTechnique}/'
                    '${StructureCoffre.dossierSauvegardes}') {
          continue;
        }
        final String cible = p.joinAll(<String>[
          destination,
          ...relatif.split('/'),
        ]);
        if (e is Directory) {
          await Directory(cible).create(recursive: true);
          await parcourir(e);
        } else if (e is File) {
          await e.copy(cible);
          n++;
        }
      }
    }

    await parcourir(Directory(origine));
    return n;
  }
}
