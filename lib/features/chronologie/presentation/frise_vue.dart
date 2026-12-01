import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/data/requetes_dates.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/calendriers/presentation/champ_date.dart';
import 'package:projet_univers/features/chronologie/application/chronologie_providers.dart';
import 'package:projet_univers/features/chronologie/application/frise_service.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/domain/graduations.dart';
import 'package:projet_univers/features/chronologie/presentation/peintre_frise.dart';
import 'package:projet_univers/features/chronologie/presentation/svg_frise.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/export/application/export_visuel.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesFrise {
  static const Key canevas = Key('frise.canevas');
  static const Key couloirs = Key('frise.couloirs');
  static const Key recherche = Key('frise.recherche');
  static const Key allerA = Key('frise.allerA');
  static const Key carte = Key('frise.carte');
  static const Key titreNouveau = Key('frise.titreNouveau');
  static const Key creer = Key('frise.creer');
  static const Key confirmer = Key('frise.confirmer');
  static const Key exporter = Key('frise.exporter');
}

/// Couleur des éléments.
enum CouleurFrise { type, tag }

/// Frise chronologique : zoom temporel continu, couloirs, ères en fond.
class FriseVue extends ConsumerStatefulWidget {
  const new({this.actions = const <Widget>[], super.key});

  /// Boutons ajoutés au bout de la barre d'outils (bascule frise/liste).
  final List<Widget> actions;

  @override
  ConsumerState<FriseVue> createState() => FriseVueState();
}

class FriseVueState extends ConsumerState<FriseVue> {
  CameraFrise camera = const CameraFrise();
  double _decalageY = 0;
  bool _cadree = false;

  /// L'utilisateur a bougé la vue : elle ne se recadre plus seule.
  bool _vueManuelle = false;
  (int, int)? _etendue;
  ModeCouloirs _mode = ModeCouloirs.unique;
  CouleurFrise _couleur = CouleurFrise.type;
  final Set<String> _types = <String>{};
  String _recherche = '';
  String? _calendrier;
  String? _selection;
  Size _taille = Size.zero;

  /// Glissement d'un élément : (élément, x de départ, décalage en jours).
  (ElementFrise, double, double)? _glisse;
  double _echelleGeste = 1;
  final PlacementFrise _placement = PlacementFrise();

  /// Où le dernier dessin a placé chaque élément (tests).
  @visibleForTesting
  PlacementFrise get placement => _placement;
  final CacheTextesFrise _cache = CacheTextesFrise();
  Offset? _doubleTap;

  /// Position exacte de l'appui : le geste n'est reconnu qu'après
  /// quelques pixels, le pointeur a alors quitté un petit point.
  Offset? _appui;

  @override
  void dispose() {
    _cache.vider();
    super.dispose();
  }

  double get _largeurLibelles => _taille.width < 600 ? 96 : 170;
  double get _largeurTemps => math.max(1, _taille.width - _largeurLibelles);

  /// Éléments de la frise (dates indexées + tags des fiches).
  List<ElementFrise> _elements(List<DateChronologie> dates) {
    final Map<String, List<String>> tags = <String, List<String>>{
      for (final ResumeFiche f
          in ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[])
        f.id: f.tags,
    };
    return <ElementFrise>[
      for (final DateChronologie d in dates)
        if (_types.isEmpty || _types.contains(d.type))
          ElementFrise(
            entiteId: d.entiteId,
            champ: d.champ,
            titre: d.titre,
            type: d.type,
            chemin: d.chemin,
            debut: d.debut,
            fin: d.fin,
            calendrier: d.calendrier,
            champs: d.champs,
            tags: tags[d.entiteId] ?? const <String>[],
          ),
    ];
  }

  /// Calendrier d'affichage : choisi, sinon le plus utilisé.
  Calendrier _calendrierAffiche(
    CatalogueCalendriers catalogue,
    List<DateChronologie> dates,
  ) {
    final String? choisi = _calendrier;
    if (choisi != null) {
      if (catalogue.calendrier(choisi) case final Calendrier c) return c;
    }
    final Map<String, int> n = <String, int>{};
    for (final DateChronologie d in dates) {
      n[d.calendrier] = (n[d.calendrier] ?? 0) + 1;
    }
    final String? frequent = n.entries.isEmpty
        ? null
        : n.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return (frequent == null ? null : catalogue.calendrier(frequent)) ??
        catalogue.calendriers.first;
  }

