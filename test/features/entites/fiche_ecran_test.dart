import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/presentation/editeur/editeur_markdown.dart';
import 'package:projet_univers/features/entites/presentation/fiche_screen.dart';
import 'package:projet_univers/features/parametres/data/preferences_repository.dart';
import 'package:re_editor/re_editor.dart';

import '../../helpers/pump_app.dart';

const String chemin = 'Personnages/Soundiata.md';
const String texteInitial =
    '---\nid: 01JD3Q8Z5K7M2N4P6R8T0V2X00\ntype: personnage\n'
    'titre: Soundiata\n---\nFondateur du [[Mali]].\n';

/// Service de fiches en mémoire : aucune entrée-sortie, réponses
/// immédiates. Les écritures réelles sont testées dans
/// entite_service_test.dart ; ici on teste l'ÉCRAN.
class ServiceEnMemoire extends EntiteService {
  new(IndexCoffre index)
    : super(
        depot: const EntiteRepository('/coffre'),
        indexeur: IndexeurFiches(index, RegistreTypes.natif()),
      );

  final Map<String, String> fichiers = <String, String>{chemin: texteInitial};
  final List<String> enregistrements = <String>[];

  @override
  Future<Result<Entite>> lire(String c) async =>
      SerialiseurFiche.lire(fichiers[c]!, chemin: c);

  @override
  Future<Result<Entite>> enregistrer(Entite entite) async {
    final String texte = SerialiseurFiche.ecrire(entite);
    fichiers[entite.chemin!] = texte;
    enregistrements.add(texte);
    return SerialiseurFiche.lire(texte, chemin: entite.chemin!);
  }
}

