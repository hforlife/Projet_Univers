import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/application/epoque_courante.dart';
import 'package:projet_univers/features/calendriers/data/requetes_dates.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';
import 'package:projet_univers/features/espace/presentation/vue_fiches.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/graphe/data/graphe_repository.dart';
import 'package:projet_univers/features/graphe/domain/camera_graphe.dart';
import 'package:projet_univers/features/graphe/domain/dispositions_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/graphe/presentation/peintre_graphe.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/recherche/application/recherche_providers.dart';
import 'package:projet_univers/features/tags/domain/arbre_tags.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesGraphe {
  static const Key toiles = Key('graphe.toiles');
  static const Key disposition = Key('graphe.disposition');
  static Key relation(String code) => Key('graphe.relation.$code');
  static const Key liens = Key('graphe.liens');
  static const Key halos = Key('graphe.halos');
  static const Key taille = Key('graphe.taille');
  static const Key orphelines = Key('graphe.orphelines');
  static const Key chemin = Key('graphe.chemin');
  static const Key cheminTrouve = Key('graphe.cheminTrouve');
  static const Key epoque = Key('graphe.epoque');
  static const Key tout = Key('graphe.tout');
  static Key type(String code) => Key('graphe.type.$code');
  static const Key canevas = Key('graphe.canevas');
  static const Key recherche = Key('graphe.recherche');
  static const Key carte = Key('graphe.carte');
  static const Key legende = Key('graphe.legende');
}

