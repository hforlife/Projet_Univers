import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/export/application/preparation_pdf.dart';
import 'package:projet_univers/features/export/data/generateur_pdf.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';

/// Polices du PDF, lues dans les ressources de l'appli.
Future<PolicesPdf> chargerPolicesPdf([AssetBundle? bundle]) async {
  final AssetBundle b = bundle ?? rootBundle;
  return (
    normale: await b.load('assets/polices/NotoSans-Regular.ttf'),
    grasse: await b.load('assets/polices/NotoSans-Bold.ttf'),
    italique: await b.load('assets/polices/NotoSans-Italic.ttf'),
  );
}

/// Export d'une fiche en PDF depuis l'interface.
abstract final class ActionsExport {
  /// Fiche → [DocumentFiche] (champs, relations et libellés traduits,
  /// images lues) ; `null` sans coffre ouvert.
  static DocumentFiche? preparerDocument(
    BuildContext context,
    WidgetRef ref,
    Entite fiche,
  ) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String locale = Localizations.localeOf(context).toLanguageTag();
    final CoffreOuvert? ouvert = ref.read(coffreOuvertControleurProvider);
    final depot = ref.read(entiteServiceProvider)?.depot;
    if (ouvert == null || depot == null) return null;
    final TypeFiche type = ref
        .read(registreTypesProvider)
        .typePourFiche(code: fiche.codeType, cheminRelatif: fiche.chemin);
    final catalogue = ref.read(catalogueRelationsProvider);
    return PreparationPdf.preparer(
      fiche: fiche,
      type: type,
      depot: depot,
      calendriers: ref.read(catalogueCalendriersProvider),
      libelles: (
        type: ApparenceFiche.libelleType(l10n, type),
        alias: l10n.ficheAlias,
        relations: l10n.relationsTitre,
        tags: l10n.ficheTags,
        oui: l10n.exportOui,
        non: l10n.exportNon,
        champ: (c) => ApparenceFiche.libelleChamp(l10n, c),
        option: (v) => ApparenceFiche.libelleOption(l10n, v),
        relation: (code) => libelleRelation(l10n, catalogue, code),
      ),
      pied:
          '${ouvert.coffre.nom} · '
          '${DateFormat.yMMMMd(locale).format(DateTime.now())}',
    );
  }

  /// Prépare, génère (dans un isolate) puis enregistre le PDF de
  /// [fiche] ; un message dit où il a été écrit.
  static Future<void> exporterFichePdf(
    BuildContext context,
    WidgetRef ref,
    Entite fiche,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context);
    final DocumentFiche? doc = preparerDocument(context, ref, fiche);
    if (doc == null) return;

    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String base = CoffreRepository.nomDeDossier(fiche.titre);
    final String nom = '${base.isEmpty ? 'Fiche' : base}.pdf';
    final String? destination = plateforme.coffresDansDossierAppli
        ? p.join(await plateforme.dossierExports(), nom)
        : await plateforme.choisirDestinationPdf(nomSuggere: nom);
    if (destination == null) return;

    messager.showSnackBar(SnackBar(content: Text(l10n.exportPdfEnCours)));
    try {
      final Uint8List octets = await GenerateurPdf.genererEnArrierePlan(
        doc,
        await chargerPolicesPdf(),
      );
      await EcritureAtomique.ecrireOctets(destination, octets);
      messager
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.exportPdfTermine(destination))),
        );
    } on Object catch (erreur, pile) {
      final Failure echec = EchecFichier(
        message: 'Export PDF impossible.',
        chemin: destination,
        cause: erreur,
        pileAppels: pile,
      );
      JournalErreurs.consigner(echec);
      messager.hideCurrentSnackBar();
      if (context.mounted) afficherEchec(context, echec);
    }
  }
}
