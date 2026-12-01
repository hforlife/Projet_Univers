import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/toiles_vue.dart';

/// Parcours déclenchés depuis l'espace de travail.
abstract final class ActionsFiches {
  /// Largeur à partir de laquelle les fiches s'ouvrent dans des onglets
  /// (sinon, chaque fiche est un écran, comme sur mobile).
  static const double largeurOnglets = 840;

  /// Ouvre la fiche [chemin] : dans un onglet de l'espace sur grand écran,
  /// dans un nouvel écran sinon.
  ///
  /// Un chemin de toile (`.canvas`) ouvre la toile.
  static Future<void> ouvrir(BuildContext context, String chemin) async {
    if (chemin.toLowerCase().endsWith(Toile.extension)) {
      ActionsToiles.ouvrir(context, chemin);
      return;
    }
    if (MediaQuery.sizeOf(context).width >= largeurOnglets) {
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(ongletsProvider.notifier).ouvrir(chemin);
      // Depuis un écran posé au-dessus de l'espace : on y revient.
      final GoRouter routeur = GoRouter.of(context);
      if (routeur.state.uri.path != RouteApp.espace.chemin) {
        routeur.go(RouteApp.espace.chemin);
      }
      return;
    }
    await context.push(
      Uri(
        path: RouteApp.fiche.chemin,
        queryParameters: <String, String>{RouteApp.parametreChemin: chemin},
      ).toString(),
    );
  }

  /// Chemin de la fiche qui répond au nom [nom] (titre ou alias, sans
  /// tenir compte de la casse), ou `null`.
  static String? cheminPourNom(List<NomFiche> noms, String nom) {
    final String n = Wikilien.cleCible(nom);
    String? parAlias;
    for (final NomFiche f in noms) {
      if (Wikilien.normaliser(f.nom) != n) continue;
      if (!f.estAlias) return f.chemin;
      parAlias ??= f.chemin;
    }
    for (final NomFiche f in noms) {
      final String fichier = Wikilien.normaliser(
        f.chemin.split('/').last.replaceFirst(RegExp(r'\.md$'), ''),
      );
      if (fichier == n) return f.chemin;
    }
    if (parAlias != null || !n.contains('/')) return parAlias;
    // Lien par chemin (`[[Lieux/Niani]]`) : la fiche la moins profonde.
    String? parChemin;
    for (final NomFiche f in noms) {
      if (f.estAlias || !Wikilien.clesChemin(f.chemin).contains(n)) continue;
      if (parChemin == null ||
          '/'.allMatches(f.chemin).length < '/'.allMatches(parChemin).length) {
        parChemin = f.chemin;
      }
    }
    return parChemin;
  }

  /// Clic sur un lien `[[nom]]` : ouvre la fiche, ou propose de la créer
  /// si elle n'existe pas (lien cassé).
  static Future<void> ouvrirParNom(
    BuildContext context,
    WidgetRef ref,
    String nom,
  ) async {
    // Fiches, puis toiles.
    final List<NomFiche> noms = ref.read(nomsLiablesProvider);
    final String? chemin = cheminPourNom(noms, nom);
    if (chemin != null) {
      await ouvrir(context, chemin);
      return;
    }

    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool creer = await DialoguesFiche.confirmer(
      context,
      titre: l10n.lienCasseTitre,
      message: l10n.lienCasseMessage(nom),
      action: l10n.actionCreer,
    );
    if (!creer || !context.mounted) return;
    await creerAvecTitre(context, ref, nom);
  }

  /// Crée une fiche intitulée [titre] (choix du type) puis l'ouvre.
  static Future<void> creerAvecTitre(
    BuildContext context,
    WidgetRef ref,
    String titre,
  ) async {
    final ChoixType? choix = await DialoguesFiche.choisirType(
      context,
      ref.read(registreTypesProvider),
    );
    if (choix == null || !context.mounted) return;
    final TypeFiche? type = switch (choix) {
      TypeExistant(:final TypeFiche type) => type,
      NouveauType() => await _creerType(context, ref),
    };
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (type == null || service == null || !context.mounted) return;
    final Result<Entite> r = await service.creer(type: type, titre: titre);
    if (!context.mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        await ouvrir(context, valeur.chemin!);
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// « Nouvelle fiche » : choix du type (ou création d'un type), titre,
  /// création du fichier, puis ouverture de la fiche.
  static Future<void> creer(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ChoixType? choix = await DialoguesFiche.choisirType(
      context,
      ref.read(registreTypesProvider),
    );
    if (choix == null || !context.mounted) return;

    final TypeFiche? type = switch (choix) {
      TypeExistant(:final TypeFiche type) => type,
      NouveauType() => await _creerType(context, ref),
    };
    if (type == null || !context.mounted) return;

    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.ficheNouvelle,
      libelle: l10n.ficheTitre,
      messageVide: l10n.ficheTitreVide,
    );
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (titre == null || service == null || !context.mounted) return;

    final Result<Entite> r = await service.creer(type: type, titre: titre);
    if (!context.mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        await ouvrir(context, valeur.chemin!);
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// Demande un nom, ajoute le type à `config.json` et le renvoie.
  static Future<TypeFiche?> _creerType(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final RegistreTypes registre = ref.read(registreTypesProvider);
    final String? libelle = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.typeNouveauTitre,
      libelle: l10n.typeNouveauLibelle,
      messageVide: l10n.typeNouveauInvalide,
      valider: (String v) =>
          registre.codeTypeDisponible(DefinitionChamp.cleDepuisLibelle(v))
          ? null
          : l10n.typeNouveauInvalide,
    );
    if (libelle == null) return null;
    final String code = DefinitionChamp.cleDepuisLibelle(libelle);
    final Result<Object?> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .modifierConfig(
          (ConfigCoffre c) => c.copyWith(
            typesPersonnalises: <Object?>[
              ...c.typesPersonnalises,
              <String, Object?>{
                'code': code,
                'libelle': libelle,
                'dossier': CoffreRepository.nomDeDossier(libelle),
                'champs': const <Object?>[],
              },
            ],
          ),
        );
    if (r case Echec<Object?>(:final Failure failure)) {
      if (context.mounted) afficherEchec(context, failure);
      return null;
    }
    return ref.read(registreTypesProvider).type(code);
  }
}
