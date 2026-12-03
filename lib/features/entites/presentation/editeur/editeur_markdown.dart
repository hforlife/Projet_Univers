import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/compteur_mots.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/suggestions_liens.dart';
import 'package:projet_univers/features/entites/presentation/editeur/apercu_markdown.dart';
import 'package:projet_univers/features/entites/presentation/editeur/coloration_markdown.dart';
import 'package:re_editor/re_editor.dart';

/// Disposition de l'éditeur.
enum DispositionEditeur {
  /// Éditeur et aperçu côte à côte (grand écran).
  coteACote,

  /// Un seul panneau, avec bascule édition / aperçu (mobile).
  onglets,

  /// Mode concentration : le texte seul, centré.
  concentration,
}

/// Éditeur du corps d'une fiche : re_editor (texte du fichier édité tel
/// quel, donc sans perte), coloration Markdown + wikilinks,
/// autocomplétion dès `[[`, aperçu en direct.
class EditeurMarkdown extends StatefulWidget {
  const new({
    required this.texteInitial,
    required this.surChangement,
    required this.noms,
    required this.existe,
    required this.surLien,
    required this.disposition,
    this.apercuLien,
    super.key,
  });

  /// Largeur à partir de laquelle l'aperçu s'affiche à côté de l'éditeur.
  static const double largeurCoteACote = 900;

  final String texteInitial;
  final ValueChanged<String> surChangement;

  /// Titres et alias proposés par l'autocomplétion.
  final List<NomFiche> noms;
  final bool Function(String nom) existe;
  final ValueChanged<String> surLien;
  final DispositionEditeur disposition;

  /// Mini-fiche au survol d'un lien de l'aperçu (voir [ApercuMarkdown]).
  final Widget Function(String nom)? apercuLien;

  @override
  State<EditeurMarkdown> createState() => _EditeurMarkdownState();
}

class _EditeurMarkdownState extends State<EditeurMarkdown> {
  late final CodeLineEditingController _controleur =
      CodeLineEditingController.fromText(
        widget.texteInitial,
        CodeLineOptions(
          // Fiche écrite sous Windows : on garde ses fins de ligne.
          lineBreak: widget.texteInitial.contains('\r\n')
              ? TextLineBreak.crlf
              : TextLineBreak.lf,
        ),
      );
  late String _texte = widget.texteInitial;
  bool _apercu = false;

  /// Le champ garde son état (curseur, sélection, historique d'annulation)
  /// quand la disposition change : il est déplacé, pas recréé.
  final GlobalKey _cleChamp = GlobalKey(debugLabel: 'editeur.champ');

  @override
  void initState() {
    super.initState();
    _controleur.addListener(_surModification);
  }

  @override
  void dispose() {
    _controleur
      ..removeListener(_surModification)
      ..dispose();
    super.dispose();
  }

  void _surModification() {
    final String texte = _controleur.text;
    // Le contrôleur notifie aussi les déplacements du curseur.
    if (texte == _texte) return;
    setState(() => _texte = texte);
    widget.surChangement(texte);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Widget editeur = _champ(theme);
    final Widget apercu = ApercuMarkdown(
      texte: _texte,
      existe: widget.existe,
      surLien: widget.surLien,
      apercuLien: widget.apercuLien,
    );
    final Widget pied = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Espacements.m,
        vertical: Espacements.xs,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              l10n.editeurAideLiens,
              style: theme.textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            l10n.compteurMots(CompteurMots.compter(_texte)),
            key: const Key('editeur.mots'),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );

