import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/l10n/langues.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/core/theme/theme_app.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Widget racine : thème, langue et routage.
class ProjetUniversApp extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter routeur = ref.watch(routeurProvider);
    final PreferencesApp preferences = ref.watch(preferencesControleurProvider);

    return MaterialApp.router(
      onGenerateTitle: (BuildContext context) =>
          AppLocalizations.of(context).appTitre,
      debugShowCheckedModeBanner: false,
      theme: ThemeApp.clair,
      darkTheme: ThemeApp.sombre,
      themeMode: preferences.modeTheme.themeMode,
      locale: preferences.langue.locale,
      supportedLocales: languesSupportees,
      localizationsDelegates: const <LocalizationsDelegate<Object?>>[
        // Traductions des widgets de package:material_ui et cupertino_ui
        // (boutons retour, dialogues…). Celles de AppLocalizations visent
        // l'ancien package:flutter/material, encore utilisé par certains
        // paquets.
        ...GlobalMaterialLocalizations.delegates,
        ...AppLocalizations.localizationsDelegates,
      ],
      routerConfig: routeur,
      // Pont vers l'ancien package:flutter/material, encore utilisé par
      // l'éditeur (re_editor) et l'aperçu (flutter_markdown_plus) : il leur
      // transmet notre thème et nos traductions Material. Utilitaire
      // temporaire par conception (d'où la dépréciation) : à retirer quand
      // ces paquets auront migré vers package:material_ui.
      builder: (BuildContext context, Widget? enfant) {
        // Taille du texte choisie dans les Paramètres, en plus de celle du
        // système (accessibilité).
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(
              mq.textScaler.scale(1) * ref.watch(tailleTexteProvider),
            ),
          ),
          // Dépréciation assumée : pont temporaire (voir ci-dessus).
          // ignore: deprecated_member_use
          child: MaterialUiCompatibilityBridge(
            child: PorteeModeInterface(
              mode: preferences.modeInterface,
              child: enfant ?? const SizedBox(),
            ),
          ),
        );
      },
    );
  }
}
