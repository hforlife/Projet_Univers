import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/l10n/langues.dart';
import 'package:projet_univers/core/l10n/libelles_type_entite.dart';

void main() {
  group('Internationalisation', () {
    test('le français est la première langue (langue de repli)', () {
      expect(languesSupportees.first, const Locale('fr'));
      expect(languesSupportees, contains(const Locale('en')));
    });

    test('chaque message FR a une description pour les traducteurs', () {
      final Map<String, dynamic> arb = jsonDecode(
        File('lib/core/l10n/app_fr.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final Iterable<String> cles = arb.keys.where(
        (String cle) => !cle.startsWith('@'),
      );
      expect(cles, isNotEmpty);
      for (final String cle in cles) {
        expect(arb['@$cle'], isNotNull, reason: '@$cle manquant');
      }
    });

    test("l'anglais (vide) retombe sur le texte français", () {
      final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
      final AppLocalizations fr = lookupAppLocalizations(const Locale('fr'));
      expect(en.accueilCreerCoffre('simple'), fr.accueilCreerCoffre('simple'));
      expect(fr.accueilCreerCoffre('simple'), 'Créer mon univers');
    });

    test('vocabulaire : « univers » en Mode Simple, « coffre » en Avancé', () {
      final AppLocalizations fr = lookupAppLocalizations(const Locale('fr'));
      expect(fr.accueilCreerCoffre('avance'), 'Créer un coffre');
      expect(fr.espaceFermer('simple'), "Fermer l'univers");
      expect(fr.espaceFermer('avance'), 'Fermer le coffre');
      expect(
        fr.creationDossierFinal('/x/Kaabu', 'simple'),
        "L'univers sera créé dans : /x/Kaabu",
      );
    });

    test('chaque type de fiche a un libellé non vide', () {
      final AppLocalizations fr = lookupAppLocalizations(const Locale('fr'));
      for (final TypeEntite type in TypeEntite.values) {
        expect(type.libelle(fr), isNotEmpty);
      }
      expect(TypeEntite.pouvoir.libelle(fr), 'Système de pouvoir');
    });
  });
}
