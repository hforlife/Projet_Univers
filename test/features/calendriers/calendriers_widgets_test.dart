import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/presentation/champ_date.dart';
import 'package:projet_univers/features/calendriers/presentation/editeur_calendrier.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/presentation/widgets/champ_formulaire.dart';

const Calendrier kalaba = Calendrier(
  code: 'kalaba',
  nom: 'Kalaba',
  mois: <MoisCalendrier>[
    MoisCalendrier('Lunemort', 30),
    MoisCalendrier('Soleilhaut', 30),
  ],
  eres: <Ere>[Ere(code: 'ae', nom: 'Après l’Éclipse', abreviation: 'AE')],
);

void main() {
  Future<void> monter(WidgetTester tester, Widget enfant) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogueCalendriersProvider.overrideWithValue(
            CatalogueCalendriers.depuisConfig(<Object?>[kalaba.versJson()]),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: Scaffold(body: enfant),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('champ date : choisir, afficher, effacer', (
    WidgetTester tester,
  ) async {
    Object? valeur = <String, Object?>{
      'calendrier': 'kalaba',
      'ere': 'ae',
      'annee': 1522,
      'mois': 1,
      'jour': 12,
    };
    await monter(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter maj) => ChampFormulaire(
          definition: const DefinitionChamp(
            cle: 'date_debut',
            type: TypeChamp.date,
          ),
          valeur: valeur,
          surChangement: (Object? v) => maj(() => valeur = v),
        ),
      ),
    );
    expect(find.text('12 Lunemort 1522 AE'), findsOneWidget);

    // Nouvelle date : mois de Soleilhaut, année -800, au mois près.
    await tester.tap(find.byKey(ClesDate.choisir));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ClesDate.annee), '-800');
    await tester.tap(find.byKey(ClesDate.precision));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Au mois près').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mois-kalaba')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soleilhaut').last);
    await tester.pumpAndSettle();
    expect(find.text('Soleilhaut -800 AE'), findsOneWidget); // aperçu
    await tester.tap(find.byKey(ClesDate.valider));
    await tester.pumpAndSettle();
    expect(valeur, <String, Object?>{
      'calendrier': 'kalaba',
      'ere': 'ae',
      'annee': -800,
      'mois': 2,
    });
    expect(find.text('Soleilhaut -800 AE'), findsOneWidget);

    await tester.tap(find.byKey(ClesDate.effacer));
    await tester.pump();
    expect(valeur, isNull);
    expect(find.text('Aucune date'), findsOneWidget);
  });

  testWidgets('champ date : un texte libre reste en lecture seule', (
    WidgetTester tester,
  ) async {
    await monter(
      tester,
      ChampFormulaire(
        definition: const DefinitionChamp(
          cle: 'naissance',
          type: TypeChamp.date,
        ),
        valeur: 'Il y a 800 ans',
        surChangement: (_) {},
      ),
    );
    expect(find.text('Il y a 800 ans'), findsOneWidget);
    expect(find.byKey(ClesDate.choisir), findsNothing);
  });

  testWidgets('éditeur de calendrier : création', (WidgetTester tester) async {
    Calendrier? cree;
    await monter(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () async => cree = await EditeurCalendrier.afficher(
            context,
            codesPris: <String>{'kalaba'},
          ),
          child: const Text('ouvrir'),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    // Sans nom : invalide.
    expect(
      tester
          .widget<FilledButton>(find.byKey(ClesEditeurCalendrier.enregistrer))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(ClesEditeurCalendrier.nom),
      'Calendrier des Marées',
    );
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(ClesEditeurCalendrier.code))
          .controller!
          .text,
      'calendrier_des_marees',
    );
    await tester.enterText(
      find.byKey(ClesEditeurCalendrier.moisNom(0)),
      'Flot',
    );
    await tester.enterText(
      find.byKey(ClesEditeurCalendrier.moisJours(0)),
      '45',
    );
    await tester.enterText(
      find.byKey(ClesEditeurCalendrier.ereAbreviation(0)),
      'AM',
    );
    await tester.enterText(
      find.byKey(ClesEditeurCalendrier.ereDecalage(0)),
      '-3650',
    );
    await tester.pump();
    expect(
      find.textContaining('Aujourd’hui dans ce calendrier'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ClesEditeurCalendrier.enregistrer));
    await tester.pumpAndSettle();

    final Calendrier c = cree!;
    expect(c.code, 'calendrier_des_marees');
    expect(c.mois.first, const MoisCalendrier('Flot', 45));
    expect(c.joursParAn, 45 + 30 + 30);
    expect(c.eres.single.code, 'am');
    expect(c.eres.single.decalageJours, -3650);
  });

  testWidgets('éditeur de calendrier : code déjà pris refusé', (
    WidgetTester tester,
  ) async {
    await monter(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => EditeurCalendrier.afficher(
            context,
            codesPris: <String>{'kalaba'},
          ),
          child: const Text('ouvrir'),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ClesEditeurCalendrier.nom), 'Kalaba');
    await tester.pump();
    expect(find.textContaining('Vérifie le calendrier'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(ClesEditeurCalendrier.enregistrer))
          .onPressed,
      isNull,
    );
  });
}
