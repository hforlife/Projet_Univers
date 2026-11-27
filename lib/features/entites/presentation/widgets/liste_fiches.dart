import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';

/// Fiches du coffre ouvert, filtrables par type.
///
/// Ce n'est pas un widget défilant : il s'insère dans la liste de
/// l'espace de travail.
class ListeFiches extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ListeFiches> createState() => _ListeFichesState();
}

class _ListeFichesState extends ConsumerState<ListeFiches> {
  /// Code du type filtré, `null` pour toutes les fiches.
  String? _filtre;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final AsyncValue<BilanSynchronisation?> synchro = ref.watch(
      synchronisationFichesProvider,
    );
    final List<ResumeFiche> fiches =
        ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
    final Set<String> presents = <String>{
      for (final ResumeFiche f in fiches) f.type,
    };
    final List<ResumeFiche> visibles = <ResumeFiche>[
      for (final ResumeFiche f in fiches)
        if (_filtre == null || f.type == _filtre) f,
    ];
    final int sansId = synchro.value?.sansIdentifiant ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (synchro.isLoading) const LinearProgressIndicator(),
        if (sansId > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: Espacements.s),
            child: Text(l10n.espaceFichesSansId('$sansId')),
          ),
        if (fiches.isEmpty && !synchro.isLoading)
          Card(
            child: ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: Text(l10n.espaceAucuneFiche),
              subtitle: Text(l10n.espaceAucuneFicheDetail),
            ),
          )
        else ...<Widget>[
          Wrap(
            spacing: Espacements.s,
            runSpacing: Espacements.s,
            children: <Widget>[
              ChoiceChip(
                label: Text('${l10n.espaceToutes} (${fiches.length})'),
                selected: _filtre == null,
                onSelected: (_) => setState(() => _filtre = null),
              ),
              for (final TypeFiche t in registre.types)
                if (presents.contains(t.code))
                  ChoiceChip(
                    avatar: Icon(
                      ApparenceFiche.icone(t),
                      color: ApparenceFiche.couleur(context, t),
                    ),
                    label: Text(ApparenceFiche.libelleType(l10n, t)),
                    selected: _filtre == t.code,
                    onSelected: (_) => setState(() => _filtre = t.code),
                  ),
            ],
          ),
          const SizedBox(height: Espacements.s),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                for (final ResumeFiche f in visibles)
                  _TuileFiche(
                    key: ValueKey<String>(f.id),
                    fiche: f,
                    type: registre.typePourFiche(
                      code: f.type,
                      cheminRelatif: f.chemin,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TuileFiche extends StatelessWidget {
  const new({required this.fiche, required this.type, super.key});

  final ResumeFiche fiche;
  final TypeFiche type;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(
      ApparenceFiche.icone(type),
      color: ApparenceFiche.couleur(context, type),
    ),
    title: Text(fiche.titre),
    subtitle: Text(fiche.chemin, maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: () => ActionsFiches.ouvrir(context, fiche.chemin),
  );
}