  void _toutVoir(List<ElementFrise> elements) {
    if (elements.isEmpty || _taille.isEmpty) return;
    camera = cameraTout(elements, _largeurTemps);
  }

  /// Vue où tous les [elements] tiennent dans [largeur] pixels : 30 px de
  /// marge à gauche, la place d'une étiquette à droite.
  static CameraFrise cameraTout(List<ElementFrise> elements, double largeur) {
    if (elements.isEmpty) return const CameraFrise();
    final int debut = elements
        .map((ElementFrise e) => e.debut)
        .reduce(math.min);
    final int fin = elements.map((ElementFrise e) => e.fin).reduce(math.max);
    const double gauche = 30;
    const double droite = MesuresFrise.largeurEtiquetteMax + 20;
    final double utile = math.max(100, largeur - gauche - droite);
    final double jpp = (math.max(1, fin + 1 - debut) / utile).clamp(
      CameraFrise.minJoursParPixel,
      CameraFrise.maxJoursParPixel,
    );
    return CameraFrise(origine: debut - gauche * jpp, joursParPixel: jpp);
  }

  // Dernier état dessiné (pour l'export).
  List<Couloir> _couloirs = const <Couloir>[];
  List<ElementFrise> _elementsAffiches = const <ElementFrise>[];
  Calendrier _calendrierAffiche0 = Calendrier.gregorien;
  Color Function(ElementFrise e) _couleurDe = (_) => const Color(0xFFF28A4B);
  Color Function(Couloir c) _couleurCouloir = (_) => const Color(0xFF9597A2);

  /// Export PNG, SVG ou PDF de la vue, ou de toute la frise (tous les
  /// couloirs, toute l'étendue des dates).
  Future<void> _exporter() async {
    final (FormatExport, ZoneExport)? choix = await ExportVisuel.choisir(
      context,
    );
    if (choix == null || !mounted) return;
    final CatalogueCalendriers catalogue = ref.read(
      catalogueCalendriersProvider,
    );
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final TextStyle style = Theme.of(context).textTheme.labelSmall!
        .copyWith(color: p.texte);
    final String nom = AppLocalizations.of(context).sectionChronologie;
    final bool tout = choix.$2 == ZoneExport.tout;
    final double libelles = _largeurLibelles;
    final Size taille = tout
        ? Size(
            math.max(1600, _taille.width),
            MesuresFrise.haut +
                _couloirs.length *
                    MesuresFrise.hauteurCouloir(
                      _couloirs.length == 1
                          ? 20
                          : MesuresFrise.lignesParCouloir,
                    ),
          )
        : _taille;
    final CameraFrise cam = tout
        ? cameraTout(_elementsAffiches, taille.width - libelles)
        : camera;
    final Uint8List octets;
    if (choix.$1 == FormatExport.svg) {
      octets = Uint8List.fromList(
        utf8.encode(
          SvgFrise.generer(
            couloirs: _couloirs,
            camera: cam,
            taille: taille,
            calendrier: _calendrierAffiche0,
            catalogue: catalogue,
            couleurDe: _couleurDe,
            couleurCouloir: _couleurCouloir,
            palette: p,
            largeurLibelles: libelles,
          ),
        ),
      );
    } else {
      final CacheTextesFrise cache = CacheTextesFrise();
      final PeintreFrise peintre = PeintreFrise(
        couloirs: _couloirs,
        camera: cam,
        calendrier: _calendrierAffiche0,
        catalogue: catalogue,
        couleurDe: _couleurDe,
        couleurCouloir: _couleurCouloir,
        palette: p,
        style: style,
        cache: cache,
        placement: PlacementFrise(),
        largeurLibelles: libelles,
        decalageY: tout ? 0 : _decalageY,
      );
      final Uint8List png = await ExportVisuel.png(
        taille: taille,
        dessiner: peintre.paint,
      );
      cache.vider();
      octets = choix.$1 == FormatExport.pdf
          ? await ExportVisuel.pdf(png, taille, titre: nom)
          : png;
    }
    if (!mounted) return;
    await ExportVisuel.enregistrer(
      context,
      ref,
      nom: nom,
      format: choix.$1,
      octets: octets,
    );
  }

