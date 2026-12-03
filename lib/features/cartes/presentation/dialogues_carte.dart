import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/presentation/peintre_carte.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';

/// Clés des tests.
abstract final class ClesDialoguesCarte {
  static const Key fiche = Key('carte.dialogue.fiche');
  static const Key libelle = Key('carte.dialogue.libelle');
  static const Key duree = Key('carte.dialogue.duree');
  static const Key valider = Key('carte.dialogue.valider');
}

/// Libellé d'une icône de repère.
String libelleIcone(AppLocalizations l10n, IconeRepere i) => switch (i) {
  IconeRepere.royaume => l10n.carteIconeRoyaume,
  IconeRepere.region => l10n.carteIconeRegion,
  IconeRepere.ville => l10n.carteIconeVille,
  IconeRepere.village => l10n.carteIconeVillage,
  IconeRepere.batiment => l10n.carteIconeBatiment,
  IconeRepere.nature => l10n.carteIconeNature,
  IconeRepere.autre => l10n.carteIconeAutre,
};

/// Icône d'après la catégorie d'une fiche Lieu (`categorie: ville`).
IconeRepere iconePourFiche(Entite? fiche) =>
    IconeRepere.depuisCode(fiche?.donnees['categorie']);

/// Pose ou modifie un repère : fiche liée, nom, icône, sous-carte.
Future<Repere?> dialogueRepere(
  BuildContext context,
  WidgetRef ref,
  Repere repere, {
  required Carte carte,
}) => showDialog<Repere>(
  context: context,
  builder: (BuildContext context) =>
      _DialogueRepere(repere: repere, carte: carte),
);

class _DialogueRepere extends ConsumerStatefulWidget {
  const new({required this.repere, required this.carte});

  final Repere repere;
  final Carte carte;

  @override
  ConsumerState<_DialogueRepere> createState() => _EtatDialogueRepere();
}

class _EtatDialogueRepere extends ConsumerState<_DialogueRepere> {
  late String? _ficheId = widget.repere.ficheId;
  late final TextEditingController _libelle = TextEditingController(
    text: widget.repere.libelle,
  );
  late IconeRepere _icone = widget.repere.icone;
  late String? _sousCarte = widget.repere.sousCarte;

  @override
  void dispose() {
    _libelle.dispose();
    super.dispose();
  }

  void _choisirFiche(ResumeFiche f) {
    final Entite? e = ref.read(entiteServiceProvider)?.lireImmediat(f.chemin);
    setState(() {
      _ficheId = f.id;
      _libelle.text = f.titre;
      _icone = iconePourFiche(e);
    });
  }

  void _valider() => Navigator.of(context).pop(
    Repere(
      id: widget.repere.id,
      position: widget.repere.position,
      ficheId: _ficheId,
      libelle: _libelle.text.trim(),
      icone: _icone,
      sousCarte: _sousCarte,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<ResumeFiche> fiches =
        ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
    final List<Carte> cartes =
        ref.watch(cartesProvider).value ?? const <Carte>[];
    String initial = '';
    for (final ResumeFiche f in fiches) {
      if (f.id == _ficheId) initial = f.titre;
    }
    return AlertDialog(
      title: Text(l10n.carteRepereTitre),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Autocomplete<ResumeFiche>(
                initialValue: TextEditingValue(text: initial),
                displayStringForOption: (ResumeFiche f) => f.titre,
                optionsBuilder: (TextEditingValue v) {
                  final String q = v.text.trim().toLowerCase();
                  // Les lieux d'abord.
                  return <ResumeFiche>[
                    ...fiches.where(
                      (ResumeFiche f) =>
                          f.type == 'lieu' && f.titre.toLowerCase().contains(q),
                    ),
                    ...fiches.where(
                      (ResumeFiche f) =>
                          f.type != 'lieu' && f.titre.toLowerCase().contains(q),
                    ),
                  ].take(30);
                },
                onSelected: _choisirFiche,
                fieldViewBuilder:
                    (
                      BuildContext context,
                      TextEditingController controleur,
                      FocusNode focus,
                      VoidCallback valider,
                    ) => TextField(
                      key: ClesDialoguesCarte.fiche,
                      controller: controleur,
                      focusNode: focus,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: l10n.carteRepereFiche,
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (String t) {
                        if (t.isEmpty) setState(() => _ficheId = null);
                      },
                      onSubmitted: (_) => valider(),
                    ),
              ),
              const SizedBox(height: Espacements.m),
              TextField(
                key: ClesDialoguesCarte.libelle,
                controller: _libelle,
                decoration: InputDecoration(labelText: l10n.carteRepereLibelle),
              ),
              const SizedBox(height: Espacements.m),
              DropdownButtonFormField<IconeRepere>(
                initialValue: _icone,
                decoration: InputDecoration(labelText: l10n.carteRepereIcone),
                items: <DropdownMenuItem<IconeRepere>>[
                  for (final IconeRepere i in IconeRepere.values)
                    DropdownMenuItem<IconeRepere>(
                      value: i,
                      child: Row(
                        children: <Widget>[
                          Icon(iconeRepere(i), size: 18),
                          const SizedBox(width: Espacements.s),
                          Text(libelleIcone(l10n, i)),
                        ],
                      ),
                    ),
                ],
                onChanged: (IconeRepere? i) =>
                    setState(() => _icone = i ?? IconeRepere.autre),
              ),
              const SizedBox(height: Espacements.m),
              DropdownButtonFormField<String?>(
                initialValue: _sousCarte,
                decoration: InputDecoration(
                  labelText: l10n.carteRepereSousCarte,
                ),
                items: <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(child: Text(l10n.carteAucune)),
                  for (final Carte c in cartes)
                    if (c.chemin != widget.carte.chemin)
                      DropdownMenuItem<String?>(
                        value: c.chemin,
                        child: Text(c.titre),
                      ),
                ],
                onChanged: (String? c) => setState(() => _sousCarte = c),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.carteDialogueAnnuler),
        ),
        FilledButton(
          key: ClesDialoguesCarte.valider,
          onPressed: _valider,
          child: Text(l10n.carteDialogueValider),
        ),
      ],
    );
  }
}

