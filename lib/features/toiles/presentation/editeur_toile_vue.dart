import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/presentation/peintre_toile.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesEditeurToile {
  static const Key canevas = Key('toile.canevas');
  static const Key miniCarte = Key('toile.miniCarte');
  static const Key zoom = Key('toile.zoom');
  static const Key annuler = Key('toile.annuler');
  static const Key retablir = Key('toile.retablir');
  static const Key ajouterTexte = Key('toile.ajouterTexte');
  static const Key aligner = Key('toile.aligner');
  static const Key grille = Key('toile.grille');
  static const Key toutVoir = Key('toile.toutVoir');
}

/// Ce que fait le geste « échelle » en cours (souris, doigt, pavé).
enum _Mode { aucun, camera, glissement, redimensionnement, lasso }

/// Éditeur de toile : tableau blanc infini.
///
/// - Souris : glisser une carte la déplace (avec la sélection) ; glisser
///   le fond trace un lasso ; bouton du milieu ou Espace + glisser :
///   déplacer la vue ; molette : déplacer ; Ctrl + molette : zoomer.
/// - Tactile : un doigt sur le fond déplace la vue ; pincer zoome ;
///   appui long : menu.
/// - Clavier : Suppr, Ctrl+Z / Ctrl+Y, Ctrl+C / V / D / A, flèches,
///   Ctrl+0 (tout voir), Ctrl+= / Ctrl+-, Échap.
class EditeurToileVue extends StatefulWidget {
  const new({required this.editeur, this.surOuvrirFichier, super.key});

  final EditeurToile editeur;

  /// Double-clic sur une carte de fichier (ouverture de la fiche).
  final ValueChanged<String>? surOuvrirFichier;

  @override
  State<EditeurToileVue> createState() => EditeurToileVueState();
}

class EditeurToileVueState extends State<EditeurToileVue> {
  final ValueNotifier<CameraToile> camera = ValueNotifier<CameraToile>(
    const CameraToile(),
  );
  final CacheRenduToile _cache = CacheRenduToile();
  final FocusNode _focus = FocusNode(debugLabel: 'toile');
  Size _taille = Size.zero;
  bool _cadree = false;

  _Mode _mode = _Mode.aucun;
  Offset _debutFocal = Offset.zero;

  /// Endroit EXACT de l'appui : le geste n'est reconnu qu'après un petit
  /// déplacement, qui ne doit être ni perdu ni fausser le clic.
  Offset _appui = Offset.zero;
  CameraToile _cameraDepart = const CameraToile();
  double _echelleDepart = 1;
  PointerDeviceKind _type = PointerDeviceKind.mouse;
  int _boutons = kPrimaryMouseButton;
  bool _espace = false;
  Offset? _doubleClic;

  EditeurToile get _e => widget.editeur;

  @override
  void initState() {
    super.initState();
    _e.addListener(_elaguer);
  }