  void _zoomer(double facteur, double xEcran) => setState(() {
    _vueManuelle = true;
    camera = camera.zoomer(facteur, xEcran - _largeurLibelles);
  });

  /// Précision d'une date posée au zoom actuel.
  PrecisionDate _precisionAuZoom(Calendrier c) =>
      switch (Graduations.unite(camera, c).$1) {
        UniteTemps.jour => PrecisionDate.jour,
        UniteTemps.mois => PrecisionDate.mois,
        _ => PrecisionDate.annee,
      };

  Future<void> _creerA(double xEcran, Calendrier c) async {
    final FriseService? service = ref.read(friseServiceProvider);
    final TypeFiche? evenement = ref
        .read(registreTypesProvider)
        .type('evenement');
    if (service == null || evenement == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueCalendriers catalogue = ref.read(
      catalogueCalendriersProvider,
    );
    final DateUnivers date = FriseService.dateAu(
      camera.versJour(xEcran - _largeurLibelles).floor(),
      c,
      precision: _precisionAuZoom(c),
    );
    final (String, DateUnivers)? saisi =
        await showDialog<(String, DateUnivers)>(
          context: context,
          builder: (BuildContext _) =>
              _DialogueNouvelEvenement(date: date, catalogue: catalogue),
        );
    if (saisi == null || !mounted) return;
    final Result<Entite> r = await service.creer(evenement, saisi.$1, saisi.$2);
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        setState(
          () =>
              _selection = '${valeur.id}/${CatalogueCalendriers.champPeriode}',
        );
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.friseCree(saisi.$1))));
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// Fin d'un glissement d'élément : confirmation, puis écriture.
  Future<void> _deposer(ElementFrise e, int jours) async {
    final FriseService? service = ref.read(friseServiceProvider);
    if (service == null || jours == 0) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueCalendriers catalogue = ref.read(
      catalogueCalendriersProvider,
    );
    final (DateUnivers, DateUnivers)? apercu = service.apercu(e, jours);
    if (apercu == null) return;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text(l10n.friseDeplacerTitre),
        content: Text(
          l10n.friseDeplacerMessage(
            e.titre,
            catalogue.formater(apercu.$1),
            catalogue.formater(apercu.$2),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: Text(MaterialLocalizations.of(d).cancelButtonLabel),
          ),
          FilledButton(
            key: ClesFrise.confirmer,
            onPressed: () => Navigator.of(d).pop(true),
            child: Text(l10n.friseDeplacer),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final Result<Entite> r = await service.deplacer(e, jours);
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>():
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.friseDeplace(e.titre))));
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _allerA(
    String quoi,
    List<ElementFrise> elements,
    Calendrier c,
  ) async {
    if (quoi == '_tout') {
      setState(() => _toutVoir(elements));
      return;
    }
    if (quoi == '_date') {
      final DateUnivers? d = await DialogueDate.afficher(
        context,
        initiale: DateUnivers(calendrier: c.code, annee: 1),
      );
      final IntervalleJours? i = d == null
          ? null
          : ref.read(catalogueCalendriersProvider).intervalle(d);
      if (i == null || !mounted) return;
      setState(() {
        camera = CameraFrise.cadrer(
          i.debut,
          math.max(i.fin + 1, i.debut + 365 * 20),
          _largeurTemps,
        ).centrerSur((i.debut + i.fin) / 2, _largeurTemps);
      });
      return;
    }
    // Une ère : son début au premier quart de la vue.
    for (final BandeEre b in Graduations.eres(c)) {
      if (b.nom != quoi) continue;
      final double j = b.debut.isFinite ? b.debut : b.fin;
      setState(() {
        camera = camera.centrerSur(j, _largeurTemps * 0.5);
      });
    }
  }

  void _chercher(List<ElementFrise> elements) {
    final String q = _recherche.trim().toLowerCase();
    if (q.isEmpty) return;
    for (final ElementFrise e in elements) {
      if (e.titre.toLowerCase().contains(q)) {
        setState(() {
          _selection = e.cle;
          camera = camera.centrerSur((e.debut + e.fin) / 2, _largeurTemps);
        });
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final CatalogueCalendriers catalogue = ref.watch(
      catalogueCalendriersProvider,
    );
    final List<DateChronologie> dates =
        ref.watch(chronologieProvider).value ?? const <DateChronologie>[];
    final List<ElementFrise> elements = _elements(dates);
    final Calendrier calendrier = _calendrierAffiche(catalogue, dates);

    // Résolution des liens vers les fiches (couloirs).
    final Map<String, ResumeFiche> parChemin = <String, ResumeFiche>{
      for (final ResumeFiche f
          in ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[])
        f.chemin: f,
    };
    final List<NomFiche> noms =
        ref.watch(nomsFichesProvider).value ?? const <NomFiche>[];
    FicheCouloir? resoudre(String nom) {
      final String? chemin = ActionsFiches.cheminPourNom(noms, nom);
      final ResumeFiche? f = chemin == null ? null : parChemin[chemin];
      if (f == null) return null;
      final TypeFiche t = registre.typePourFiche(
        code: f.type,
        cheminRelatif: f.chemin,
      );
      return (id: f.id, titre: f.titre, type: t.code);
    }

    final List<Couloir> couloirs = Couloirs.calculer(
      elements,
      _mode,
      resoudre: resoudre,
      libelleUnique: l10n.friseTout,
      libelleAutres: l10n.friseAutres,
    );
    final String q = _recherche.trim().toLowerCase();
    final Set<String>? trouves = q.isEmpty
        ? null
        : <String>{
            for (final ElementFrise e in elements)
              if (e.titre.toLowerCase().contains(q)) e.cle,
          };
    final List<Color> palette = theme.brightness == Brightness.dark
        ? JetonsDesign.couleursRelationsSombre
        : JetonsDesign.couleursRelationsClair;
    Color couleurType(String code, String chemin) => ApparenceFiche.couleur(
      context,
      registre.typePourFiche(code: code, cheminRelatif: chemin),
    );
    Color couleurDe(ElementFrise e) =>
        _couleur == CouleurFrise.tag && e.tags.isNotEmpty
        ? JetonsDesign.couleurRelation(theme.brightness, e.tags.first)
        : couleurType(e.type, e.chemin);
    Color couleurCouloir(Couloir c) => c.type != null
        ? couleurType(c.type!, '')
        : (c.cle == Couloirs.cleAutres || c.cle == Couloirs.cleUnique
              ? p.texteDiscret
              : palette[c.cle.hashCode.abs() % palette.length]);

    // Tant que l'utilisateur n'a pas bougé la vue, elle suit l'étendue
    // des dates (les événements arrivent au fil de l'indexation).
    final (int, int)? etendue = elements.isEmpty
        ? null
        : (
            elements.map((ElementFrise e) => e.debut).reduce(math.min),
            elements.map((ElementFrise e) => e.fin).reduce(math.max),
          );
    if (!_taille.isEmpty &&
        etendue != null &&
        (!_cadree || (!_vueManuelle && etendue != _etendue))) {
      _cadree = true;
      _etendue = etendue;
      _toutVoir(elements);
    }

    _couloirs = couloirs;
    _elementsAffiches = elements;
    _calendrierAffiche0 = calendrier;
    _couleurDe = couleurDe;
    _couleurCouloir = couleurCouloir;

    final ElementFrise? choisi = <ElementFrise>[
      for (final ElementFrise e in elements)
        if (e.cle == _selection) e,
    ].firstOrNull;
    final Set<String> typesPresents = <String>{
      for (final DateChronologie d in dates) d.type,
    };
    final double hauteurContenu =
        MesuresFrise.haut +
        couloirs.length *
            MesuresFrise.hauteurCouloir(
              MesuresFrise.lignes(couloirs.length, _taille.height),
            );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Barre d'outils.
        Material(
          color: p.surface,
          shape: Border(bottom: BorderSide(color: p.traitDiscret)),
          child: Padding(
            padding: const EdgeInsets.all(Espacements.s),
            child: Wrap(
              spacing: Espacements.s,
              runSpacing: Espacements.s,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                DropdownButton<ModeCouloirs>(
                  key: ClesFrise.couloirs,
                  value: _mode,
                  underline: const SizedBox.shrink(),
                  items: <DropdownMenuItem<ModeCouloirs>>[
                    for (final (ModeCouloirs m, String t)
                        in <(ModeCouloirs, String)>[
                          (ModeCouloirs.unique, l10n.friseCouloirUnique),
                          (ModeCouloirs.personnages, l10n.friseParPersonnage),
                          (ModeCouloirs.factions, l10n.friseParFaction),
                          (ModeCouloirs.lieux, l10n.friseParLieu),
                          (ModeCouloirs.tags, l10n.friseParTag),
                        ])
                      DropdownMenuItem<ModeCouloirs>(value: m, child: Text(t)),
                  ],
                  onChanged: (ModeCouloirs? m) => setState(() {
                    _mode = m ?? _mode;
                    _decalageY = 0;
                  }),
                ),
                SegmentedButton<CouleurFrise>(
                  showSelectedIcon: false,
                  segments: <ButtonSegment<CouleurFrise>>[
                    ButtonSegment<CouleurFrise>(
                      value: CouleurFrise.type,
                      label: Text(l10n.friseCouleurType),
                      icon: const Icon(Icons.palette_outlined, size: 16),
                    ),
                    ButtonSegment<CouleurFrise>(
                      value: CouleurFrise.tag,
                      label: Text(l10n.friseCouleurTag),
                      icon: const Icon(Icons.sell_outlined, size: 16),
                    ),
                  ],
                  selected: <CouleurFrise>{_couleur},
                  onSelectionChanged: (Set<CouleurFrise> s) =>
                      setState(() => _couleur = s.single),
                ),
                for (final TypeFiche t in registre.types)
                  if (typesPresents.contains(t.code))
                    FilterChip(
                      label: Text(ApparenceFiche.libelleTypePluriel(l10n, t)),
                      avatar: Icon(
                        Icons.circle,
                        size: 10,
                        color: ApparenceFiche.couleur(context, t),
                      ),
                      selected: _types.contains(t.code),
                      onSelected: (bool v) => setState(
                        () => v ? _types.add(t.code) : _types.remove(t.code),
                      ),
                    ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    key: ClesFrise.recherche,
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 18),
                      hintText: l10n.friseRechercher,
                    ),
                    onChanged: (String v) => setState(() => _recherche = v),
                    onSubmitted: (_) => _chercher(elements),
                  ),
                ),
                PopupMenuButton<String>(
                  key: ClesFrise.allerA,
                  tooltip: l10n.friseAllerA,
                  onSelected: (String v) =>
                      unawaited(_allerA(v, elements, calendrier)),
                  itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: '_tout',
                      child: Text(l10n.friseToutVoir),
                    ),
                    PopupMenuItem<String>(
                      value: '_date',
                      child: Text(l10n.friseAllerDate),
                    ),
                    const PopupMenuDivider(),
                    for (final BandeEre b in Graduations.eres(calendrier))
                      PopupMenuItem<String>(
                        value: b.nom,
                        child: Text(l10n.friseAllerEre(b.nom)),
                      ),
                  ],
                  child: Chip(
                    avatar: const Icon(Icons.my_location, size: 16),
                    label: Text(l10n.friseAllerA),
                  ),
                ),
                if (catalogue.calendriers.length > 1)
                  DropdownButton<String>(
                    value: calendrier.code,
                    underline: const SizedBox.shrink(),
                    items: <DropdownMenuItem<String>>[
                      for (final Calendrier c in catalogue.calendriers)
                        DropdownMenuItem<String>(
                          value: c.code,
                          child: Text(c.nom),
                        ),
                    ],
                    onChanged: (String? v) => setState(() => _calendrier = v),
                  ),
                IconButton(
                  key: ClesFrise.exporter,
                  tooltip: l10n.exportVisuelMenu,
                  icon: const Icon(Icons.ios_share),
                  onPressed: elements.isEmpty
                      ? null
                      : () => unawaited(_exporter()),
                ),
                ...widget.actions,
              ],
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final bool premiereTaille = _taille.isEmpty;
              _taille = c.biggest;
              if (premiereTaille && !_cadree && elements.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => setState(() {}),
                );
              }
              final double maxY = math.max(0, hauteurContenu - c.maxHeight);
              _decalageY = _decalageY.clamp(0, maxY);
              return Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: Listener(
                      onPointerDown: (PointerDownEvent ev) =>
                          _appui = ev.localPosition,
                      onPointerSignal: (PointerSignalEvent ev) {
                        if (ev is! PointerScrollEvent) return;
                        final bool horizontal =
                            HardwareKeyboard.instance.isShiftPressed ||
                            ev.scrollDelta.dx.abs() > ev.scrollDelta.dy.abs();
                        if (horizontal) {
                          final double d = ev.scrollDelta.dx != 0
                              ? ev.scrollDelta.dx
                              : ev.scrollDelta.dy;
                          setState(() {
                            _vueManuelle = true;
                            camera = camera.deplacer(-d);
                          });
                        } else if (ev.localPosition.dx < _largeurLibelles) {
                          setState(
                            () => _decalageY = (_decalageY + ev.scrollDelta.dy)
                                .clamp(0, maxY),
                          );
                        } else {
                          _zoomer(
                            math.exp(-ev.scrollDelta.dy / 300),
                            ev.localPosition.dx,
                          );
                        }
                      },
                      child: GestureDetector(
                        key: ClesFrise.canevas,
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (TapUpDetails d) => setState(
                          () => _selection = _placement
                              .sous(d.localPosition)
                              ?.cle,
                        ),
                        onDoubleTapDown: (TapDownDetails d) =>
                            _doubleTap = d.localPosition,
                        onDoubleTap: () {
                          final Offset? o = _doubleTap;
                          if (o == null ||
                              o.dx < _largeurLibelles ||
                              o.dy < MesuresFrise.haut ||
                              _placement.sous(o) != null) {
                            return;
                          }
                          unawaited(_creerA(o.dx, calendrier));
                        },
                        onLongPressStart: (LongPressStartDetails d) {
                          final Offset o = d.localPosition;
                          if (o.dx < _largeurLibelles ||
                              _placement.sous(o) != null) {
                            return;
                          }
                          unawaited(_creerA(o.dx, calendrier));
                        },
                        onScaleStart: (ScaleStartDetails d) {
                          _echelleGeste = 1;
                          final Offset depart = _appui ?? d.localFocalPoint;
                          final ElementFrise? e = d.pointerCount == 1
                              ? _placement.sous(depart)
                              : null;
                          _glisse = e == null ? null : (e, depart.dx, 0);
                        },
                        onScaleUpdate: (ScaleUpdateDetails d) {
                          final (ElementFrise, double, double)? g = _glisse;
                          if (g != null) {
                            setState(
                              () => _glisse = (
                                g.$1,
                                g.$2,
                                ((d.localFocalPoint.dx - g.$2) *
                                        camera.joursParPixel)
                                    .roundToDouble(),
                              ),
                            );
                            return;
                          }
                          setState(() {
                            _vueManuelle = true;
                            camera = camera.deplacer(d.focalPointDelta.dx);
                            _decalageY = (_decalageY - d.focalPointDelta.dy)
                                .clamp(0, maxY);
                            if (d.pointerCount > 1 && d.scale != 1) {
                              camera = camera.zoomer(
                                d.scale / _echelleGeste,
                                d.localFocalPoint.dx - _largeurLibelles,
                              );
                              _echelleGeste = d.scale;
                            }
                          });
                        },
                        onScaleEnd: (ScaleEndDetails _) {
                          final (ElementFrise, double, double)? g = _glisse;
                          setState(() => _glisse = null);
                          if (g != null && g.$3.abs() >= 1) {
                            unawaited(_deposer(g.$1, g.$3.round()));
                          }
                        },
                        child: RepaintBoundary(
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: PeintreFrise(
                              couloirs: couloirs,
                              camera: camera,
                              calendrier: calendrier,
                              catalogue: catalogue,
                              couleurDe: couleurDe,
                              couleurCouloir: couleurCouloir,
                              palette: p,
                              style: theme.textTheme.labelSmall!.copyWith(
                                color: p.texte,
                              ),
                              cache: _cache,
                              placement: _placement,
                              largeurLibelles: _largeurLibelles,
                              decalageY: _decalageY,
                              selection: _selection,
                              correspondances: trouves,
                              deplacement: _glisse == null
                                  ? null
                                  : (_glisse!.$1.cle, _glisse!.$3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: Espacements.s,
                    bottom: Espacements.s + (choisi == null ? 0 : 76),
                    child: Material(
                      color: p.surfaceBasse,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Rayons.moyen),
                        side: BorderSide(color: p.traitDiscret),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: l10n.grapheZoomMoins,
                            icon: const Icon(Icons.remove),
                            onPressed: () => _zoomer(
                              1 / 1.6,
                              _largeurLibelles + _largeurTemps / 2,
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.friseToutVoir,
                            icon: const Icon(Icons.fit_screen_outlined),
                            onPressed: () =>
                                setState(() => _toutVoir(elements)),
                          ),
                          IconButton(
                            tooltip: l10n.grapheZoomPlus,
                            icon: const Icon(Icons.add),
                            onPressed: () => _zoomer(
                              1.6,
                              _largeurLibelles + _largeurTemps / 2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (choisi != null)
                    Positioned(
                      left: Espacements.s,
                      right: Espacements.s,
                      bottom: Espacements.s,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: _CarteElement(
                            element: choisi,
                            registre: registre,
                            catalogue: catalogue,
                            surFermer: () => setState(() => _selection = null),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.m,
            vertical: Espacements.xs,
          ),
          child: Text(
            l10n.friseAide,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Carte de l'élément sélectionné.
class _CarteElement extends StatelessWidget {
  const new({
    required this.element,
    required this.registre,
    required this.catalogue,
    required this.surFermer,
  });

  final ElementFrise element;
  final RegistreTypes registre;
  final CatalogueCalendriers catalogue;
  final VoidCallback surFermer;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final TypeFiche t = registre.typePourFiche(
      code: element.type,
      cheminRelatif: element.chemin,
    );
    String? date(String cle) =>
        switch (DateUnivers.depuisYaml(element.champs[cle])) {
          final DateUnivers d => catalogue.formater(d),
          null => null,
        };
    final String quand = element.champ == CatalogueCalendriers.champPeriode
        ? FormatDate.periode(
            date(CatalogueCalendriers.champDebut) ?? '',
            date(CatalogueCalendriers.champFin),
          )
        : (date(element.champ) ?? '');
    return Card(
      key: ClesFrise.carte,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Espacements.s + 2),
        child: Row(
          children: <Widget>[
            Medaillon(
              couleur: ApparenceFiche.couleur(context, t),
              texte: element.titre,
              taille: 40,
            ),
            const SizedBox(width: Espacements.s + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    element.titre,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    '$quand · ${ApparenceFiche.libelleType(l10n, t)}',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: () =>
                  unawaited(ActionsFiches.ouvrir(context, element.chemin)),
              child: Text(l10n.grapheOuvrirFiche),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close, size: 18),
              onPressed: surFermer,
            ),
          ],
        ),
      ),
    );
  }
}

/// Titre et date d'un événement créé depuis la frise.
class _DialogueNouvelEvenement extends StatefulWidget {
  const new({required this.date, required this.catalogue});

  final DateUnivers date;
  final CatalogueCalendriers catalogue;

  @override
  State<_DialogueNouvelEvenement> createState() =>
      _DialogueNouvelEvenementState();
}

class _DialogueNouvelEvenementState extends State<_DialogueNouvelEvenement> {
  final TextEditingController _titre = TextEditingController();
  late DateUnivers _date = widget.date;

  @override
  void dispose() {
    _titre.dispose();
    super.dispose();
  }

  void _valider() {
    final String t = _titre.text.trim();
    if (t.isNotEmpty) Navigator.of(context).pop((t, _date));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.friseNouvelEvenement),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: ClesFrise.titreNouveau,
            controller: _titre,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.friseTitreEvenement),
            onSubmitted: (_) => _valider(),
          ),
          const SizedBox(height: Espacements.m),
          TextButton.icon(
            onPressed: () async {
              final DateUnivers? x = await DialogueDate.afficher(
                context,
                initiale: _date,
              );
              if (x != null && mounted) setState(() => _date = x);
            },
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text(
              l10n.friseNouvelEvenementDate(widget.catalogue.formater(_date)),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: ClesFrise.creer,
          onPressed: _valider,
          child: Text(l10n.friseCreer),
        ),
      ],
    );
  }
}