/// Couleurs proposées pour les zones et les trajets.
const List<Color> couleursTraces = <Color>[
  Color(0xFF4A90D9),
  Color(0xFF3FA66B),
  Color(0xFFE0A030),
  Color(0xFFD9534F),
  Color(0xFF8E6BBF),
  Color(0xFF6B6B6B),
];

/// Nom, couleur (et durée pour un trajet) d'une zone ou d'un trajet.
Future<Trace?> dialogueTrace(
  BuildContext context,
  Trace trace, {
  required bool trajet,
}) => showDialog<Trace>(
  context: context,
  builder: (BuildContext context) =>
      _DialogueTrace(trace: trace, trajet: trajet),
);

class _DialogueTrace extends StatefulWidget {
  const new({required this.trace, required this.trajet});

  final Trace trace;
  final bool trajet;

  @override
  State<_DialogueTrace> createState() => _EtatDialogueTrace();
}

class _EtatDialogueTrace extends State<_DialogueTrace> {
  late final TextEditingController _libelle = TextEditingController(
    text: widget.trace.libelle,
  );
  late final TextEditingController _duree = TextEditingController(
    text: widget.trace.duree,
  );
  late Color _couleur = widget.trace.couleur;

  @override
  void dispose() {
    _libelle.dispose();
    _duree.dispose();
    super.dispose();
  }

  void _valider() => Navigator.of(context).pop(
    widget.trace.copier(
      libelle: _libelle.text.trim(),
      duree: widget.trajet ? _duree.text.trim() : '',
      couleur: _couleur,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.trajet ? l10n.carteOutilTrajet : l10n.carteOutilZone),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: ClesDialoguesCarte.libelle,
                controller: _libelle,
                autofocus: true,
                decoration: InputDecoration(labelText: l10n.carteLibelle),
              ),
              if (widget.trajet) ...<Widget>[
                const SizedBox(height: Espacements.m),
                TextField(
                  key: ClesDialoguesCarte.duree,
                  controller: _duree,
                  decoration: InputDecoration(labelText: l10n.carteDuree),
                ),
              ],
              const SizedBox(height: Espacements.m),
              Text(l10n.carteCouleur),
              const SizedBox(height: Espacements.xs),
              Wrap(
                spacing: Espacements.s,
                children: <Widget>[
                  for (final Color c in couleursTraces)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _couleur = c),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: c == _couleur ? 3 : 1,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.carteDialogueAnnuler),
        ),
        FilledButton(
          key: ClesDialoguesCarte.valider,
          onPressed: _valider,
          child: Text(l10n.carteDialogueValider),
        ),
      ],
    );
  }
}

/// Demande un texte (nom de carte, date d'un fond).
Future<String?> dialogueTexte(
  BuildContext context, {
  required String titre,
  required String libelle,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (BuildContext context) =>
      _DialogueTexte(titre: titre, libelle: libelle, initial: initial),
);

class _DialogueTexte extends StatefulWidget {
  const new({
    required this.titre,
    required this.libelle,
    required this.initial,
  });

  final String titre;
  final String libelle;
  final String initial;

  @override
  State<_DialogueTexte> createState() => _EtatDialogueTexte();
}

class _EtatDialogueTexte extends State<_DialogueTexte> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.titre),
      content: TextField(
        key: ClesDialoguesCarte.libelle,
        controller: _c,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.libelle),
        onSubmitted: (String v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.carteDialogueAnnuler),
        ),
        FilledButton(
          key: ClesDialoguesCarte.valider,
          onPressed: () => Navigator.of(context).pop(_c.text.trim()),
          child: Text(l10n.carteDialogueValider),
        ),
      ],
    );
  }
}
