import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/toiles/domain/disposition.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesGeneration {
  static const Key recherche = Key('generation.recherche');
  static Key fiche(String id) => Key('generation.fiche.$id');
  static const Key titre = Key('generation.titre');
  static const Key generer = Key('generation.generer');
}

/// Libellé d'une disposition.
String libelleDisposition(AppLocalizations l10n, TypeDisposition t) =>
    switch (t) {
      TypeDisposition.radiale => l10n.dispoRadiale,
      TypeDisposition.arbreVertical => l10n.dispoArbreVertical,
      TypeDisposition.arbreHorizontal => l10n.dispoArbreHorizontal,
      TypeDisposition.genealogie => l10n.dispoGenealogie,
    };

/// Choix d'une génération : fiche, profondeur, relations, disposition,
/// titre. Renvoie `(titre, paramètres)` ou `null`.
class DialogueGeneration extends ConsumerStatefulWidget {
  const new({super.key});

  static Future<(String, ParametresGeneration)?> afficher(
    BuildContext context,
  ) => showDialog<(String, ParametresGeneration)>(
    context: context,
    builder: (BuildContext _) => const DialogueGeneration(),
  );

  @override
  ConsumerState<DialogueGeneration> createState() => _DialogueGenerationState();
}

class _DialogueGenerationState extends ConsumerState<DialogueGeneration> {
  String _filtre = '';
  ResumeFiche? _fiche;
  int _profondeur = 1;
  final Set<String> _types = <String>{};
  TypeDisposition _disposition = TypeDisposition.radiale;
  final TextEditingController _titre = TextEditingController();
  bool _titreModifie = false;

  @override
  void dispose() {
    _titre.dispose();
    super.dispose();
  }

  void _choisir(ResumeFiche f) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() {
      _fiche = f;
      if (!_titreModifie) _titre.text = l10n.generationTitreDefaut(f.titre);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    final String f = _filtre.trim().toLowerCase();
    final List<ResumeFiche> fiches = <ResumeFiche>[
      for (final ResumeFiche x
          in ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[])
        if (f.isEmpty || x.titre.toLowerCase().contains(f)) x,
    ];
    final ResumeFiche? choisie = _fiche;

    return AlertDialog(
      title: Text(l10n.generationTitre),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(l10n.generationFiche, style: theme.textTheme.titleSmall),
              const SizedBox(height: Espacements.xs),
              TextField(
                key: ClesGeneration.recherche,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.toileFichesRecherche,
                  isDense: true,
                ),
                onChanged: (String v) => setState(() => _filtre = v),
              ),
              SizedBox(
                height: 200,
                child: ListView.builder(
                  itemCount: fiches.length,
                  itemBuilder: (BuildContext context, int i) {
                    final ResumeFiche x = fiches[i];
                    final TypeFiche t = registre.typePourFiche(
                      code: x.type,
                      cheminRelatif: x.chemin,
                    );
                    return ListTile(
                      key: ClesGeneration.fiche(x.id),
                      dense: true,
                      selected: choisie?.id == x.id,
                      leading: Icon(
                        ApparenceFiche.icone(t),
                        color: ApparenceFiche.couleur(context, t),
                      ),
                      title: Text(x.titre),
                      onTap: () => _choisir(x),
                    );
                  },
                ),
              ),
              const SizedBox(height: Espacements.m),
              Text(
                l10n.generationProfondeur,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: Espacements.xs),
              SegmentedButton<int>(
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 1, label: Text('1')),
                  ButtonSegment<int>(value: 2, label: Text('2')),
                  ButtonSegment<int>(value: 3, label: Text('3')),
                ],
                selected: <int>{_profondeur},
                onSelectionChanged: (Set<int> s) =>
                    setState(() => _profondeur = s.single),
              ),
              const SizedBox(height: Espacements.m),
              Text(
                l10n.generationDisposition,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: Espacements.xs),
              Wrap(
                spacing: Espacements.s,
                children: <Widget>[
                  for (final TypeDisposition t in TypeDisposition.values)
                    ChoiceChip(
                      label: Text(libelleDisposition(l10n, t)),
                      selected: _disposition == t,
                      onSelected: (_) => setState(() => _disposition = t),
                    ),
                ],
              ),
              const SizedBox(height: Espacements.m),
              Text(l10n.generationTypes, style: theme.textTheme.titleSmall),
              const SizedBox(height: Espacements.xs),
              Wrap(
                spacing: Espacements.s,
                runSpacing: Espacements.xs,
                children: <Widget>[
                  for (final TypeRelation t in catalogue.types)
                    FilterChip(
                      label: Text(libelleRelation(l10n, catalogue, t.code)),
                      selected: _types.contains(t.code),
                      onSelected: (bool v) => setState(
                        () => v ? _types.add(t.code) : _types.remove(t.code),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Espacements.m),
              TextField(
                key: ClesGeneration.titre,
                controller: _titre,
                decoration: InputDecoration(
                  labelText: l10n.generationTitreToile,
                ),
                onChanged: (_) => _titreModifie = true,
              ),
              if (choisie == null)
                Padding(
                  padding: const EdgeInsets.only(top: Espacements.s),
                  child: Text(
                    l10n.generationChoisirFiche,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: ClesGeneration.generer,
          onPressed: choisie == null || _titre.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop((
                  _titre.text.trim(),
                  ParametresGeneration(
                    racine: choisie.id,
                    profondeur: _profondeur,
                    types: <String>{..._types},
                    disposition: _disposition,
                  ),
                )),
          child: Text(l10n.generationAction),
        ),
      ],
    );
  }
}
