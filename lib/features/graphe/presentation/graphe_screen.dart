import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';

/// Graphe en plein écran (ouvert depuis une fiche : vue locale centrée).
class GrapheScreen extends StatelessWidget {
  const new({this.centre, super.key});

  /// Id de la fiche au centre.
  final String? centre;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).sectionGraphe)),
    body: GrapheVue(centreInitial: centre),
  );
}