    return switch (widget.disposition) {
      DispositionEditeur.concentration => Column(
        children: <Widget>[
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: Largeurs.contenuMax,
                ),
                child: editeur,
              ),
            ),
          ),
          pied,
        ],
      ),
      DispositionEditeur.coteACote => Column(
        children: <Widget>[
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: editeur),
                const VerticalDivider(width: 1),
                Expanded(child: apercu),
              ],
            ),
          ),
          pied,
        ],
      ),
      DispositionEditeur.onglets => Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(Espacements.s),
            child: SegmentedButton<bool>(
              segments: <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: false,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l10n.editeurEdition),
                ),
                ButtonSegment<bool>(
                  value: true,
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(l10n.editeurApercu),
                ),
              ],
              selected: <bool>{_apercu},
              onSelectionChanged: (Set<bool> s) =>
                  setState(() => _apercu = s.single),
            ),
          ),
          Expanded(
            // L'éditeur reste monté (curseur et historique conservés) ;
            // l'aperçu masqué n'est pas construit (frappe fluide).
            child: IndexedStack(
              index: _apercu ? 1 : 0,
              children: <Widget>[
                editeur,
                if (_apercu) apercu else const SizedBox.shrink(),
              ],
            ),
          ),
          pied,
        ],
      ),
    };
  }

  Widget _champ(ThemeData theme) =>
      KeyedSubtree(key: _cleChamp, child: _autocompletion(theme));

  Widget _autocompletion(ThemeData theme) => CodeAutocomplete(
    viewBuilder: (
      BuildContext context,
      ValueNotifier<CodeAutocompleteEditingValue> notifier,
      ValueChanged<CodeAutocompleteResult> surChoix,
    ) => VueSuggestions(notifier: notifier, surChoix: surChoix),
    promptsBuilder: ConstructeurSuggestions(() => widget.noms),
    child: CodeEditor(
      controller: _controleur,
      wordWrap: true,
      hint: AppLocalizations.of(context).ficheTexte,
      padding: const EdgeInsets.all(Espacements.m),
      style: CodeEditorStyle(
        // Prose : police de lecture, pas de chasse fixe.
        fontFamily: Polices.texte,
        fontSize: theme.textTheme.bodyLarge?.fontSize ?? 17,
        fontHeight: 1.6,
        backgroundColor: theme.colorScheme.surfaceContainerLowest,
        textColor: theme.colorScheme.onSurface,
        cursorColor: theme.colorScheme.primary,
        selectionColor: theme.colorScheme.primary.withValues(alpha: 0.3),
        codeTheme: ColorationMarkdown.theme(theme),
      ),
    ),
  );
}

/// Suggestion : la valider insère `Nom]]`.
class SuggestionLien extends CodePrompt {
  new(this.nom) : super(word: nom.nom);

  final NomFiche nom;

  @override
  CodeAutocompleteResult get autocomplete =>
      CodeAutocompleteResult.fromWord('$word]]');

  // Le tri et le filtrage sont faits par SuggestionsLiens.
  @override
  bool match(String input) => true;
}

/// Suggestions dès que le curseur suit un `[[` non refermé.
class ConstructeurSuggestions implements CodeAutocompletePromptsBuilder {
  new(this.noms);

  /// Lu à chaque frappe : la liste suit les fiches créées entre-temps.
  final List<NomFiche> Function() noms;

  /// Texte saisi après un `[[` ouvert, ou `null` hors d'un lien.
  static String? saisieEnCours(String avantCurseur) {
    final int debut = avantCurseur.lastIndexOf('[[');
    if (debut < 0) return null;
    final String saisie = avantCurseur.substring(debut + 2);
    if (saisie.contains(']]') || saisie.contains('|') || saisie.contains('#')) {
      return null;
    }
    return saisie;
  }

  @override
  CodeAutocompleteEditingValue? build(
    BuildContext context,
    CodeLine codeLine,
    CodeLineSelection selection,
  ) {
    if (!selection.isCollapsed) return null;
    final String avant = codeLine.text.substring(0, selection.extentOffset);
    final String? saisie = saisieEnCours(avant);
    if (saisie == null) return null;
    final List<CodePrompt> suggestions = <CodePrompt>[
      for (final NomFiche n in SuggestionsLiens.classer(saisie, noms()))
        SuggestionLien(n),
    ];
    if (suggestions.isEmpty) return null;
    return CodeAutocompleteEditingValue(
      input: saisie,
      prompts: suggestions,
      index: 0,
    );
  }
}

/// Liste flottante des suggestions.
class VueSuggestions extends StatelessWidget implements PreferredSizeWidget {
  const new({required this.notifier, required this.surChoix, super.key});

  final ValueNotifier<CodeAutocompleteEditingValue> notifier;
  final ValueChanged<CodeAutocompleteResult> surChoix;

  @override
  Size get preferredSize => const Size(300, 240);

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return ValueListenableBuilder<CodeAutocompleteEditingValue>(
      valueListenable: notifier,
      builder: (BuildContext context, CodeAutocompleteEditingValue valeur, _) =>
          Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(Rayons.petit),
            child: ConstrainedBox(
              constraints: BoxConstraints.loose(preferredSize),
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (int i = 0; i < valeur.prompts.length; i++)
                    ListTile(
                      dense: true,
                      selected: i == valeur.index,
                      leading: const Icon(Icons.link, size: 18),
                      title: Text(valeur.prompts[i].word),
                      subtitle: switch (valeur.prompts[i]) {
                        final SuggestionLien s when s.nom.estAlias => Text(
                          '${l10n.lienAlias} · ${s.nom.titre}',
                        ),
                        _ => null,
                      },
                      onTap: () =>
                          surChoix(valeur.copyWith(index: i).autocomplete),
                    ),
                ],
              ),
            ),
          ),
    );
  }
}