void main() {
  late IndexCoffre index;
  late ServiceEnMemoire service;

  setUp(() {
    index = IndexCoffre.memoire();
    service = ServiceEnMemoire(index);
  });
  tearDown(() => index.close());

  late StreamController<LotChangements> externes;
  setUp(() => externes = StreamController<LotChangements>.broadcast());
  tearDown(() => externes.close());

  Future<void> ouvrirFiche(
    WidgetTester tester, {
    Size taille = const Size(1400, 900),
    Map<String, Object> preferences = const <String, Object>{},
  }) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ProviderContainer c = await monterApp(
      tester,
      preferencesInitiales: preferences,
      overrides: [
        entiteServiceProvider.overrideWithValue(service),
        changementsExternesProvider.overrideWith((Ref ref) => externes.stream),
      ],
    );
    unawaited(
      c
          .read(routeurProvider)
          .push(
            Uri(
              path: RouteApp.fiche.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreChemin: chemin,
              },
            ).toString(),
          ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // La colonne de droite arrive une image après le texte.
    await tester.pump();
  }

  /// Démonte l'écran sans minuteur restant.
  ///
  /// re_editor (0.10.0) programme, sur mobile, un `Future.delayed` de
  /// 100 ms au moment du focus, et ne l'annule pas à la destruction : on
  /// le laisse s'écouler AVANT de démonter, puis on retire le focus (ce
  /// qui arrête le clignotement du curseur).
  Future<void> demonter(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 200));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  testWidgets('grand écran : en-tête, onglets, colonne des liens', (
    WidgetTester tester,
  ) async {
    await ouvrirFiche(tester);
    expect(find.byType(FicheScreen), findsOneWidget);
    expect(find.byType(CodeEditor), findsOneWidget);
    // Mode Simple (par défaut) : l'aperçu est masqué.
    expect(
      tester.widget<EditeurMarkdown>(find.byType(EditeurMarkdown)).disposition,
      DispositionEditeur.onglets,
    );
    // Colonne de droite : graphe local, relations, rétroliens.
    expect(find.text('Rétroliens'), findsOneWidget);
    expect(find.text('Graphe local'), findsOneWidget);
    // Onglets : le texte (« Histoire »), un par champ long, la fiche.
    expect(find.byType(TabBar), findsOneWidget);
    for (final String o in <String>['Histoire', 'Apparence', 'Fiche']) {
      expect(find.widgetWithText(Tab, o), findsOneWidget);
    }
    expect(find.widgetWithText(Tab, 'Relations'), findsNothing);

    // L'aperçu s'affiche et se masque. (Sans focus : re_editor laisse
    // tourner le clignotement du curseur d'un éditeur détruit.)
    await tester.pump(const Duration(milliseconds: 200));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(ClesFicheEcran.apercu));
    await tester.pump();
    expect(
      tester.widget<EditeurMarkdown>(find.byType(EditeurMarkdown)).disposition,
      DispositionEditeur.coteACote,
    );
    expect(find.textContaining('Mali', findRichText: true), findsWidgets);
    await tester.tap(find.byKey(ClesFicheEcran.apercu));
    await tester.pump();
    expect(
      tester.widget<EditeurMarkdown>(find.byType(EditeurMarkdown)).disposition,
      DispositionEditeur.onglets,
    );

    // Des champs vides : « Compléter » mène à l'onglet « Fiche ».
    await tester.tap(find.byKey(ClesFicheEcran.completer));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final TabBar barre = tester.widget<TabBar>(find.byType(TabBar));
    expect(barre.controller!.index, barre.tabs.length - 1);
    expect(find.byKey(ClesFicheEcran.champ('statut')), findsOneWidget);
    // Mode Simple : pas de champ personnalisé.
    expect(find.text('Ajouter un champ'), findsNothing);
    await demonter(tester);
  });

  testWidgets('Mode Avancé : aperçu affiché par défaut', (
    WidgetTester tester,
  ) async {
    await ouvrirFiche(
      tester,
      preferences: <String, Object>{ClesPreferences.modeInterface: 'avance'},
    );
    expect(
      tester.widget<EditeurMarkdown>(find.byType(EditeurMarkdown)).disposition,
      DispositionEditeur.coteACote,
    );
    // L'en-tête « Graphe local » garde son sélecteur de profondeur.
    expect(find.byKey(ClesFicheEcran.profondeurGraphe), findsOneWidget);
    // Champs personnalisés : proposés dans l'onglet « Fiche ».
    await tester.tap(find.byKey(ClesFicheEcran.completer));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Ajouter un champ'), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('mobile : onglets Histoire / … / Fiche / Relations', (
    WidgetTester tester,
  ) async {
    await ouvrirFiche(tester, taille: const Size(400, 800));
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Relations'), findsOneWidget);
    expect(find.text('Édition'), findsOneWidget);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(
      tester.widget<EditeurMarkdown>(find.byType(EditeurMarkdown)).disposition,
      DispositionEditeur.onglets,
    );
    await demonter(tester);
  });

  testWidgets('sauvegarde automatique 2 s après la dernière frappe', (
    WidgetTester tester,
  ) async {
    await ouvrirFiche(tester);
    await tester.enterText(find.byKey(ClesFicheEcran.titre), 'Soundiata K');
    await tester.pump(const Duration(milliseconds: 1500));
    // Nouvelle frappe : le délai repart de zéro.
    await tester.enterText(find.byKey(ClesFicheEcran.titre), 'Soundiata Keïta');
    await tester.pump(const Duration(milliseconds: 1500));
    expect(service.enregistrements, isEmpty);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(service.enregistrements, hasLength(1));
    // Seul le titre a changé dans le fichier.
    expect(
      service.enregistrements.single,
      texteInitial.replaceFirst('titre: Soundiata', 'titre: Soundiata Keïta'),
    );
    await demonter(tester);
  });

  testWidgets('mode concentration : le texte seul', (
    WidgetTester tester,
  ) async {
    await ouvrirFiche(tester);
    await tester.tap(find.byKey(ClesFicheEcran.concentration));
    await tester.pump();
    expect(
      tester.widget<EditeurMarkdown>(find.byType(EditeurMarkdown)).disposition,
      DispositionEditeur.concentration,
    );
    expect(find.text('Rétroliens'), findsNothing);
    expect(find.byKey(ClesFicheEcran.titre), findsNothing);
    expect(find.byKey(const Key('editeur.mots')), findsOneWidget);
    // Le même éditeur a été déplacé, pas recréé.
    expect(find.byType(CodeEditor), findsOneWidget);

    await tester.tap(find.byKey(ClesFicheEcran.concentration));
    await tester.pump();
    await tester.pump(); // Colonne de droite : une image plus tard.
    expect(find.text('Rétroliens'), findsOneWidget);
    await demonter(tester);
  });

  group('Modification hors de l’appli', () {
    const String externe =
        '---\nid: 01JD3Q8Z5K7M2N4P6R8T0V2X00\ntype: personnage\n'
        'titre: Soundiata Keïta\n---\nRoi du [[Mali]].\n';

    Future<void> signaler(WidgetTester tester) async {
      externes.add((chemins: <String>{chemin}, complet: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('sans frappe en attente : la fiche se recharge', (
      WidgetTester tester,
    ) async {
      await ouvrirFiche(tester);
      // L'appli voit aussi ses propres écritures : sans effet.
      await signaler(tester);
      expect(find.text('Soundiata Keïta'), findsNothing);

      service.fichiers[chemin] = externe;
      await signaler(tester);
      expect(find.text('Soundiata Keïta'), findsWidgets);
      expect(
        find.text('Fiche rechargée : elle a été modifiée hors de l’appli.'),
        findsOneWidget,
      );
      expect(find.byKey(ClesFicheEcran.conflitExterne), findsNothing);
      await demonter(tester);
    });

    testWidgets('avec des frappes en attente : l’auteur choisit', (
      WidgetTester tester,
    ) async {
      await ouvrirFiche(tester);
      await tester.enterText(find.byKey(ClesFicheEcran.titre), 'Mari Djata');
      await tester.pump();
      service.fichiers[chemin] = externe;
      await signaler(tester);
      expect(find.byKey(ClesFicheEcran.conflitExterne), findsOneWidget);
      // Rien n'a été écrasé dans un sens ou dans l'autre.
      expect(service.enregistrements, isEmpty);

      await tester.tap(find.text('Recharger le fichier'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(ClesFicheEcran.conflitExterne), findsNothing);
      expect(find.text('Soundiata Keïta'), findsWidgets);
      // La version externe est gardée : plus rien à enregistrer.
      await tester.pump(const Duration(seconds: 3));
      expect(service.enregistrements, isEmpty);
      await demonter(tester);
    });
  });
}