  @override
  void didUpdateWidget(EditeurToileVue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editeur != widget.editeur) {
      oldWidget.editeur.removeListener(_elaguer);
      widget.editeur.addListener(_elaguer);
    }
  }

  @override
  void dispose() {
    _e.removeListener(_elaguer);
    camera.dispose();
    _cache
      ..vider()
      ..dispose();
    _focus.dispose();
    super.dispose();
  }

  void _elaguer() => _cache.elaguer(<String>{
    for (final ElementToile e in _e.toile.elements) e.id,
  });

  /// Toute la toile dans la vue.
  void toutVoir() {
    final Rect? b = GeometrieToile.bornes(_e.toile.elements);
    camera.value = b == null
        ? CameraToile(decalage: _taille.center(Offset.zero))
        : CameraToile.cadrer(b, _taille);
  }

  void _zoomer(double facteur, [Offset? autour]) => camera.value = camera.value
      .zoomer(facteur, autour ?? _taille.center(Offset.zero));

  Offset get _centreMonde =>
      camera.value.versMonde(_taille.center(Offset.zero));

  // --- Souris : molette ---------------------------------------------------

  void _signal(PointerSignalEvent ev) {
    switch (ev) {
      case PointerScrollEvent(
        :final Offset scrollDelta,
        :final Offset localPosition,
      ):
        final bool ctrl =
            HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed;
        if (ctrl) {
          _zoomer(math.exp(-scrollDelta.dy / 300), localPosition);
        } else {
          final bool maj = HardwareKeyboard.instance.isShiftPressed;
          camera.value = camera.value.deplacer(
            maj ? Offset(-scrollDelta.dy, 0) : -scrollDelta,
          );
        }
      case PointerScaleEvent(:final double scale, :final Offset localPosition):
        _zoomer(scale, localPosition);
      default:
        break;
    }
  }

  // --- Gestes -------------------------------------------------------------

  bool _surPoignee(Offset ecran) {
    final List<ElementToile> sel = _e.elementsSelectionnes;
    if (sel.length != 1) return false;
    final Offset coin = camera.value.versEcran(
      GeometrieToile.rect(sel.single).bottomRight,
    );
    return (coin - ecran).distance <= PeintreToile.poignee;
  }

  void _debutEchelle(ScaleStartDetails d) {
    _focus.requestFocus();
    // Un doigt ou la souris : on repart de l'appui ; deux doigts : du
    // point focal (milieu des doigts).
    _debutFocal = d.pointerCount >= 2 ? d.localFocalPoint : _appui;
    _cameraDepart = camera.value;
    _echelleDepart = camera.value.echelle;
    final Offset monde = camera.value.versMonde(_debutFocal);
    final bool tactile =
        _type == PointerDeviceKind.touch || _type == PointerDeviceKind.stylus;
    if (d.pointerCount >= 2 ||
        _boutons == kMiddleMouseButton ||
        _espace ||
        _type == PointerDeviceKind.trackpad) {
      _mode = _Mode.camera;
      return;
    }
    if (_surPoignee(_debutFocal)) {
      _mode = _Mode.redimensionnement;
      _e.commencerRedimensionnement(_e.selection.single);
      return;
    }
    final String? id = _e.elementSous(monde);
    if (id != null) {
      if (!_e.selection.contains(id)) {
        _e.selectionner(id, basculer: HardwareKeyboard.instance.isShiftPressed);
      }
      _mode = _Mode.glissement;
      _e.commencerGlissement();
      return;
    }
    if (tactile) {
      _mode = _Mode.camera;
      return;
    }
    _mode = _Mode.lasso;
    _e
      ..commencerLasso(monde)
      ..etendreLasso(camera.value.versMonde(d.localFocalPoint));
  }

  void _majEchelle(ScaleUpdateDetails d) {
    switch (_mode) {
      case _Mode.camera:
        // Depuis l'état de départ : déplacement total, puis zoom autour
        // du point focal.
        CameraToile c = _cameraDepart.deplacer(d.localFocalPoint - _debutFocal);
        if (d.scale != 1) {
          c = c.aEchelle(_echelleDepart * d.scale, d.localFocalPoint);
        }
        camera.value = c;
      case _Mode.glissement:
        _e.glisser((d.localFocalPoint - _debutFocal) / camera.value.echelle);
      case _Mode.redimensionnement:
        _e.redimensionner(camera.value.versMonde(d.localFocalPoint));
      case _Mode.lasso:
        _e.etendreLasso(camera.value.versMonde(d.localFocalPoint));
      case _Mode.aucun:
        break;
    }
  }

  void _finEchelle(ScaleEndDetails _) {
    switch (_mode) {
      case _Mode.glissement:
        _e.finirGlissement();
      case _Mode.redimensionnement:
        _e.finirRedimensionnement();
      case _Mode.lasso:
        _e.finirLasso(ajouter: HardwareKeyboard.instance.isShiftPressed);
      case _Mode.camera || _Mode.aucun:
        break;
    }
    _mode = _Mode.aucun;
  }

  void _tap(TapUpDetails d) {
    _focus.requestFocus();
    final String? id = _e.elementSous(camera.value.versMonde(d.localPosition));
    if (id == null) {
      _e.deselectionner();
    } else {
      _e.selectionner(id, basculer: HardwareKeyboard.instance.isShiftPressed);
    }
  }

  void _double() {
    final Offset? p = _doubleClic;
    if (p == null) return;
    final Offset monde = camera.value.versMonde(p);
    final String? id = _e.elementSous(monde);
    final ElementToile? el = id == null ? null : _e.element(id);
    switch (el) {
      case null:
        _e.ajouterTexte(monde);
      case ElementFichier(:final String fichier):
        widget.surOuvrirFichier?.call(fichier);
      default:
        break;
    }
  }

  Future<void> _menu(Offset ecran) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Offset monde = camera.value.versMonde(ecran);
    final String? id = _e.elementSous(monde);
    if (id != null && !_e.selection.contains(id)) _e.selectionner(id);
    final bool sel = _e.selection.isNotEmpty;
    final RenderBox boite = context.findRenderObject()! as RenderBox;
    final Offset global = boite.localToGlobal(ecran);
    final VoidCallback? action = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(
        global.dx,
        global.dy,
        global.dx,
        global.dy,
      ),
      items: <PopupMenuEntry<VoidCallback>>[
        if (!sel)
          PopupMenuItem<VoidCallback>(
            value: () => _e.ajouterTexte(monde),
            child: Text(l10n.toileAjouterTexte),
          ),
        PopupMenuItem<VoidCallback>(
          value: () => unawaited(_coller(monde)),
          child: Text(l10n.toileColler),
        ),
        if (sel) ...<PopupMenuEntry<VoidCallback>>[
          PopupMenuItem<VoidCallback>(
            value: () => unawaited(_copier()),
            child: Text(l10n.toileCopier),
          ),
          PopupMenuItem<VoidCallback>(
            value: _e.dupliquer,
            child: Text(l10n.toileDupliquer),
          ),
          PopupMenuItem<VoidCallback>(
            value: _e.supprimerSelection,
            child: Text(l10n.toileSupprimerSelection),
          ),
        ],
        PopupMenuItem<VoidCallback>(
          value: _e.toutSelectionner,
          child: Text(l10n.toileToutSelectionner),
        ),
      ],
    );
    action?.call();
  }

  Future<void> _copier() async {
    final String? t = _e.copier();
    if (t != null) await Clipboard.setData(ClipboardData(text: t));
  }

  Future<void> _coller([Offset? monde]) async {
    final ClipboardData? d = await Clipboard.getData(Clipboard.kTextPlain);
    final String? t = d?.text;
    if (t != null) _e.coller(t, monde ?? _centreMonde);
  }

  KeyEventResult _touche(FocusNode _, KeyEvent ev) {
    if (ev.logicalKey == LogicalKeyboardKey.space) {
      _espace = ev is! KeyUpEvent;
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Map<ShortcutActivator, VoidCallback> get _raccourcis {
    final double pas = _e.grille ? GeometrieToile.pasGrille : 10;
    Map<ShortcutActivator, VoidCallback> deux(
      LogicalKeyboardKey k,
      VoidCallback f, {
      bool maj = false,
    }) => <ShortcutActivator, VoidCallback>{
      SingleActivator(k, control: true, shift: maj): f,
      SingleActivator(k, meta: true, shift: maj): f,
    };
    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.delete): _e.supprimerSelection,
      const SingleActivator(LogicalKeyboardKey.backspace):
          _e.supprimerSelection,
      const SingleActivator(LogicalKeyboardKey.escape): _e.deselectionner,
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
          _e.decaler(Offset(-pas, 0)),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
          _e.decaler(Offset(pas, 0)),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          _e.decaler(Offset(0, -pas)),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          _e.decaler(Offset(0, pas)),
      ...deux(LogicalKeyboardKey.keyZ, _e.annuler),
      ...deux(LogicalKeyboardKey.keyZ, _e.retablir, maj: true),
      ...deux(LogicalKeyboardKey.keyY, _e.retablir),
      ...deux(LogicalKeyboardKey.keyC, () => unawaited(_copier())),
      ...deux(LogicalKeyboardKey.keyX, () {
        unawaited(_copier());
        _e.supprimerSelection();
      }),
      ...deux(LogicalKeyboardKey.keyV, () => unawaited(_coller())),
      ...deux(LogicalKeyboardKey.keyD, _e.dupliquer),
      ...deux(LogicalKeyboardKey.keyA, _e.toutSelectionner),
      ...deux(LogicalKeyboardKey.digit0, toutVoir),
      ...deux(LogicalKeyboardKey.equal, () => _zoomer(1.25)),
      ...deux(LogicalKeyboardKey.minus, () => _zoomer(0.8)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    final ThemeData theme = Theme.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        _taille = c.biggest;
        if (!_cadree && !_taille.isEmpty) {
          _cadree = true;
          final Rect? b = GeometrieToile.bornes(_e.toile.elements);
          camera.value = b == null
              ? CameraToile(decalage: _taille.center(Offset.zero))
              : CameraToile.cadrer(b, _taille);
        }
        return CallbackShortcuts(
          bindings: _raccourcis,
          child: Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: _touche,
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: Listener(
                    onPointerDown: (PointerDownEvent ev) {
                      _type = ev.kind;
                      _boutons = ev.buttons;
                      _appui = ev.localPosition;
                    },
                    onPointerPanZoomStart: (_) =>
                        _type = PointerDeviceKind.trackpad,
                    onPointerSignal: _signal,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: _tap,
                      onDoubleTapDown: (TapDownDetails d) =>
                          _doubleClic = d.localPosition,
                      onDoubleTap: _double,
                      onLongPressStart: (LongPressStartDetails d) =>
                          unawaited(_menu(d.localPosition)),
                      onSecondaryTapUp: (TapUpDetails d) =>
                          unawaited(_menu(d.localPosition)),
                      onScaleStart: _debutEchelle,
                      onScaleUpdate: _majEchelle,
                      onScaleEnd: _finEchelle,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: ClesEditeurToile.canevas,
                          size: Size.infinite,
                          painter: PeintreToile(
                            editeur: _e,
                            camera: camera,
                            style: style,
                            textes: theme.textTheme,
                            cache: _cache,
                            repaint: Listenable.merge(<Listenable>[
                              _e,
                              camera,
                              _cache,
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: Espacements.s,
                  top: Espacements.s,
                  right: Espacements.s,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: _BarreOutils(
                        editeur: _e,
                        camera: camera,
                        surZoom: _zoomer,
                        surToutVoir: toutVoir,
                        surCentreMonde: () => _centreMonde,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: Espacements.s,
                  bottom: Espacements.s,
                  child: _MiniCarte(
                    editeur: _e,
                    camera: camera,
                    ecran: _taille,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BarreOutils extends StatelessWidget {
  const new({
    required this.editeur,
    required this.camera,
    required this.surZoom,
    required this.surToutVoir,
    required this.surCentreMonde,
  });

  final EditeurToile editeur;
  final ValueNotifier<CameraToile> camera;
  final void Function(double facteur) surZoom;
  final VoidCallback surToutVoir;
  final Offset Function() surCentreMonde;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Espacements.xs),
        child: ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[editeur, camera]),
          builder: (BuildContext context, Widget? _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                key: ClesEditeurToile.annuler,
                tooltip: l10n.toileAnnuler,
                icon: const Icon(Icons.undo),
                onPressed: editeur.historique.peutAnnuler
                    ? editeur.annuler
                    : null,
              ),
              IconButton(
                key: ClesEditeurToile.retablir,
                tooltip: l10n.toileRetablir,
                icon: const Icon(Icons.redo),
                onPressed: editeur.historique.peutRetablir
                    ? editeur.retablir
                    : null,
              ),
              const SizedBox(height: 24, child: VerticalDivider()),
              IconButton(
                key: ClesEditeurToile.ajouterTexte,
                tooltip: l10n.toileAjouterTexte,
                icon: const Icon(Icons.note_add_outlined),
                onPressed: () => editeur.ajouterTexte(surCentreMonde()),
              ),
              PopupMenuButton<Alignement>(
                key: ClesEditeurToile.aligner,
                tooltip: l10n.toileAligner,
                enabled: editeur.selection.length >= 2,
                icon: const Icon(Icons.align_horizontal_left),
                onSelected: editeur.aligner,
                itemBuilder: (BuildContext _) => <PopupMenuEntry<Alignement>>[
                  for (final (Alignement a, String l, IconData i)
                      in <(Alignement, String, IconData)>[
                        (
                          Alignement.gauche,
                          l10n.toileAlignerGauche,
                          Icons.align_horizontal_left,
                        ),
                        (
                          Alignement.centreHorizontal,
                          l10n.toileAlignerCentreH,
                          Icons.align_horizontal_center,
                        ),
                        (
                          Alignement.droite,
                          l10n.toileAlignerDroite,
                          Icons.align_horizontal_right,
                        ),
                        (
                          Alignement.haut,
                          l10n.toileAlignerHaut,
                          Icons.align_vertical_top,
                        ),
                        (
                          Alignement.milieu,
                          l10n.toileAlignerMilieu,
                          Icons.align_vertical_center,
                        ),
                        (
                          Alignement.bas,
                          l10n.toileAlignerBas,
                          Icons.align_vertical_bottom,
                        ),
                      ])
                    PopupMenuItem<Alignement>(
                      value: a,
                      child: Row(
                        children: <Widget>[
                          Icon(i, size: 18),
                          const SizedBox(width: Espacements.s),
                          Flexible(
                            child: Text(l, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              IconButton(
                key: ClesEditeurToile.grille,
                tooltip: l10n.toileGrille,
                isSelected: editeur.grille,
                icon: const Icon(Icons.grid_4x4),
                onPressed: () => editeur.grille = !editeur.grille,
              ),
              const SizedBox(height: 24, child: VerticalDivider()),
              IconButton(
                tooltip: l10n.toileZoomMoins,
                icon: const Icon(Icons.zoom_out),
                onPressed: () => surZoom(0.8),
              ),
              TextButton(
                key: ClesEditeurToile.zoom,
                onPressed: () => surZoom(1 / camera.value.echelle),
                child: Tooltip(
                  message: l10n.toileZoom100,
                  child: Text(
                    l10n.toileZoom((camera.value.echelle * 100).round()),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.toileZoomPlus,
                icon: const Icon(Icons.zoom_in),
                onPressed: () => surZoom(1.25),
              ),
              IconButton(
                key: ClesEditeurToile.toutVoir,
                tooltip: l10n.toileToutVoir,
                icon: const Icon(Icons.fit_screen_outlined),
                onPressed: surToutVoir,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniCarte extends StatelessWidget {
  const new({required this.editeur, required this.camera, required this.ecran});

  final EditeurToile editeur;
  final ValueNotifier<CameraToile> camera;
  final Size ecran;

  static const Size taille = Size(200, 140);

  void _aller(Offset local, PeintreMiniCarte peintre) {
    final (Rect b, double e) = peintre.cadre(taille);
    final Offset monde = b.topLeft + local / e;
    camera.value = camera.value.centrerSur(monde, ecran);
  }

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    final PeintreMiniCarte peintre = PeintreMiniCarte(
      editeur: editeur,
      camera: camera,
      ecran: ecran,
      palette: style.palette,
      repaint: Listenable.merge(<Listenable>[editeur, camera]),
    );
    return Semantics(
      label: AppLocalizations.of(context).toileMiniCarte,
      child: Card(
        key: ClesEditeurToile.miniCarte,
        clipBehavior: Clip.antiAlias,
        child: GestureDetector(
          onTapDown: (TapDownDetails d) => _aller(d.localPosition, peintre),
          onPanUpdate: (DragUpdateDetails d) =>
              _aller(d.localPosition, peintre),
          child: SizedBox.fromSize(
            size: taille,
            child: CustomPaint(painter: peintre),
          ),
        ),
      ),
    );
  }
}