/// Couleur stable d'un type de relation (même couleur d'une session à
/// l'autre, contrairement à `String.hashCode`).
Color couleurRelation(String code, List<Color> palette) {
  int h = 0;
  for (final int c in code.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return palette[h % palette.length];
}

/// Graphe interactif des fiches : vue globale ou locale, filtres,
/// recherche, légende, zoom et déplacement, clic pour ouvrir une fiche.
class GrapheVue extends ConsumerStatefulWidget {
  const new({this.centreInitial, this.surOuvrir, super.key});

  /// Id de la fiche au centre de la vue locale (ouverture depuis une fiche).
  final String? centreInitial;

  /// Ouverture d'une fiche ; par défaut [ActionsFiches.ouvrir].
  final void Function(BuildContext context, NoeudGraphe noeud)? surOuvrir;

  @override
  ConsumerState<GrapheVue> createState() => _GrapheVueState();
}

class _GrapheVueState extends ConsumerState<GrapheVue> {
  late final MoteurGraphe _moteur = ref.read(fabriqueMoteurProvider)();
  final ValueNotifier<Float32List?> _positions = ValueNotifier<Float32List?>(
    null,
  );
  final CacheEtiquettes _cache = CacheEtiquettes();
  StreamSubscription<Float32List>? _abonnement;

  late bool _local;
  String? _centre;
  int _profondeur = 1;
  FiltreGraphe _filtre = const FiltreGraphe();

  /// Caméra : un zoom ou un déplacement ne reconstruit que le canevas,
  /// pas la barre d'outils ni les panneaux (lot V3-1).
  final ValueNotifier<CameraGraphe> _cameraVue = ValueNotifier<CameraGraphe>(
    const CameraGraphe(),
  );
  CameraGraphe get _camera => _cameraVue.value;
  set _camera(CameraGraphe c) => _cameraVue.value = c;
  bool _cameraManuelle = false;
  Size _taille = Size.zero;
  double _echelleGeste = 1;
  Offset? _doubleTap;

  GrapheDonnees _affiche = GrapheDonnees.vide();
  Object? _cleAffiche;
  bool _plafonne = false;
  int? _selection;

  /// Nœud survolé : seul le canevas se redessine (le survol changeait de
  /// nœud à chaque mouvement de souris et reconstruisait tout l'écran).
  final ValueNotifier<int?> _survol = ValueNotifier<int?>(null);

  DispositionGraphe _disposition = DispositionGraphe.forces;
  bool _halos = true;
  bool _tailleLiens = true;
  bool _orphelines = true;

  /// Chemin le plus court affiché (indices dans [_affiche]).
  List<int>? _chemin;
  bool _cheminIntrouvable = false;

  /// Période retenue (jours absolus), `null` : tout.
  /// Époque commune au graphe et aux cartes (fond daté affiché).
  RangeValues? get _epoque {
    final (int, int)? e = ref.read(epoqueCouranteProvider);
    return e == null ? null : RangeValues(e.$1.toDouble(), e.$2.toDouble());
  }

  void _choisirEpoque(RangeValues? r) => ref
      .read(epoqueCouranteProvider.notifier)
      .choisir(r == null ? null : (r.start.round(), r.end.round()));
  List<(int, List<int>)> _groupes = const <(int, List<int>)>[];

  /// Largeur à partir de laquelle filtres et fiche sont en panneaux.
  static const double largeurPanneaux = 1000;

  /// Relations tracées en pointillés (oppositions).
  static bool estOpposition(String code) =>
      code.contains('ennemi') ||
      code.contains('rival') ||
      code.contains('adversaire');

  @override
  void initState() {
    super.initState();
    _centre = widget.centreInitial;
    _local =
        widget.centreInitial != null ||
        ref.read(reglagesGrapheControleurProvider).localParDefaut;
    _abonnement = _moteur.positions.listen((Float32List p) {
      // Disposition calculée : la simulation ne déplace plus rien.
      if (_disposition != DispositionGraphe.forces) return;
      _positions.value = p;
      // Tant que l'utilisateur n'a pas bougé la vue, elle suit le graphe.
      if (!_cameraManuelle && mounted) setState(_cadrer);
    });
  }

  @override
  void dispose() {
    unawaited(_abonnement?.cancel());
    unawaited(_moteur.fermer());
    _cache.dispose();
    _positions.dispose();
    _cameraVue.dispose();
    _survol.dispose();
    super.dispose();
  }

  /// Graphe à afficher pour les réglages courants.
  (GrapheDonnees, bool) _calculer(GrapheDonnees base, int plafond) {
    GrapheDonnees g = base.filtrer(_filtre);
    if (_local) {
      final String? c = _centre;
      g = c == null ? GrapheDonnees.vide() : g.local(c, _profondeur);
    }
    if (!_orphelines) g = g.sansOrphelins();
    // Mode Simple : pas de filtre par époque (le curseur est masqué).
    final RangeValues? epoque = PorteeModeInterface.avance(context)
        ? _epoque
        : null;
    if (epoque != null) {
      // Une fiche datée hors de la période disparaît ; une fiche sans
      // date reste.
      final Map<String, (int, int)> dates = _datesParFiche();
      g = g.garder(<String>{
        for (final NoeudGraphe x in g.noeuds)
          if (dates[x.id] case final (int, int) d
              when d.$2 < epoque.start || d.$1 > epoque.end)
            ''
          else
            x.id,
      });
    }
    final bool plafonne = g.noeuds.length > plafond;
    return (g.plafonner(plafond, centre: _local ? _centre : null), plafonne);
  }

  void _afficher(GrapheDonnees g) {
    final Float32List? p = _positions.value;
    final Map<String, (double, double)> connues = <String, (double, double)>{
      if (p != null && p.length >= _affiche.noeuds.length * 2)
        for (int i = 0; i < _affiche.noeuds.length; i++)
          _affiche.noeuds[i].id: (p[2 * i], p[2 * i + 1]),
    };
    final String? idSelection = _selection == null
        ? null
        : _affiche.noeuds[_selection!].id;
    _affiche = g;
    _selection = idSelection == null ? null : g.indiceDe(idSelection);
    _survol.value = null;
    _chemin = null;
    _groupes = g.groupes(DispositionsGraphe.typesGroupes);
    if (_disposition == DispositionGraphe.forces) {
      _positions.value = null;
      _moteur.demarrer(g, precedentes: connues);
    } else {
      unawaited(_disposer(g, _disposition));
    }
  }

  /// Dates des fiches (début le plus tôt, fin la plus tardive).
  Map<String, (int, int)> _datesParFiche() {
    final Map<String, (int, int)> m = <String, (int, int)>{};
    for (final DateChronologie d
        in ref.read(chronologieProvider).value ?? const <DateChronologie>[]) {
      final (int, int)? e = m[d.entiteId];
      m[d.entiteId] = e == null
          ? (d.debut, d.fin)
          : (math.min(e.$1, d.debut), math.max(e.$2, d.fin));
    }
    return m;
  }

  void _changerDisposition(DispositionGraphe d) => setState(() {
    _disposition = d;
    _cameraManuelle = false;
    if (d == DispositionGraphe.forces) {
      _afficher(_affiche);
    } else {
      // La simulation s'arrête : un graphe vide ne calcule rien.
      _moteur.demarrer(GrapheDonnees.vide());
      unawaited(_disposer(_affiche, d));
    }
  });

  /// Au-delà, une disposition calculée l'est dans un isolat : l'interface
  /// ne se fige pas sur un grand graphe.
  static const int seuilIsolat = 400;

  /// Numéro du dernier calcul demandé : un résultat périmé est ignoré.
  int _calcul = 0;

  /// Fonction statique : la fermeture envoyée à l'isolat ne capture que
  /// ses arguments.
  static Future<Float32List> _calculerIsole(
    GrapheDonnees g,
    DispositionGraphe d,
    int? racine,
  ) => Isolate.run(
    () => DispositionsGraphe.calculer(g, d, racine: racine),
    debugName: 'disposition du graphe',
  );

  Future<void> _disposer(GrapheDonnees g, DispositionGraphe d) async {
    final int numero = ++_calcul;
    final int? racine = _selection;
    final Float32List p;
    if (g.noeuds.length < seuilIsolat) {
      p = DispositionsGraphe.calculer(g, d, racine: racine);
    } else {
      // Pendant le calcul : pas d'anciennes positions d'un autre graphe.
      _positions.value = null;
      p = await _calculerIsole(g, d, racine);
    }
    if (!mounted || numero != _calcul || g != _affiche) return;
    _positions.value = p;
    _cadrer();
  }

  void _cheminVers(NoeudGraphe cible) {
    final int? de = _selection;
    final int? vers = _affiche.indiceDe(cible.id);
    if (de == null || vers == null) return;
    final List<int>? c = _affiche.cheminLePlusCourt(de, vers);
    setState(() {
      _chemin = c;
      _cheminIntrouvable = c == null;
    });
  }

  void _cadrer() {
    final Float32List? p = _positions.value;
    final int n = _affiche.noeuds.length;
    if (p == null || n == 0 || _taille.isEmpty) return;
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;
    for (int i = 0; i < n; i++) {
      minX = math.min(minX, p[2 * i]);
      maxX = math.max(maxX, p[2 * i]);
      minY = math.min(minY, p[2 * i + 1]);
      maxY = math.max(maxY, p[2 * i + 1]);
    }
    _camera = CameraGraphe.cadrer(
      Rect.fromLTRB(minX, minY, maxX, maxY).inflate(20),
      _taille,
    );
  }

  void _ouvrir(int i) {
    final NoeudGraphe n = _affiche.noeuds[i];
    final void Function(BuildContext, NoeudGraphe)? rappel = widget.surOuvrir;
    if (rappel != null) {
      rappel(context, n);
    } else {
      unawaited(ActionsFiches.ouvrir(context, n.chemin));
    }
  }

  void _choisirNoeud(NoeudGraphe n) {
    final int? i = _affiche.indiceDe(n.id);
    final Float32List? p = _positions.value;
    if (i != null && p != null) {
      setState(() {
        _selection = i;
        _cameraManuelle = true;
        _camera = _camera
            .centrerSur(Offset(p[2 * i], p[2 * i + 1]), _taille)
            .zoomer(
              math.max(1, 1.6 / _camera.echelle),
              _taille.center(Offset.zero),
            );
      });
    } else {
      // Pas affiché (filtre, plafond, autre voisinage) : vue locale sur lui.
      setState(() {
        _local = true;
        _centre = n.id;
        _cameraManuelle = false;
      });
    }
  }

  Map<String, Color> _couleursTypes(RegistreTypes registre) => <String, Color>{
    for (final TypeFiche t in registre.types)
      t.code: ApparenceFiche.couleur(context, t),
    GrapheRepository.typeToile: Theme.of(context).colorScheme.primary,
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final ReglagesGraphe reglages = ref.watch(reglagesGrapheControleurProvider);
    ref.watch(epoqueCouranteProvider);
    final GrapheDonnees? base = ref.watch(grapheCoffreProvider).value;

    if (base != null) {
      final Object cle = (
        identityHashCode(base),
        _filtre,
        _local,
        _centre,
        _profondeur,
        reglages.plafond,
        _orphelines,
        _epoque,
      );
      if (cle != _cleAffiche) {
        _cleAffiche = cle;
        final (GrapheDonnees g, bool plafonne) = _calculer(
          base,
          reglages.plafond,
        );
        _plafonne = plafonne;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _afficher(g));
        });
      }
    }

    final List<Color> palette = theme.brightness == Brightness.dark
        ? JetonsDesign.couleursRelationsSombre
        : JetonsDesign.couleursRelationsClair;
    final int? selection = _selection;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints cc) {
        final bool large = cc.maxWidth >= largeurPanneaux;
        final Widget zone = Stack(
          children: <Widget>[
            Positioned.fill(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints c) {
                  _taille = c.biggest;
                  // Couche à part : redessiner le graphe à chaque image
                  // ne redessine ni la barre d'outils, ni la légende.
                  return RepaintBoundary(
                    child: _canevas(theme, registre, palette),
                  );
                },
              ),
            ),
            Positioned(
              top: Espacements.s,
              left: Espacements.s,
              right: Espacements.s,
              child: _barreOutils(l10n, theme, base, registre, large: large),
            ),
            if (_affiche.noeuds.isEmpty)
              Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Espacements.l),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          _local && _centre == null
                              ? l10n.grapheChoisirCentre
                              : l10n.grapheVide,
                        ),
                        // Aucune fiche du tout : en créer une.
                        if (base != null && base.noeuds.isEmpty) ...<Widget>[
                          const SizedBox(height: Espacements.m),
                          FilledButton.icon(
                            onPressed: () => ActionsFiches.creer(context, ref),
                            icon: const Icon(Icons.add),
                            label: Text(l10n.ficheNouvelle),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            if (!large && (selection == null || _taille.width >= 700))
              Positioned(
                left: Espacements.s,
                bottom: Espacements.s,
                child: _Legende(
                  key: ClesGraphe.legende,
                  graphe: _affiche,
                  registre: registre,
                  palette: palette,
                ),
              ),
            Positioned(
              right: Espacements.s,
              top: 0,
              bottom: 0,
              child: Center(
                child: Material(
                  color: theme.colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Rayons.moyen),
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: l10n.grapheZoomPlus,
                        icon: const Icon(Icons.add),
                        onPressed: () => setState(() {
                          _cameraManuelle = true;
                          _camera = _camera.zoomer(
                            1.4,
                            _taille.center(Offset.zero),
                          );
                        }),
                      ),
                      IconButton(
                        tooltip: l10n.grapheZoomMoins,
                        icon: const Icon(Icons.remove),
                        onPressed: () => setState(() {
                          _cameraManuelle = true;
                          _camera = _camera.zoomer(
                            1 / 1.4,
                            _taille.center(Offset.zero),
                          );
                        }),
                      ),
                      IconButton(
                        tooltip: l10n.grapheRecentrer,
                        icon: const Icon(Icons.center_focus_weak),
                        onPressed: () => setState(() {
                          _cameraManuelle = false;
                          _cadrer();
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_curseurEpoque(l10n, theme) case final Widget c)
              Positioned(
                left: large ? Espacements.m : Espacements.s,
                right: large ? Espacements.m + 56 : Espacements.s + 56,
                bottom: large ? Espacements.m : 76,
                child: c,
              ),
            if (!large &&
                selection != null &&
                selection < _affiche.noeuds.length)
              Positioned(
                bottom: Espacements.s,
                left: Espacements.s,
                right: Espacements.s,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: _CarteNoeud(
                      key: ClesGraphe.carte,
                      noeud: _affiche.noeuds[selection],
                      degre: _affiche.degres[selection],
                      registre: registre,
                      surOuvrir: () => _ouvrir(selection),
                      surCentrer: () => setState(() {
                        _local = true;
                        _centre = _affiche.noeuds[selection].id;
                        _cameraManuelle = false;
                      }),
                    ),
                  ),
                ),
              ),
          ],
        );
        final NoeudGraphe? choisi =
            selection != null && selection < _affiche.noeuds.length
            ? _affiche.noeuds[selection]
            : null;
        if (!large) return zone;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              width: 250,
              child: _panneauFiltres(l10n, theme, base, registre, palette),
            ),
            Expanded(child: zone),
            if (choisi != null)
              SizedBox(
                width: 300,
                child: _panneauSelection(
                  l10n,
                  theme,
                  choisi,
                  registre,
                  palette,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _canevas(
    ThemeData theme,
    RegistreTypes registre,
    List<Color> palette,
  ) {
    // Calculés une fois par construction, pas à chaque mouvement de la
    // caméra.
    final Set<String> stylesPointilles = <String>{
      for (final String t in _affiche.typesRelation)
        if (estOpposition(t)) t,
    };
    final Map<String, Color> couleursAretes = <String, Color>{
      for (final String t in _affiche.typesRelation)
        t: couleurRelation(t, palette),
    };
    final Map<String, Color> couleursTypes = _couleursTypes(registre);
    final TextStyle styleEtiquette =
        theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurface,
        ) ??
        const TextStyle(fontSize: 11);
    return Listener(
      onPointerSignal: (PointerSignalEvent e) {
        if (e is PointerScrollEvent) {
          _cameraManuelle = true;
          _camera = _camera.zoomer(
            math.exp(-e.scrollDelta.dy / 400),
            e.localPosition,
          );
        }
      },
      child: MouseRegion(
        onHover: (PointerHoverEvent e) {
          final int? i = noeudSous(
            e.localPosition,
            _affiche,
            _positions.value,
            _camera,
          );
          _survol.value = i;
        },
        onExit: (_) {
          _survol.value = null;
        },
        child: GestureDetector(
          key: ClesGraphe.canevas,
          behavior: HitTestBehavior.opaque,
          onScaleStart: (ScaleStartDetails _) =>
              _echelleGeste = _camera.echelle,
          onScaleUpdate: (ScaleUpdateDetails d) {
            _cameraManuelle = true;
            CameraGraphe c = _camera.deplacer(d.focalPointDelta);
            if (d.scale != 1) {
              c = c.zoomer(
                _echelleGeste * d.scale / c.echelle,
                d.localFocalPoint,
              );
            }
            _camera = c;
          },
          onTapUp: (TapUpDetails d) => setState(
            () => _selection = noeudSous(
              d.localPosition,
              _affiche,
              _positions.value,
              _camera,
            ),
          ),
          onDoubleTapDown: (TapDownDetails d) => _doubleTap = d.localPosition,
          onDoubleTap: () {
            final Offset? o = _doubleTap;
            if (o == null) return;
            final int? i = noeudSous(o, _affiche, _positions.value, _camera);
            if (i != null) _ouvrir(i);
          },
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[_cameraVue, _survol]),
            builder: (BuildContext context, Widget? _) => CustomPaint(
              painter: PeintreGraphe(
                groupes: _halos ? _groupes : const <(int, List<int>)>[],
                couleursHalos: palette,
                tailleSelonLiens: _tailleLiens,
                stylesPointilles: stylesPointilles,
                chemin: _chemin,
                graphe: _affiche,
                positions: _positions,
                camera: _camera,
                couleursTypes: couleursTypes,
                couleurDefaut: theme.colorScheme.outline,
                couleursAretes: couleursAretes,
                couleurLien: theme.colorScheme.outline.withValues(alpha: 0.5),
                couleurSelection: theme.colorScheme.onSurface,
                styleEtiquette: styleEtiquette,
                cache: _cache,
                selection: _selection,
                survol: _survol.value,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  /// « Tout », puis un type à la fois (raccourci des filtres).
  Widget _pastillesTypes(
    AppLocalizations l10n,
    GrapheDonnees base,
    RegistreTypes registre,
  ) {
    final List<TypeFiche> types = <TypeFiche>[
      for (final TypeFiche t in registre.types)
        if (base.noeuds.any((NoeudGraphe n) => n.type == t.code)) t,
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          ChoiceChip(
            key: ClesGraphe.tout,
            label: Text(l10n.grapheTout),
            selected: _filtre.types.isEmpty,
            showCheckmark: false,
            onSelected: (_) => setState(() {
              _filtre = _filtre.copyWith(types: const <String>{});
              _cameraManuelle = false;
            }),
          ),
          for (final TypeFiche t in types)
            Padding(
              padding: const EdgeInsets.only(left: Espacements.xs + 2),
              child: ChoiceChip(
                key: ClesGraphe.type(t.code),
                label: Text(ApparenceFiche.libelleTypePluriel(l10n, t)),
                selected:
                    _filtre.types.length == 1 && _filtre.types.contains(t.code),
                showCheckmark: false,
                onSelected: (_) => setState(() {
                  _filtre = _filtre.copyWith(types: <String>{t.code});
                  _cameraManuelle = false;
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _barreOutils(
    AppLocalizations l10n,
    ThemeData theme,
    GrapheDonnees? base,
    RegistreTypes registre, {
    bool large = false,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Espacements.s),
      child: Wrap(
        spacing: Espacements.s,
        runSpacing: Espacements.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          SegmentedButton<bool>(
            segments: <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: false,
                icon: const Icon(Icons.public),
                label: Text(l10n.grapheGlobal),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(Icons.hub_outlined),
                label: Text(l10n.grapheLocal),
              ),
            ],
            selected: <bool>{_local},
            onSelectionChanged: (Set<bool> s) => setState(() {
              _local = s.single;
              _cameraManuelle = false;
              // Centre par défaut : la fiche sélectionnée.
              final int? sel = _selection;
              if (_local && _centre == null && sel != null) {
                _centre = _affiche.noeuds[sel].id;
              }
            }),
          ),
          if (_local)
            DropdownButton<int>(
              value: _profondeur,
              underline: const SizedBox.shrink(),
              items: <DropdownMenuItem<int>>[
                for (int p = 1; p <= 3; p++)
                  DropdownMenuItem<int>(
                    value: p,
                    child: Text('${l10n.grapheProfondeur} $p'),
                  ),
              ],
              onChanged: (int? p) {
                if (p != null) setState(() => _profondeur = p);
              },
            ),
          if (!large) SizedBox(width: 220, child: _recherche(l10n, base)),
          if (PorteeModeInterface.avance(context))
            _choixDisposition(l10n, large: large),
          if (!large)
            Badge(
              isLabelVisible: !_filtre.estVide,
              child: IconButton(
                tooltip: l10n.grapheFiltres,
                icon: const Icon(Icons.filter_alt_outlined),
                onPressed: base == null
                    ? null
                    : () => _ouvrirFiltres(l10n, base, registre),
              ),
            ),
          if (PorteeModeInterface.avance(context))
            IconButton(
              tooltip: l10n.grapheReglages,
              icon: const Icon(Icons.tune),
              onPressed: () => _ouvrirReglages(l10n),
            ),
          Text(
            l10n.grapheResume(_affiche.noeuds.length, _affiche.aretes.length),
            style: theme.textTheme.bodySmall,
          ),
          if (base != null && !large) _pastillesTypes(l10n, base, registre),
          if (_plafonne)
            Text(
              l10n.graphePlafonne(
                ref.read(reglagesGrapheControleurProvider).plafond,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
        ],
      ),
    ),
  );

  Widget _recherche(
    AppLocalizations l10n,
    GrapheDonnees? base, {
    void Function(NoeudGraphe n)? surChoix,
    String? indice,
    Key? cle,
  }) => Autocomplete<NoeudGraphe>(
    displayStringForOption: (NoeudGraphe n) => n.titre,
    optionsBuilder: (TextEditingValue v) {
      final String s = v.text.trim().toLowerCase();
      if (s.isEmpty || base == null) {
        return const Iterable<NoeudGraphe>.empty();
      }
      return base.noeuds
          .where((NoeudGraphe n) => n.titre.toLowerCase().contains(s))
          .take(10);
    },
    onSelected: surChoix ?? _choisirNoeud,
    fieldViewBuilder:
        (
          BuildContext context,
          TextEditingController controleur,
          FocusNode focus,
          VoidCallback valider,
        ) => TextField(
          key: cle ?? ClesGraphe.recherche,
          controller: controleur,
          focusNode: focus,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 18),
            hintText: indice ?? l10n.grapheChercher,
          ),
          onSubmitted: (_) => valider(),
        ),
  );

  static IconData _iconeDisposition(DispositionGraphe d) => switch (d) {
    DispositionGraphe.forces => Icons.bubble_chart_outlined,
    DispositionGraphe.radial => Icons.radar,
    DispositionGraphe.hierarchie => Icons.account_tree_outlined,
    DispositionGraphe.factions => Icons.workspaces_outline,
  };

  static String _libelleDisposition(
    AppLocalizations l10n,
    DispositionGraphe d,
  ) => switch (d) {
    DispositionGraphe.forces => l10n.grapheDispoForces,
    DispositionGraphe.radial => l10n.grapheDispoRadial,
    DispositionGraphe.hierarchie => l10n.grapheDispoHierarchie,
    DispositionGraphe.factions => l10n.grapheDispoFactions,
  };

  /// Forces, Radial, Hiérarchie, Par faction : boutons sur grand écran,
  /// menu sinon.
  Widget _choixDisposition(AppLocalizations l10n, {required bool large}) {
    if (!large) {
      return PopupMenuButton<DispositionGraphe>(
        key: ClesGraphe.disposition,
        tooltip: l10n.grapheDisposition,
        icon: Icon(_iconeDisposition(_disposition)),
        initialValue: _disposition,
        onSelected: _changerDisposition,
        itemBuilder: (BuildContext _) => <PopupMenuEntry<DispositionGraphe>>[
          for (final DispositionGraphe d in DispositionGraphe.values)
            PopupMenuItem<DispositionGraphe>(
              value: d,
              child: Text(_libelleDisposition(l10n, d)),
            ),
        ],
      );
    }
    return SegmentedButton<DispositionGraphe>(
      key: ClesGraphe.disposition,
      showSelectedIcon: false,
      segments: <ButtonSegment<DispositionGraphe>>[
        for (final DispositionGraphe d in DispositionGraphe.values)
          ButtonSegment<DispositionGraphe>(
            value: d,
            icon: Icon(_iconeDisposition(d), size: 16),
            label: Text(_libelleDisposition(l10n, d)),
          ),
      ],
      selected: <DispositionGraphe>{_disposition},
      onSelectionChanged: (Set<DispositionGraphe> s) =>
          _changerDisposition(s.single),
    );
  }

  /// Panneau de gauche (grand écran) : recherche, types, relations,
  /// options d'affichage.
  Widget _panneauFiltres(
    AppLocalizations l10n,
    ThemeData theme,
    GrapheDonnees? base,
    RegistreTypes registre,
    List<Color> palette,
  ) {
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    final StyleUnivers style = StyleUnivers.de(context);
    // Mode Simple : ni regroupement en halos ni taille selon les liens.
    final bool avance = PorteeModeInterface.avance(context);
    final Map<String, int> nombres = <String, int>{};
    for (final NoeudGraphe n in base?.noeuds ?? const <NoeudGraphe>[]) {
      nombres[n.type] = (nombres[n.type] ?? 0) + 1;
    }
    final List<TypeFiche> types = <TypeFiche>[
      for (final TypeFiche t in registre.types)
        if (nombres.containsKey(t.code)) t,
    ];
    final List<String> relations = (base?.typesRelation.toList() ?? <String>[])
      ..sort();

    bool typeVisible(String t) =>
        _filtre.types.isEmpty || _filtre.types.contains(t);
    void basculerType(String t) => setState(() {
      final Set<String> tous = <String>{
        for (final TypeFiche x in types) x.code,
      };
      final Set<String> actuels = _filtre.types.isEmpty
          ? <String>{...tous}
          : <String>{..._filtre.types};
      actuels.contains(t) ? actuels.remove(t) : actuels.add(t);
      _filtre = _filtre.copyWith(
        types: actuels.length == tous.length ? const <String>{} : actuels,
      );
      _cameraManuelle = false;
    });
    bool relationVisible(String r) =>
        _filtre.relations.isEmpty || _filtre.relations.contains(r);
    void basculerRelation(String r) => setState(() {
      final Set<String> actuels = _filtre.relations.isEmpty
          ? <String>{...relations}
          : <String>{..._filtre.relations};
      actuels.contains(r) ? actuels.remove(r) : actuels.add(r);
      _filtre = _filtre.copyWith(
        relations: actuels.length == relations.length
            ? const <String>{}
            : actuels,
      );
    });

    Widget titre(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacements.xs,
        Espacements.m,
        0,
        Espacements.xs,
      ),
      child: Text(t.toUpperCase(), style: style.titreSection),
    );
    Widget ligne({
      required Key key,
      required bool coche,
      required VoidCallback surTap,
      required Widget pastille,
      required String libelle,
      String? nombre,
    }) => InkWell(
      key: key,
      onTap: surTap,
      borderRadius: BorderRadius.circular(Rayons.petit),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 28,
              height: 24,
              child: Checkbox(
                value: coche,
                visualDensity: VisualDensity.compact,
                onChanged: (_) => surTap(),
              ),
            ),
            const SizedBox(width: 4),
            pastille,
            const SizedBox(width: Espacements.s),
            Expanded(
              child: Text(
                libelle,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ),
            if (nombre != null)
              Text(
                nombre,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
    Widget trait(Color c, {bool pointille = false}) => SizedBox(
      width: 18,
      height: 10,
      child: CustomPaint(painter: _PeintreTrait(c, pointille: pointille)),
    );

    return Material(
      color: theme.colorScheme.surface,
      shape: Border(right: BorderSide(color: theme.colorScheme.outlineVariant)),
      child: ListView(
        padding: const EdgeInsets.all(Espacements.m),
        children: <Widget>[
          _recherche(l10n, base),
          titre(l10n.grapheTypes),
          for (final TypeFiche t in types)
            ligne(
              key: ClesGraphe.type(t.code),
              coche: typeVisible(t.code),
              surTap: () => basculerType(t.code),
              pastille: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: ApparenceFiche.couleur(context, t),
                  shape: BoxShape.circle,
                ),
              ),
              libelle: ApparenceFiche.libelleTypePluriel(l10n, t),
              nombre: '${nombres[t.code]}',
            ),
          titre(l10n.grapheRelations),
          for (final String r in relations)
            ligne(
              key: ClesGraphe.relation(r),
              coche: relationVisible(r),
              surTap: () => basculerRelation(r),
              pastille: trait(
                couleurRelation(r, palette),
                pointille: estOpposition(r),
              ),
              libelle: libelleRelation(l10n, catalogue, r),
            ),
          ligne(
            key: ClesGraphe.liens,
            coche: _filtre.liens,
            surTap: () => setState(
              () => _filtre = _filtre.copyWith(liens: !_filtre.liens),
            ),
            pastille: trait(theme.colorScheme.outline),
            libelle: l10n.grapheLienSimple,
          ),
          titre(l10n.grapheAffichage),
          for (final (Key k, bool v, String t, ValueChanged<bool> f)
              in <(Key, bool, String, ValueChanged<bool>)>[
                if (avance)
                  (
                    ClesGraphe.halos,
                    _halos,
                    l10n.grapheRegrouper,
                    (bool v) => setState(() => _halos = v),
                  ),
                if (avance)
                  (
                    ClesGraphe.taille,
                    _tailleLiens,
                    l10n.grapheTailleLiens,
                    (bool v) => setState(() => _tailleLiens = v),
                  ),
                (
                  ClesGraphe.toiles,
                  ref.watch(toilesDansGrapheProvider),
                  l10n.grapheToiles,
                  (bool _) => unawaited(
                    ref.read(toilesDansGrapheProvider.notifier).basculer(),
                  ),
                ),
                (
                  ClesGraphe.orphelines,
                  _orphelines,
                  l10n.grapheOrphelines,
                  (bool v) => setState(() {
                    _orphelines = v;
                    _cameraManuelle = false;
                  }),
                ),
              ])
            ligne(
              key: k,
              coche: v,
              surTap: () => f(!v),
              pastille: const SizedBox.shrink(),
              libelle: t,
            ),
        ],
      ),
    );
  }

  /// Panneau de droite (grand écran) : la fiche sélectionnée, ses liens,
  /// et le chemin le plus court vers une autre fiche.
  Widget _panneauSelection(
    AppLocalizations l10n,
    ThemeData theme,
    NoeudGraphe n,
    RegistreTypes registre,
    List<Color> palette,
  ) {
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    final CatalogueCalendriers calendriers = ref.watch(
      catalogueCalendriersProvider,
    );
    final TypeFiche t = registre.typePourFiche(
      code: n.type,
      cheminRelatif: n.chemin,
    );
    final FicheDetaillee? detail = <FicheDetaillee>[
      for (final FicheDetaillee f
          in ref.watch(fichesDetailleesProvider).value ??
              const <FicheDetaillee>[])
        if (f.id == n.id) f,
    ].firstOrNull;
    final int i = _affiche.indiceDe(n.id)!;
    final List<(int, String?)> voisins =
        <(int, String?)>[
          for (final AreteGraphe a in _affiche.aretes)
            if (a.source == i)
              (a.cible, a.typeRelation)
            else if (a.cible == i)
              (
                a.source,
                a.typeRelation == null
                    ? null
                    : catalogue.inverseDe(a.typeRelation!),
              ),
        ]..sort(
          ((int, String?) a, (int, String?) b) =>
              (a.$2 == null ? 1 : 0).compareTo(b.$2 == null ? 1 : 0),
        );
    final List<int>? chemin = _chemin;
    return Material(
      key: ClesGraphe.carte,
      color: theme.colorScheme.surface,
      shape: Border(left: BorderSide(color: theme.colorScheme.outlineVariant)),
      child: ListView(
        padding: const EdgeInsets.all(Espacements.m),
        children: <Widget>[
          Row(
            children: <Widget>[
              Medaillon(
                couleur: couleurNoeud(context, t, n),
                texte: n.titre,
                taille: 44,
              ),
              const SizedBox(width: Espacements.s + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(n.titre, style: theme.textTheme.titleMedium),
                    Text(
                      '${libelleNoeud(l10n, t, n)} · '
                      '${l10n.grapheLiensNombre(_affiche.degres[i])}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: couleurNoeud(context, t, n),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() {
                  _selection = null;
                  _chemin = null;
                }),
              ),
            ],
          ),
          if (detail != null) ...<Widget>[
            const SizedBox(height: Espacements.s),
            for (final DefinitionChamp c in VueEnsemble.champsAffiches(
              detail,
              t,
              n: 3,
            ))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '${ApparenceFiche.libelleChamp(l10n, c)}  ',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      TextSpan(
                        text: texteChamp(
                          l10n,
                          calendriers,
                          c,
                          detail.champs[c.cle],
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
          const SizedBox(height: Espacements.m),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: () => _ouvrir(i),
                  child: Text(l10n.grapheOuvrirFiche),
                ),
              ),
              const SizedBox(width: Espacements.s),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _local = true;
                    _centre = n.id;
                    _cameraManuelle = false;
                  }),
                  child: Text(l10n.grapheLocal),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espacements.m),
          Text(
            l10n.grapheCheminVers,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Espacements.xs),
          _recherche(
            l10n,
            _affiche,
            surChoix: _cheminVers,
            indice: l10n.grapheCheminIndice,
            cle: ClesGraphe.chemin,
          ),
          if (_cheminIntrouvable)
            Padding(
              padding: const EdgeInsets.only(top: Espacements.xs),
              child: Text(
                l10n.grapheCheminAucun,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (chemin != null && chemin.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: Espacements.s),
              child: Wrap(
                key: ClesGraphe.cheminTrouve,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: <Widget>[
                  for (final (int k, int x) in chemin.indexed) ...<Widget>[
                    if (k > 0)
                      Icon(
                        Icons.arrow_forward,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(_affiche.noeuds[x].titre),
                      onPressed: () => setState(() => _selection = x),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: Espacements.m),
          Text(
            l10n.relationsTitre,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final (int v, String? r) in voisins.take(30))
            LigneRelation(
              code: r,
              libelle: r == null ? null : libelleRelation(l10n, catalogue, r),
              cible: _affiche.noeuds[v].titre,
              surTap: () => setState(() {
                _selection = v;
                _chemin = null;
              }),
            ),
        ],
      ),
    );
  }

  /// Curseur d'époque : seulement si au moins deux fiches sont datées.
  Widget? _curseurEpoque(AppLocalizations l10n, ThemeData theme) {
    // Mode Simple : pas de filtre par époque.
    if (!PorteeModeInterface.avance(context)) return null;
    final List<DateChronologie> dates =
        ref.watch(chronologieProvider).value ?? const <DateChronologie>[];
    if (dates.length < 2) return null;
    final double min = dates
        .map((DateChronologie d) => d.debut)
        .reduce(math.min)
        .toDouble();
    final double max = dates
        .map((DateChronologie d) => d.fin)
        .reduce(math.max)
        .toDouble();
    if (max <= min) return null;
    final RangeValues? e = _epoque;
    // L'époque peut venir d'une carte : bornée à celle des fiches.
    final RangeValues v = e == null
        ? RangeValues(min, max)
        : RangeValues(
            e.start.clamp(min, max),
            math.max(e.start, e.end).clamp(min, max),
          );
    final CatalogueCalendriers catalogue = ref.watch(
      catalogueCalendriersProvider,
    );
    final Calendrier cal =
        catalogue.calendrier(dates.first.calendrier) ??
        catalogue.calendriers.first;
    String annee(double abs) {
      final JourCalendrier j = cal.depuisJours(abs.round());
      return catalogue.formater(
        DateUnivers(calendrier: cal.code, ere: j.ere.code, annee: j.annee),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Card(
          key: ClesGraphe.epoque,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
            child: Row(
              children: <Widget>[
                Text(l10n.grapheEpoque, style: theme.textTheme.labelMedium),
                Expanded(
                  child: RangeSlider(
                    values: v,
                    min: min,
                    max: max,
                    onChanged: _choisirEpoque,
                  ),
                ),
                Text(
                  '${annee(v.start)} – ${annee(v.end)}',
                  style: theme.textTheme.labelSmall,
                ),
                if (_epoque != null)
                  IconButton(
                    tooltip: l10n.filtreRetirer,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => _choisirEpoque(null),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _ouvrirFiltres(
    AppLocalizations l10n,
    GrapheDonnees base,
    RegistreTypes registre,
  ) async {
    final CatalogueRelations catalogue = ref.read(catalogueRelationsProvider);
    final Set<String> typesPresents = <String>{
      for (final NoeudGraphe n in base.noeuds) n.type,
    };
    // Tags de premier et second niveau : assez pour filtrer sans noyer.
    final List<String> tags = <String>[
      for (final NoeudTag t in ref.read(arbreTagsProvider)) ...<String>[
        t.chemin,
        for (final NoeudTag e in t.enfants) e.chemin,
      ],
    ];
    final FiltreGraphe? nouveau = await showModalBottomSheet<FiltreGraphe>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) {
        FiltreGraphe f = _filtre;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter maj) {
            Set<String> basculer(Set<String> s, String v, bool oui) =>
                oui ? <String>{...s, v} : (<String>{...s}..remove(v));
            final ThemeData theme = Theme.of(context);
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(Espacements.m),
                children: <Widget>[
                  Text(
                    l10n.grapheFiltresTypes,
                    style: theme.textTheme.titleSmall,
                  ),
                  Wrap(
                    spacing: Espacements.s,
                    children: <Widget>[
                      for (final TypeFiche t in registre.types)
                        if (typesPresents.contains(t.code))
                          FilterChip(
                            label: Text(ApparenceFiche.libelleType(l10n, t)),
                            selected: f.types.contains(t.code),
                            onSelected: (bool oui) => maj(
                              () => f = f.copyWith(
                                types: basculer(f.types, t.code, oui),
                              ),
                            ),
                          ),
                    ],
                  ),
                  if (tags.isNotEmpty) ...<Widget>[
                    const SizedBox(height: Espacements.m),
                    Text(
                      l10n.grapheFiltresTags,
                      style: theme.textTheme.titleSmall,
                    ),
                    Wrap(
                      spacing: Espacements.s,
                      children: <Widget>[
                        for (final String t in tags)
                          FilterChip(
                            label: Text(t),
                            selected: f.tags.contains(t),
                            onSelected: (bool oui) => maj(
                              () => f = f.copyWith(
                                tags: basculer(f.tags, t, oui),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Espacements.m),
                  Text(
                    l10n.grapheFiltresRelations,
                    style: theme.textTheme.titleSmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.grapheLiens),
                    value: f.liens,
                    onChanged: (bool oui) =>
                        maj(() => f = f.copyWith(liens: oui)),
                  ),
                  Wrap(
                    spacing: Espacements.s,
                    children: <Widget>[
                      for (final String r in base.typesRelation)
                        FilterChip(
                          label: Text(libelleRelation(l10n, catalogue, r)),
                          selected: f.relations.contains(r),
                          onSelected: (bool oui) => maj(
                            () => f = f.copyWith(
                              relations: basculer(f.relations, r, oui),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: Espacements.m),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context).pop(const FiltreGraphe()),
                        child: Text(l10n.grapheReinitialiser),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(f),
                        child: Text(l10n.grapheFiltres),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (nouveau != null && mounted) {
      setState(() {
        _filtre = nouveau;
        _cameraManuelle = false;
      });
    }
  }

  Future<void> _ouvrirReglages(AppLocalizations l10n) async {
    final ReglagesGraphe actuels = ref.read(reglagesGrapheControleurProvider);
    double valeur = actuels.plafond.toDouble();
    final int? plafond = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => StatefulBuilder(
        builder: (BuildContext context, StateSetter maj) => AlertDialog(
          title: Text(l10n.grapheReglages),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(l10n.graphePlafond(valeur.round())),
              Slider(
                value: valeur,
                min: ReglagesGraphe.plafondMin.toDouble(),
                max: ReglagesGraphe.plafondMax.toDouble(),
                divisions: 99,
                label: '${valeur.round()}',
                onChanged: (double v) => maj(() => valeur = v),
              ),
              Consumer(
                builder: (BuildContext context, WidgetRef ref, _) =>
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.grapheToiles),
                      value: ref.watch(toilesDansGrapheProvider),
                      onChanged: (_) => unawaited(
                        ref.read(toilesDansGrapheProvider.notifier).basculer(),
                      ),
                    ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.ficheAnnuler),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(valeur.round()),
              child: Text(l10n.ficheEnregistrer),
            ),
          ],
        ),
      ),
    );
    if (plafond != null) {
      await ref
          .read(reglagesGrapheControleurProvider.notifier)
          .changerPlafond(plafond);
    }
  }
}

/// Légende : couleurs des types de fiches et styles des arêtes affichés.
class _Legende extends ConsumerWidget {
  const new({
    required this.graphe,
    required this.registre,
    required this.palette,
    super.key,
  });

  final GrapheDonnees graphe;
  final RegistreTypes registre;
  final List<Color> palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    final Set<String> types = <String>{
      for (final NoeudGraphe n in graphe.noeuds) n.type,
    };
    final bool liens = graphe.aretes.any(
      (AreteGraphe a) => a.genre == GenreArete.lien,
    );
    if (types.isEmpty) return const SizedBox.shrink();

    Widget ligne(Widget symbole, String texte) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(width: 24, child: Center(child: symbole)),
          const SizedBox(width: Espacements.xs),
          Text(texte, style: theme.textTheme.bodySmall),
        ],
      ),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260, maxHeight: 340),
      child: Card(
        child: ExpansionTile(
          dense: true,
          initiallyExpanded: MediaQuery.sizeOf(context).width >= 700,
          title: Text(l10n.grapheLegende),
          childrenPadding: const EdgeInsets.fromLTRB(
            Espacements.m,
            0,
            Espacements.m,
            Espacements.s,
          ),
          children: <Widget>[
            // Beaucoup de types de relation : la légende défile.
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 250),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final TypeFiche t in registre.types)
                      if (types.contains(t.code))
                        ligne(
                          Icon(
                            Icons.circle,
                            size: 12,
                            color: ApparenceFiche.couleur(context, t),
                          ),
                          ApparenceFiche.libelleType(l10n, t),
                        ),
                    if (liens)
                      ligne(
                        Container(height: 1, color: theme.colorScheme.outline),
                        l10n.grapheLiens,
                      ),
                    for (final String r in graphe.typesRelation)
                      ligne(
                        Container(
                          height: 2,
                          color: couleurRelation(r, palette),
                        ),
                        libelleRelation(l10n, catalogue, r),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Carte de la fiche sélectionnée : médaillon, titre, type et nombre de
/// liens ; « Centrer ici » et « Ouvrir ».
class _CarteNoeud extends StatelessWidget {
  const new({
    required this.noeud,
    required this.degre,
    required this.registre,
    required this.surOuvrir,
    required this.surCentrer,
    super.key,
  });

  final NoeudGraphe noeud;
  final int degre;
  final RegistreTypes registre;
  final VoidCallback surOuvrir;
  final VoidCallback surCentrer;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final TypeFiche t = registre.typePourFiche(
      code: noeud.type,
      cheminRelatif: noeud.chemin,
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Espacements.s + 2),
        child: Row(
          children: <Widget>[
            Medaillon(
              couleur: couleurNoeud(context, t, noeud),
              texte: noeud.titre,
              taille: 40,
            ),
            const SizedBox(width: Espacements.s + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    noeud.titre,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    '${libelleNoeud(l10n, t, noeud)} · '
                    '${l10n.grapheLiensNombre(degre)}',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.grapheCentrerIci,
              icon: const Icon(Icons.filter_center_focus),
              onPressed: surCentrer,
            ),
            FilledButton(onPressed: surOuvrir, child: Text(l10n.grapheOuvrir)),
          ],
        ),
      ),
    );
  }
}

/// Échantillon de trait de la légende (plein ou pointillé).
class _PeintreTrait extends CustomPainter {
  new(this.couleur, {this.pointille = false});

  final Color couleur;
  final bool pointille;

  @override
  void paint(Canvas canvas, Size taille) {
    final Paint p = Paint()
      ..color = couleur
      ..strokeWidth = 2;
    final double y = taille.height / 2;
    if (!pointille) {
      canvas.drawLine(Offset(0, y), Offset(taille.width, y), p);
      return;
    }
    for (double x = 0; x < taille.width; x += 6) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, taille.width), y),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_PeintreTrait old) =>
      old.couleur != couleur || old.pointille != pointille;
}

/// Couleur d'un nœud : celle de son type, ou l'accent pour une toile.
Color couleurNoeud(BuildContext context, TypeFiche t, NoeudGraphe n) =>
    n.type == GrapheRepository.typeToile
    ? Theme.of(context).colorScheme.primary
    : ApparenceFiche.couleur(context, t);

/// Libellé du type d'un nœud (« Toile » pour une toile).
String libelleNoeud(AppLocalizations l10n, TypeFiche t, NoeudGraphe n) =>
    n.type == GrapheRepository.typeToile
    ? l10n.grapheToile
    : ApparenceFiche.libelleType(l10n, t);
