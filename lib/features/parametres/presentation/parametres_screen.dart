import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/aide/presentation/section_aide.dart';
import 'package:projet_univers/features/calendriers/presentation/section_calendriers.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/section_coffre.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/selecteur_langue.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/selecteur_mode_interface.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/selecteur_taille_texte.dart';
import 'package:projet_univers/features/parametres/presentation/widgets/selecteur_theme.dart';

/// Écran des paramètres : mode, langue, thème, texte, univers ouvert,
/// calendriers.
class ParametresScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.parametresTitre)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
          child: ListView(
            padding: const EdgeInsets.all(Espacements.m),
            children: const <Widget>[
              SelecteurModeInterface(),
              SizedBox(height: Espacements.l),
              SelecteurLangue(),
              SizedBox(height: Espacements.l),
              SelecteurTheme(),
              SizedBox(height: Espacements.l),
              SelecteurTailleTexte(),
              SizedBox(height: Espacements.l),
              SectionAide(),
              SizedBox(height: Espacements.l),
              SectionCoffre(),
              SizedBox(height: Espacements.l),
              SectionCalendriers(),
            ],
          ),
        ),
      ),
    );
  }
}
