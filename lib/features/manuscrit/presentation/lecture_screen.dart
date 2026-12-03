import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/editeur/apercu_markdown.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';
import 'package:projet_univers/features/export/presentation/actions_export.dart';

/// Présentation du mode lecture.
enum ModeLecture {
  /// Texte seul, en colonne, police de livre ; chapitre précédent et
  /// suivant.
  livre,

  /// Encadré (image, champs, relations, tags) puis le texte.
  wiki;

  static ModeLecture? depuis(String? nom) =>
      ModeLecture.values.where((ModeLecture m) => m.name == nom).firstOrNull;
}

/// Ouverture du mode lecture.
abstract final class ActionsLecture {
  /// Lit la fiche [chemin] ; sans [mode] : livre pour un chapitre, wiki
  /// sinon.
  static Future<void> lire(
    BuildContext context,
    String chemin, {
    ModeLecture? mode,
  }) => context.push(
    Uri(
      path: RouteApp.lecture.chemin,
      queryParameters: <String, String>{
        RouteApp.parametreChemin: chemin,
        if (mode != null) RouteApp.parametreMode: mode.name,
      },
    ).toString(),
  );
}

/// Clés des tests.
abstract final class ClesLecture {
  static const Key precedent = Key('lecture.precedent');
  static const Key suivant = Key('lecture.suivant');
  static const Key plusGrand = Key('lecture.plusGrand');
  static const Key plusPetit = Key('lecture.plusPetit');
  static const Key modifier = Key('lecture.modifier');
  static const Key modeLivre = Key('lecture.mode.livre');
  static const Key modeWiki = Key('lecture.mode.wiki');
  static const Key encadre = Key('lecture.encadre');
  static const Key texte = Key('lecture.texte');
}

/// Mode lecture d'une fiche ou d'un chapitre, sans éditeur.
class LectureScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, this.mode, super.key});

  final String chemin;
  final ModeLecture? mode;

  @override
  ConsumerState<LectureScreen> createState() => _LectureScreenState();
}

class _LectureScreenState extends ConsumerState<LectureScreen> {
  late String _chemin = widget.chemin;
  ModeLecture? _mode;
  Entite? _fiche;
  DocumentFiche? _document;
  Failure? _erreur;

  /// Chapitres du manuscrit, si la fiche en est un.
  List<Chapitre> _chapitres = const <Chapitre>[];

  double _taille = 18;
  static const double _tailleMin = 13;
  static const double _tailleMax = 30;

  final ScrollController _defilement = ScrollController();

  bool get _estChapitre =>
      p.posix.split(_chemin).first == StructureCoffre.dossierChapitres;

  int get _rang => _chapitres.indexWhere((Chapitre c) => c.chemin == _chemin);

  ModeLecture get _modeEffectif =>
      _mode ?? (_estChapitre ? ModeLecture.livre : ModeLecture.wiki);

  @override
  void initState() {
    super.initState();
    _mode = widget.mode;
    unawaited(_charger());
  }

  @override
  void dispose() {
    _defilement.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final EntiteService? service = ref.read(entiteServiceProvider);
    final ManuscritService? manuscrit = ref.read(manuscritServiceProvider);
    if (service == null) return;
    final Result<Entite> r = await service.lire(_chemin);
    List<Chapitre> chapitres = _chapitres;
    if (_estChapitre && chapitres.isEmpty && manuscrit != null) {
      chapitres = (await manuscrit.lister()).valeurOuNull ?? chapitres;
    }
    if (!mounted) return;
    final Entite? fiche = r.valeurOuNull;
    setState(() {
      _fiche = fiche;
      _erreur = r.failureOuNull;
      _chapitres = chapitres;
      _document = fiche == null
          ? null
          : ActionsExport.preparerDocument(context, ref, fiche);
    });
    if (_defilement.hasClients) _defilement.jumpTo(0);
  }

  Future<void> _aller(int rang) async {
    if (rang < 0 || rang >= _chapitres.length) return;
    _chemin = _chapitres[rang].chemin;
    await _charger();
  }

  void _zoomer(double pas) =>
      setState(() => _taille = (_taille + pas).clamp(_tailleMin, _tailleMax));

  /// Noms des fiches (liens), suivis tant que l'écran est ouvert.
  List<NomFiche> _noms = const <NomFiche>[];

  bool _existe(String nom) => ActionsFiches.cheminPourNom(_noms, nom) != null;

