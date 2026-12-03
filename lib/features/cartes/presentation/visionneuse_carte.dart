import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/application/epoque_courante.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/application/editeur_providers.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';
import 'package:projet_univers/features/cartes/presentation/dialogues_carte.dart';
import 'package:projet_univers/features/cartes/presentation/peintre_carte.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/apercu_fiche_lien.dart';

/// Outils de la carte.
enum OutilCarte { naviguer, repere, zone, trajet }

/// Clés des tests.
abstract final class ClesCarte {
  static const Key vue = Key('carte.vue');
  static const Key carteApercu = Key('carte.apercu');
  static const Key ouvrirFiche = Key('carte.ouvrirFiche');
  static const Key ouvrirSousCarte = Key('carte.ouvrirSousCarte');
  static const Key supprimerElement = Key('carte.supprimerElement');
  static const Key modifierElement = Key('carte.modifierElement');
  static const Key terminer = Key('carte.terminer');
  static const Key annuler = Key('carte.annuler');
  static const Key versions = Key('carte.versions');
  static Key outil(OutilCarte o) => Key('carte.outil.${o.name}');
}

/// Carte affichée en tuiles : déplacement et zoom (glisser, molette,
/// pincement), repères cliquables et, si [editable], outils de pose.
class VisionneuseCarte extends ConsumerStatefulWidget {
  const new({
    required this.carte,
    this.editable = true,
    this.interactive = true,
    this.focus,
    this.surFiche,
    this.surSousCarte,
    super.key,
  });

  final Carte carte;
  final bool editable;

  /// `false` : mini-carte figée (ni geste ni sélection).
  final bool interactive;

  /// Point de l'image à centrer à l'ouverture (repère de la mini-carte).
  final Offset? focus;

  /// Ouvre la fiche (chemin relatif).
  final ValueChanged<String>? surFiche;

  /// Ouvre une sous-carte (chemin relatif).
  final ValueChanged<String>? surSousCarte;

  @override
  ConsumerState<VisionneuseCarte> createState() => _EtatVisionneuse();
}

class _EtatVisionneuse extends ConsumerState<VisionneuseCarte> {
  late Carte _carte = widget.carte;
  CacheTuiles? _cache;
  CameraCarte? _camera;
  Size _taille = Size.zero;
  double _echelleDepart = 1;
  OutilCarte _outil = OutilCarte.naviguer;
  List<Offset> _brouillon = const <Offset>[];
  String? _selection;
  final List<Carte> _annulations = <Carte>[];
  Timer? _sauvegarde;
  Offset? _doubleTap;

  static const int _maxAnnulations = 50;

