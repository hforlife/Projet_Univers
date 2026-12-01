import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<(ProviderContainer, SharedPreferences)> conteneur(
    Map<String, Object> initial,
  ) async {
    SharedPreferences.setMockInitialValues(initial);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ProviderContainer c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    return (c, prefs);
  }

  test('taille du texte : 100 % par défaut, changée et enregistrée', () async {
    final (ProviderContainer c, SharedPreferences prefs) = await conteneur(
      <String, Object>{},
    );
    expect(c.read(tailleTexteProvider), 1);
    await c.read(tailleTexteProvider.notifier).changer(1.3);
    expect(c.read(tailleTexteProvider), 1.3);
    expect(prefs.getDouble(TailleTexte.cle), 1.3);
  });

  test('taille du texte : une valeur inconnue revient à 100 %', () async {
    final (ProviderContainer c, _) = await conteneur(<String, Object>{
      TailleTexte.cle: 4.0,
    });
    expect(c.read(tailleTexteProvider), 1);
  });
}