  /// Un lien mène à la fiche visée, lue elle aussi.
  Future<void> _suivreLien(String nom) async {
    final String? chemin = ActionsFiches.cheminPourNom(
      ref.read(nomsLiablesProvider),
      nom,
    );
    if (chemin == null) {
      await ActionsFiches.ouvrirParNom(context, ref, nom);
      return;
    }
    await ActionsLecture.lire(context, chemin);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    _noms = ref.watch(nomsLiablesProvider);
    final Entite? fiche = _fiche;
    final DocumentFiche? doc = _document;
    final Failure? erreur = _erreur;
    final ModeLecture mode = _modeEffectif;
    final int rang = _rang;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            unawaited(_aller(rang - 1)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            unawaited(_aller(rang + 1)),
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _zoomer(1),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _zoomer(-1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(fiche?.titre ?? ''),
            actions: <Widget>[
              SegmentedButton<ModeLecture>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: <ButtonSegment<ModeLecture>>[
                  ButtonSegment<ModeLecture>(
                    value: ModeLecture.livre,
                    tooltip: l10n.lectureLivre,
                    icon: const Icon(
                      Icons.auto_stories_outlined,
                      key: ClesLecture.modeLivre,
                    ),
                  ),
                  ButtonSegment<ModeLecture>(
                    value: ModeLecture.wiki,
                    tooltip: l10n.lectureWiki,
                    icon: const Icon(
                      Icons.article_outlined,
                      key: ClesLecture.modeWiki,
                    ),
                  ),
                ],
                selected: <ModeLecture>{mode},
                onSelectionChanged: (Set<ModeLecture> m) =>
                    setState(() => _mode = m.single),
              ),
              IconButton(
                key: ClesLecture.plusPetit,
                tooltip: l10n.lecturePlusPetit,
                onPressed: _taille <= _tailleMin ? null : () => _zoomer(-1),
                icon: const Icon(Icons.text_decrease),
              ),
              IconButton(
                key: ClesLecture.plusGrand,
                tooltip: l10n.lecturePlusGrand,
                onPressed: _taille >= _tailleMax ? null : () => _zoomer(1),
                icon: const Icon(Icons.text_increase),
              ),
              IconButton(
                key: ClesLecture.modifier,
                tooltip: l10n.lectureModifier,
                onPressed: fiche == null
                    ? null
                    : () => ActionsFiches.ouvrir(context, _chemin),
                icon: const Icon(Icons.edit_outlined),
              ),
              const SizedBox(width: Espacements.s),
            ],
          ),
          body: switch ((fiche, doc, erreur)) {
            (_, _, final Failure e) => EtatVide(
              icone: Icons.error_outline,
              titre: messageEchec(l10n, e),
            ),
            (final Entite _, final DocumentFiche d, _) => SelectionArea(
              child: switch (mode) {
                ModeLecture.livre => _livre(l10n, d, rang),
                ModeLecture.wiki => _wiki(d),
              },
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  Widget _texte(
    DocumentFiche d,
    MarkdownStyleSheet feuille, {
    bool discret = false,
  }) => _CorpsLecture(
    key: ClesLecture.texte,
    texte: d.corps,
    images: d.images,
    feuille: feuille,
    existe: _existe,
    discret: discret,
    surLien: (String nom) => unawaited(_suivreLien(nom)),
  );

  Widget _livre(AppLocalizations l10n, DocumentFiche d, int rang) {
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers palette = StyleUnivers.de(context).palette;
    final TextStyle corps = TextStyle(
      fontFamily: 'NotoSerif',
      fontSize: _taille,
      height: 1.7,
      color: palette.texte,
    );
    final MarkdownStyleSheet feuille = ApercuMarkdown.feuille(context).copyWith(
      p: corps,
      textAlign: WrapAlignment.spaceBetween,
      pPadding: EdgeInsets.only(bottom: _taille * 0.5),
      listBullet: corps,
      h1: corps.copyWith(fontSize: _taille * 1.5, height: 1.3),
      h2: corps.copyWith(
        fontSize: _taille * 1.25,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      h3: corps.copyWith(fontSize: _taille * 1.1, fontWeight: FontWeight.w700),
      blockquote: corps.copyWith(fontStyle: FontStyle.italic),
    );
    final bool chapitre = rang >= 0;
    return SingleChildScrollView(
      controller: _defilement,
      padding: const EdgeInsets.symmetric(
        horizontal: Espacements.l,
        vertical: Espacements.xl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (chapitre)
                Text(
                  l10n.lectureChapitreN(rang + 1).toUpperCase(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    letterSpacing: 2.5,
                    color: palette.or,
                  ),
                ),
              const SizedBox(height: Espacements.s),
              Text(
                d.titre,
                textAlign: TextAlign.center,
                style: corps.copyWith(
                  fontSize: _taille * 1.8,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Espacements.l),
                child: _Ornement(couleur: palette.or),
              ),
              _texte(d, feuille, discret: true),
              const SizedBox(height: Espacements.xl),
              if (chapitre) _navigation(l10n, rang),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navigation(AppLocalizations l10n, int rang) {
    final bool premier = rang <= 0;
    final bool dernier = rang >= _chapitres.length - 1;
    return Row(
      children: <Widget>[
        if (!premier)
          TextButton.icon(
            key: ClesLecture.precedent,
            onPressed: () => unawaited(_aller(rang - 1)),
            icon: const Icon(Icons.chevron_left),
            label: Text(l10n.lecturePrecedent),
          ),
        const Spacer(),
        if (dernier)
          Text(
            l10n.lectureFin,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontFamily: 'NotoSerif',
              fontStyle: FontStyle.italic,
            ),
          )
        else
          Flexible(
            child: FilledButton.tonalIcon(
              key: ClesLecture.suivant,
              onPressed: () => unawaited(_aller(rang + 1)),
              icon: const Icon(Icons.chevron_right),
              iconAlignment: IconAlignment.end,
              label: Text(
                '${l10n.lectureSuivant} : ${_chapitres[rang + 1].titre}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }

  Widget _wiki(DocumentFiche d) {
    final MarkdownStyleSheet base = ApercuMarkdown.feuille(context);
    final MarkdownStyleSheet feuille = base.copyWith(
      p: base.p?.copyWith(fontSize: _taille - 2),
      listBullet: base.listBullet?.copyWith(fontSize: _taille - 2),
    );
    final StyleUnivers style = StyleUnivers.de(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool large = c.maxWidth >= 860;
        final Widget encadre = _Encadre(document: d);
        final Widget texte = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(d.titre, style: style.titreFiche),
            Text(
              d.sousTitre,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: style.palette.texteDiscret),
            ),
            const Divider(height: Espacements.xl),
            _texte(d, feuille),
          ],
        );
        return SingleChildScrollView(
          controller: _defilement,
          padding: const EdgeInsets.all(Espacements.l),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: large
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: texte),
                        const SizedBox(width: Espacements.xl),
                        SizedBox(width: 300, child: encadre),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        encadre,
                        const SizedBox(height: Espacements.l),
                        texte,
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

/// Filet orné entre le titre et le texte : trait, losange, trait.
class _Ornement extends StatelessWidget {
  const new({required this.couleur});

  final Color couleur;

  @override
  Widget build(BuildContext context) {
    Widget trait() =>
        Container(width: 48, height: 1, color: couleur.withValues(alpha: 0.6));
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        trait(),
        const SizedBox(width: 10),
        Transform.rotate(
          angle: 0.785398,
          child: Container(width: 7, height: 7, color: couleur),
        ),
        const SizedBox(width: 10),
        trait(),
      ],
    );
  }
}

/// Encadré du mode wiki : image, champs, relations, tags.
class _Encadre extends StatelessWidget {
  const new({required this.document});

  final DocumentFiche document;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers palette = StyleUnivers.de(context).palette;
    final DocumentFiche d = document;
    Widget ligne((String, String) c) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 110,
            child: Text(
              c.$1,
              style: theme.textTheme.labelMedium?.copyWith(
                color: palette.texteDiscret,
              ),
            ),
          ),
          Expanded(child: Text(c.$2, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
    Widget section(String titre) => Padding(
      padding: const EdgeInsets.only(top: Espacements.m, bottom: 4),
      child: Text(
        titre.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          letterSpacing: 1.4,
          color: palette.or,
        ),
      ),
    );
    return Card(
      key: ClesLecture.encadre,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (d.couverture case final Uint8List image)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: Image.memory(
                image,
                fit: BoxFit.cover,
                errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                    const SizedBox.shrink(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(Espacements.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  d.titre,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  d.sousTitre,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: Espacements.s),
                ...d.champs.map(ligne),
                if (d.relations.isNotEmpty) ...<Widget>[
                  section(d.libelleRelations),
                  ...d.relations.map(ligne),
                ],
                if (d.tags.isNotEmpty) ...<Widget>[
                  section(d.libelleTags),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: <Widget>[
                      for (final String t in d.tags)
                        Chip(
                          label: Text('#$t'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Corps Markdown en lecture : liens cliquables, images du coffre.
class _CorpsLecture extends StatelessWidget {
  const new({
    required this.texte,
    required this.images,
    required this.feuille,
    required this.existe,
    required this.surLien,
    this.discret = false,
    super.key,
  });

  final bool discret;
  final String texte;
  final Map<String, Uint8List> images;
  final MarkdownStyleSheet feuille;
  final bool Function(String nom) existe;
  final ValueChanged<String> surLien;

  /// `![[carte.png]]` connue → image Markdown (les autres liens restent
  /// des wikilinks).
  String get _source => Wikilien.reecrireEnTexte(
    texte,
    (LienTrouve l) => l.integration && images.containsKey(l.cible)
        ? '![${l.alias ?? ''}](<${l.cible}>)'
        : texte.substring(l.debut, l.fin),
  ).$1;

  Uint8List? _image(Uri uri) {
    final String brut = uri.toString();
    String decode;
    try {
      decode = Uri.decodeFull(brut);
    } on FormatException {
      decode = brut;
    }
    return images[decode] ?? images[brut];
  }

  @override
  Widget build(BuildContext context) => MarkdownBody(
    data: _source,
    styleSheet: feuille,
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: <md.InlineSyntax>[SyntaxeWikilien()],
    builders: <String, MarkdownElementBuilder>{
      SyntaxeWikilien.balise: ConstructeurWikilien(
        couleurs: Theme.of(context).colorScheme,
        existe: existe,
        surLien: surLien,
        discret: discret,
      ),
    },
    imageBuilder: (Uri uri, String? _, String? alt) {
      final Uint8List? octets = _image(uri);
      if (octets == null) return Text(alt ?? '');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Espacements.s),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: Image.memory(
            octets,
            fit: BoxFit.contain,
            errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                Text(alt ?? ''),
          ),
        ),
      );
    },
  );
}