  @override
  void didUpdateWidget(VisionneuseCarte ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.carte.chemin != widget.carte.chemin) {
      unawaited(_enregistrerMaintenant());
      _cache?.dispose();
      _cache = null;
      _fermerDessin();
      _camera = null;
      _carte = widget.carte;
      _annulations.clear();
      _brouillon = const <Offset>[];
      _selection = null;
    } else if (_sauvegarde == null && ancien.carte != widget.carte) {
      _carte = widget.carte;
      // Le dessin a pu changer dans l'éditeur : terrain relu.
      if (_carte.dessin != null) _fermerDessin();
    }
  }

  // --- Carte dessinée (lot 5) ---------------------------------------------

  RenduDessin? _rendu;
  int _chargementDessin = 0;

  /// Rendu du dessin, créé au premier affichage ; le terrain est lu en
  /// arrière-plan (la mer d'abord, puis les tuiles).
  RenduDessin? _renduDe(CarteRepository depot, List<PackTampons> packs) {
    final DessinCarte? d = _carte.dessin;
    if (d == null) return null;
    final RenduDessin? deja = _rendu;
    if (deja != null) {
      if (!identical(deja.packs, packs)) deja.packs = packs;
      return deja;
    }
    final MasquesTerrain m = MasquesTerrain(
      largeur: d.largeur,
      hauteur: d.hauteur,
    );
    final RenduDessin r = RenduDessin(masques: m, packs: packs);
    _rendu = r;
    final int n = ++_chargementDessin;
    unawaited(() async {
      await RenduDessin.preparer();
      await StockageDessin.chargerTuiles(depot.absolu(_carte.chemin), m);
      if (mounted && n == _chargementDessin) setState(() {});
    }());
    return r;
  }

  void _fermerDessin() {
    _chargementDessin++;
    _rendu?.dispose();
    _rendu = null;
  }

  @override
  void dispose() {
    unawaited(_enregistrerMaintenant());
    _cache?.dispose();
    _fermerDessin();
    super.dispose();
  }

  CacheTuiles _cacheDe(CarteRepository depot) =>
      _cache ??= CacheTuiles(depot.absolu(_carte.chemin));

  // --- Modifications ------------------------------------------------------

  void _modifier(Carte nouvelle) {
    _annulations.add(_carte);
    if (_annulations.length > _maxAnnulations) _annulations.removeAt(0);
    setState(() => _carte = nouvelle);
    _sauvegarde?.cancel();
    _sauvegarde = Timer(
      const Duration(milliseconds: 600),
      () => unawaited(_enregistrerMaintenant()),
    );
  }

  void _annuler() {
    if (_annulations.isEmpty) return;
    _modifier(_annulations.removeLast());
    _annulations.removeLast(); // _modifier vient d'empiler l'état défait.
  }

  Future<void> _enregistrerMaintenant() async {
    if (_sauvegarde == null) return;
    _sauvegarde?.cancel();
    _sauvegarde = null;
    final CarteRepository? depot = ref.read(carteRepositoryProvider);
    if (depot == null) return;
    final Result<Carte> r = await depot.enregistrer(_carte);
    if (r case Echec<Carte>(:final failure) when mounted) {
      afficherEchec(context, failure);
    }
    ref.invalidate(cartesProvider);
  }

  static String _nouvelId(String prefixe) =>
      '$prefixe${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  // --- Caméra -------------------------------------------------------------

  CameraCarte _cadrer(Size taille) {
    final CameraCarte c = CameraCarte.cadrer(_carte.taille, taille);
    _echelleDepart = c.echelle;
    final Offset? f = widget.focus;
    return f == null
        ? c
        : c.centrerSur(f, taille, e: math.max(c.echelle * 3, 0.5));
  }

  double get _echelleMin => _echelleDepart * 0.5;

  void _zoomer(double facteur, Offset point) {
    final CameraCarte? c = _camera;
    if (c == null) return;
    setState(() => _camera = c.zoomer(facteur, point, min: _echelleMin));
  }

  // --- Gestes -------------------------------------------------------------

  double _echellePincement = 1;

  void _debutGeste(ScaleStartDetails d) => _echellePincement = 1;

  void _majGeste(ScaleUpdateDetails d) {
    final CameraCarte? c = _camera;
    if (c == null) return;
    CameraCarte n = c.deplacer(d.focalPointDelta);
    if (d.pointerCount > 1 && d.scale != _echellePincement) {
      n = n.zoomer(
        d.scale / _echellePincement,
        d.localFocalPoint,
        min: _echelleMin,
      );
      _echellePincement = d.scale;
    }
    setState(() => _camera = n);
  }

  void _molette(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      _zoomer(math.pow(0.998, e.scrollDelta.dy).toDouble(), e.localPosition);
    }
  }

  Future<void> _toucher(TapUpDetails d) async {
    final CameraCarte? c = _camera;
    if (c == null) return;
    final Offset image = c.versImage(d.localPosition);
    switch (_outil) {
      case OutilCarte.naviguer:
        setState(() => _selection = elementSous(_carte, c, d.localPosition));
      case OutilCarte.repere:
        await _poserRepere(image);
      case OutilCarte.zone || OutilCarte.trajet:
        setState(() => _brouillon = <Offset>[..._brouillon, image]);
    }
  }

  void _doubleToucher() {
    final CameraCarte? c = _camera;
    final Offset? point = _doubleTap;
    if (c == null || point == null) return;
    final String? id = elementSous(_carte, c, point);
    final Repere? r = _repere(id);
    if (r != null && r.ficheId != null && _cheminFiche(r.ficheId!) != null) {
      widget.surFiche?.call(_cheminFiche(r.ficheId!)!);
    } else if (r?.sousCarte case final String s) {
      widget.surSousCarte?.call(s);
    } else {
      _zoomer(2, point);
    }
  }

  // --- Données ------------------------------------------------------------

  Repere? _repere(String? id) {
    for (final Repere r in _carte.reperes) {
      if (r.id == id) return r;
    }
    return null;
  }

  (Trace, bool)? _trace(String? id) {
    for (final Trace z in _carte.zones) {
      if (z.id == id) return (z, false);
    }
    for (final Trace t in _carte.trajets) {
      if (t.id == id) return (t, true);
    }
    return null;
  }

  ResumeFiche? _fiche(String id) {
    for (final ResumeFiche f
        in ref.read(fichesIndexeesProvider).value ?? const <ResumeFiche>[]) {
      if (f.id == id) return f;
    }
    return null;
  }

  String? _cheminFiche(String id) => _fiche(id)?.chemin;

  // --- Édition ------------------------------------------------------------

  Future<void> _poserRepere(Offset image) async {
    final Repere? r = await dialogueRepere(
      context,
      ref,
      Repere(id: _nouvelId('r'), position: image),
      carte: _carte,
    );
    if (r == null) return;
    _modifier(_carte.copier(reperes: <Repere>[..._carte.reperes, r]));
    setState(() => _selection = r.id);
  }

  Future<void> _modifierSelection() async {
    final Repere? r = _repere(_selection);
    if (r != null) {
      final Repere? n = await dialogueRepere(context, ref, r, carte: _carte);
      if (n == null) return;
      _modifier(
        _carte.copier(
          reperes: <Repere>[
            for (final Repere x in _carte.reperes)
              if (x.id == r.id) n else x,
          ],
        ),
      );
      return;
    }
    final (Trace, bool)? t = _trace(_selection);
    if (t == null) return;
    final Trace? n = await dialogueTrace(context, t.$1, trajet: t.$2);
    if (n == null) return;
    _modifier(_remplacerTrace(n, trajet: t.$2));
  }

  Carte _remplacerTrace(Trace n, {required bool trajet}) => trajet
      ? _carte.copier(
          trajets: <Trace>[
            for (final Trace x in _carte.trajets)
              if (x.id == n.id) n else x,
          ],
        )
      : _carte.copier(
          zones: <Trace>[
            for (final Trace x in _carte.zones)
              if (x.id == n.id) n else x,
          ],
        );

  void _supprimerSelection() {
    final String? id = _selection;
    if (id == null) return;
    _modifier(
      _carte.copier(
        reperes: <Repere>[
          for (final Repere r in _carte.reperes)
            if (r.id != id) r,
        ],
        zones: <Trace>[
          for (final Trace z in _carte.zones)
            if (z.id != id) z,
        ],
        trajets: <Trace>[
          for (final Trace t in _carte.trajets)
            if (t.id != id) t,
        ],
      ),
    );
    setState(() => _selection = null);
  }

  Future<void> _terminerTrace() async {
    final bool trajet = _outil == OutilCarte.trajet;
    if (_brouillon.length < (trajet ? 2 : 3)) return;
    final Trace? t = await dialogueTrace(
      context,
      Trace(
        id: _nouvelId(trajet ? 't' : 'z'),
        points: _brouillon,
        couleur: trajet ? const Color(0xFFE0A030) : const Color(0xFF4A90D9),
      ),
      trajet: trajet,
    );
    if (t == null) return;
    _modifier(
      trajet
          ? _carte.copier(trajets: <Trace>[..._carte.trajets, t])
          : _carte.copier(zones: <Trace>[..._carte.zones, t]),
    );
    setState(() {
      _brouillon = const <Offset>[];
      _selection = t.id;
    });
  }

  // --- Affichage ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final CarteRepository? depot = ref.watch(carteRepositoryProvider);
    if (depot == null) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    // Fond de l'époque choisie (curseur du graphe ou puces des versions).
    final VersionCarte? version = versionPour(
      _carte,
      ref.watch(epoqueCouranteProvider)?.$2,
      ref.watch(catalogueCalendriersProvider),
    );
    if (widget.interactive) ref.watch(fichesIndexeesProvider);
    final CouleursCarte couleurs = (
      fond: cs.surfaceContainerLowest,
      repere: cs.primary,
      repereSelection: cs.tertiary,
      texte: cs.onSurface,
      contourTexte: cs.surface,
      brouillon: cs.secondary,
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints contraintes) {
        final Size taille = contraintes.biggest;
        if (_camera == null || _taille != taille) {
          _camera = _camera == null
              ? _cadrer(taille)
              // Garde le centre quand la fenêtre change de taille.
              : _camera!.deplacer(
                  Offset(
                        taille.width - _taille.width,
                        taille.height - _taille.height,
                      ) /
                      2,
                );
          _taille = taille;
        }
        final Widget dessin = CustomPaint(
          key: ClesCarte.vue,
          size: taille,
          painter: PeintreCarte(
            carte: _carte,
            tuiles: version?.tuiles ?? _carte.tuiles,
            camera: _camera!,
            cache: _cacheDe(depot),
            dessin: _renduDe(
              depot,
              ref.watch(packsTamponsProvider).value ?? const <PackTampons>[],
            ),
            couleurs: couleurs,
            selection: _selection,
            brouillon: _brouillon,
            brouillonFerme: _outil == OutilCarte.zone,
            densite: MediaQuery.devicePixelRatioOf(context),
          ),
        );
        if (!widget.interactive) return ClipRect(child: dessin);
        return ClipRect(
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Listener(
                  onPointerSignal: _molette,
                  child: GestureDetector(
                    onScaleStart: _debutGeste,
                    onScaleUpdate: _majGeste,
                    onTapUp: (TapUpDetails d) => unawaited(_toucher(d)),
                    onDoubleTapDown: (TapDownDetails d) =>
                        _doubleTap = d.localPosition,
                    onDoubleTap: _doubleToucher,
                    child: dessin,
                  ),
                ),
              ),
              if (widget.editable)
                Positioned(
                  top: Espacements.s,
                  left: Espacements.s,
                  right: Espacements.s,
                  child: _barreOutils(context),
                ),
              if (_carte.versions.isNotEmpty)
                Positioned(
                  bottom: Espacements.s,
                  right: Espacements.s,
                  child: _puceVersions(context, version),
                ),
              if (_selection != null)
                Positioned(
                  left: Espacements.s,
                  bottom: Espacements.s,
                  child: _carteSelection(context),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _barreOutils(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool trace = _outil == OutilCarte.zone || _outil == OutilCarte.trajet;
    final String? consigne = switch (_outil) {
      OutilCarte.naviguer => null,
      OutilCarte.repere => l10n.carteAideRepere,
      OutilCarte.zone => l10n.carteAideZone,
      OutilCarte.trajet => l10n.carteAideTrajet,
    };
    return Wrap(
      spacing: Espacements.s,
      runSpacing: Espacements.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Material(
          elevation: 2,
          borderRadius: BorderRadius.circular(Rayons.moyen),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final OutilCarte o in OutilCarte.values)
                IconButton(
                  key: ClesCarte.outil(o),
                  isSelected: _outil == o,
                  tooltip: _libelleOutil(l10n, o),
                  icon: Icon(_iconeOutil(o)),
                  onPressed: () => setState(() {
                    _outil = o;
                    _brouillon = const <Offset>[];
                  }),
                ),
              const SizedBox(height: 24, child: VerticalDivider()),
              IconButton(
                key: ClesCarte.annuler,
                tooltip: l10n.carteAnnuler,
                icon: const Icon(Icons.undo),
                onPressed: _annulations.isEmpty ? null : _annuler,
              ),
              IconButton(
                tooltip: l10n.carteRecentrer,
                icon: const Icon(Icons.fit_screen_outlined),
                onPressed: () => setState(() => _camera = _cadrer(_taille)),
              ),
            ],
          ),
        ),
        if (consigne != null)
          Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(Rayons.moyen),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Espacements.m,
                vertical: Espacements.s,
              ),
              child: Text(consigne),
            ),
          ),
        if (trace && _brouillon.isNotEmpty) ...<Widget>[
          FilledButton(
            key: ClesCarte.terminer,
            onPressed:
                _brouillon.length >= (_outil == OutilCarte.trajet ? 2 : 3)
                ? () => unawaited(_terminerTrace())
                : null,
            child: Text(l10n.carteTerminer),
          ),
          OutlinedButton(
            onPressed: () => setState(() => _brouillon = const <Offset>[]),
            child: Text(l10n.carteAbandonner),
          ),
        ],
      ],
    );
  }

  static IconData _iconeOutil(OutilCarte o) => switch (o) {
    OutilCarte.naviguer => Icons.pan_tool_outlined,
    OutilCarte.repere => Icons.add_location_alt_outlined,
    OutilCarte.zone => Icons.pentagon_outlined,
    OutilCarte.trajet => Icons.route_outlined,
  };

  static String _libelleOutil(AppLocalizations l10n, OutilCarte o) =>
      switch (o) {
        OutilCarte.naviguer => l10n.carteOutilNaviguer,
        OutilCarte.repere => l10n.carteOutilRepere,
        OutilCarte.zone => l10n.carteOutilZone,
        OutilCarte.trajet => l10n.carteOutilTrajet,
      };

  /// Fonds datés : choisir un fond règle l'époque commune (graphe compris).
  Widget _puceVersions(BuildContext context, VersionCarte? actuelle) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Material(
      key: ClesCarte.versions,
      elevation: 2,
      borderRadius: BorderRadius.circular(Rayons.moyen),
      child: Padding(
        padding: const EdgeInsets.all(Espacements.xs),
        child: Wrap(
          spacing: Espacements.xs,
          children: <Widget>[
            ChoiceChip(
              label: Text(l10n.carteFondPrincipal),
              selected: actuelle == null,
              onSelected: (_) =>
                  ref.read(epoqueCouranteProvider.notifier).choisir(null),
            ),
            for (final VersionCarte v in _carte.versions)
              ChoiceChip(
                label: Text(v.libelle.isEmpty ? '${v.epoque}' : v.libelle),
                selected: actuelle?.id == v.id,
                onSelected: (_) {
                  final int? d = debutEpoque(
                    v.epoque,
                    ref.read(catalogueCalendriersProvider),
                  );
                  if (d != null) {
                    ref.read(epoqueCouranteProvider.notifier).choisir((d, d));
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Aperçu de l'élément choisi : fiche du repère, sous-carte, actions.
  Widget _carteSelection(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Repere? r = _repere(_selection);
    final (Trace, bool)? t = _trace(_selection);
    if (r == null && t == null) return const SizedBox.shrink();
    final ResumeFiche? fiche = r?.ficheId == null ? null : _fiche(r!.ficheId!);
    final Entite? lue = fiche == null
        ? null
        : ref.read(entiteServiceProvider)?.lireImmediat(fiche.chemin);
    final String titre = fiche?.titre ?? r?.libelle ?? t!.$1.libelle;
    final String detail = switch ((r, t, lue)) {
      (Repere(), _, final Entite e) => ApercuFicheLien.extrait(e.corps),
      (Repere(:final String? ficheId), _, _) when ficheId != null =>
        l10n.carteFicheIntrouvable,
      (_, (final Trace tr, true), _) => tr.duree,
      _ => '',
    };
    return Card(
      key: ClesCarte.carteApercu,
      elevation: 6,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.all(Espacements.m),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    r != null
                        ? iconeRepere(r.icone)
                        : (t!.$2
                              ? Icons.route_outlined
                              : Icons.pentagon_outlined),
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: Espacements.s),
                  Expanded(
                    child: Text(
                      titre.isEmpty ? '—' : titre,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _selection = null),
                  ),
                ],
              ),
              if (detail.isNotEmpty) ...<Widget>[
                const SizedBox(height: Espacements.xs),
                Text(
                  detail,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: Espacements.s),
              Wrap(
                spacing: Espacements.s,
                runSpacing: Espacements.xs,
                children: <Widget>[
                  if (fiche != null && widget.surFiche != null)
                    FilledButton.tonal(
                      key: ClesCarte.ouvrirFiche,
                      onPressed: () => widget.surFiche!(fiche.chemin),
                      child: Text(l10n.carteOuvrirFiche),
                    ),
                  if (r?.sousCarte case final String s
                      when widget.surSousCarte != null)
                    FilledButton.tonal(
                      key: ClesCarte.ouvrirSousCarte,
                      onPressed: () => widget.surSousCarte!(s),
                      child: Text(l10n.carteOuvrirSousCarte),
                    ),
                  if (widget.editable) ...<Widget>[
                    TextButton(
                      key: ClesCarte.modifierElement,
                      onPressed: () => unawaited(_modifierSelection()),
                      child: Text(l10n.carteModifier),
                    ),
                    TextButton(
                      key: ClesCarte.supprimerElement,
                      onPressed: _supprimerSelection,
                      child: Text(l10n.carteSupprimerElement),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
