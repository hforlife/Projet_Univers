import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/export/application/export_visuel.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/disposition.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/presentation/generation_dialogue.dart';
import 'package:projet_univers/features/toiles/presentation/peintre_toile.dart';
import 'package:projet_univers/features/toiles/presentation/ressources_toile.dart';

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
  static const Key ajouterFiche = Key('toile.ajouterFiche');
  static const Key ajouterImage = Key('toile.ajouterImage');
  static const Key grouper = Key('toile.grouper');
  static const Key couleur = Key('toile.couleur');
  static const Key edition = Key('toile.edition');
  static const Key disposer = Key('toile.disposer');
  static const Key rafraichir = Key('toile.rafraichir');
}

/// Ce que fait le geste « échelle » en cours (souris, doigt, pavé).
enum _Mode { aucun, camera, glissement, redimensionnement, lasso, connexion }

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
  const new({
    required this.editeur,
    this.ressources,
    this.surOuvrirFichier,
    this.surNouvelleFleche,
    this.demanderSuppressionFleche,
    this.surAjouterFiche,
    this.surAjouterImage,
    this.surRafraichir,
    super.key,
  });

  final EditeurToile editeur;

  /// Aperçus des fiches et images des cartes.
  final RessourcesToile? ressources;

  /// Double-clic sur une carte de fichier (ouverture de la fiche).
  final ValueChanged<String>? surOuvrirFichier;

  /// Flèche tracée (ou « Relation… ») entre deux cartes : proposer une
  /// relation typée.
  final Future<void> Function(ConnexionToile c)? surNouvelleFleche;

  /// Avant de supprimer une flèche : `false` annule la suppression.
  final Future<bool> Function(ConnexionToile c)? demanderSuppressionFleche;

  /// Bouton « Ajouter une fiche ».
  final VoidCallback? surAjouterFiche;

  /// Bouton « Ajouter une image » (centre de la vue, dans le monde).
  final Future<void> Function(Offset centre)? surAjouterImage;

  /// Bouton « Rafraîchir depuis les fiches » (toiles générées).
  final VoidCallback? surRafraichir;

  @override
  State<EditeurToileVue> createState() => EditeurToileVueState();
}

class EditeurToileVueState extends State<EditeurToileVue> {
  /// Partie du plan à exporter : la vue à l'écran, ou toute la toile.
  Rect zoneExport(ZoneExport zone) {
    final Rect vue = camera.value.visible(_taille);
    if (zone == ZoneExport.visible) return vue;
    return GeometrieToile.bornes(widget.editeur.toile.elements)?.inflate(60) ??
        vue;
  }

  /// Rendu PNG de [zone] (le plan, à l'échelle 1, borné à
  /// [ExportVisuel.coteMax]).
  Future<Uint8List> png(Rect zone) {
    final double e = math.min(
      1,
      ExportVisuel.coteMax / math.max(zone.width, zone.height),
    );
    final Size taille = Size(zone.width * e, zone.height * e);
    final ValueNotifier<CameraToile> cam = ValueNotifier<CameraToile>(
      CameraToile(echelle: e, decalage: -zone.topLeft * e),
    );
    final CacheRenduToile cache = CacheRenduToile();
    final PeintreToile peintre = PeintreToile(
      editeur: widget.editeur,
      camera: cam,
      style: StyleUnivers.de(context),
      textes: Theme.of(context).textTheme,
      cache: cache,
      ressources: widget.ressources,
      repaint: cam,
    );
    // Le cache met en page quelques textes par image : on « dessine » à
    // blanc jusqu'à ce que tous soient prêts.
    for (int i = 0; i < 400; i++) {
      final ui.PictureRecorder r = ui.PictureRecorder();
      peintre.paint(Canvas(r), taille);
      r.endRecording().dispose();
      if (!cache.enRetard) break;
    }
    return ExportVisuel.png(
      taille: taille,
      densite: e < 1 ? 1 : 2,
      dessiner: peintre.paint,
    ).whenComplete(() {
      cam.dispose();
      cache.dispose();
    });
  }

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

  /// Carte texte en cours d'édition sur place, et son champ.
  String? _edition;
  final TextEditingController _texteEdition = TextEditingController();
  final FocusNode _focusEdition = FocusNode(debugLabel: 'toile.edition');

  EditeurToile get _e => widget.editeur;

  /// Point du monde sous la position [global] (glisser-déposer).
  Offset versMondeGlobal(Offset global) {
    final RenderBox boite = context.findRenderObject()! as RenderBox;
    return camera.value.versMonde(boite.globalToLocal(global));
  }

  Offset get centreMonde => _centreMonde;

  @override
  void initState() {
    super.initState();
    _e
      ..addListener(_elaguer)
      ..addListener(_planifierHauteurs);
    widget.ressources?.addListener(_planifierHauteurs);
    _planifierHauteurs();
  }

  @override
  void didUpdateWidget(EditeurToileVue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editeur != widget.editeur) {
      oldWidget.editeur
        ..removeListener(_elaguer)
        ..removeListener(_planifierHauteurs);
      widget.editeur
        ..addListener(_elaguer)
        ..addListener(_planifierHauteurs);
    }
    if (oldWidget.ressources != widget.ressources) {
      oldWidget.ressources?.removeListener(_planifierHauteurs);
      widget.ressources?.addListener(_planifierHauteurs);
    }
    _planifierHauteurs();
  }

  // --- Hauteur automatique des cartes de fiche ----------------------------

  /// Hauteurs déjà calculées, par aperçu de fiche et largeur de carte.
  final Map<String, int> _hauteurs = <String, int>{};
  bool _hauteursPlanifiees = false;

  /// Après l'image en cours (jamais pendant un dessin ni un build).
  void _planifierHauteurs() {
    if (_hauteursPlanifiees) return;
    _hauteursPlanifiees = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _hauteursPlanifiees = false;
      if (mounted) _ajusterHauteurs();
    });
  }

  void _ajusterHauteurs() {
    final RessourcesToile? r = widget.ressources;
    if (r == null) return;
    final StyleUnivers style = StyleUnivers.de(context);
    final TextTheme textes = Theme.of(context).textTheme;
    if (_hauteurs.length > 4096) _hauteurs.clear();
    _e.ajusterHauteursFiches((ElementFichier e) {
      final ApercuCarteFiche? a = r.fiche(e.fichier);
      if (a == null) return null;
      return _hauteurs.putIfAbsent(
        '${a.cle}|${e.largeur}',
        () => PeintreToile.hauteurCarteFiche(
          a,
          largeur: e.largeur.toDouble(),
          style: style,
          textes: textes,
        ),
      );
    });
  }

  @override
  void dispose() {
    _e
      ..removeListener(_elaguer)
      ..removeListener(_planifierHauteurs);
    widget.ressources?.removeListener(_planifierHauteurs);
    camera.dispose();
    _cache
      ..vider()
      ..dispose();
    _focus.dispose();
    _texteEdition.dispose();
    _focusEdition.dispose();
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

  /// Poignée de flèche sous [ecran] : (élément, côté), ou `null`.
  (String, CoteToile)? _poigneeFleche(Offset ecran) {
    final List<ElementToile> sel = _e.elementsSelectionnes;
    if (sel.length != 1 || sel.single is ElementGroupe) return null;
    final Map<CoteToile, Offset> p = PeintreToile.poigneesFleche(
      GeometrieToile.rect(sel.single),
      camera.value.echelle,
    );
    for (final MapEntry<CoteToile, Offset> e in p.entries) {
      if ((camera.value.versEcran(e.value) - ecran).distance <= 12) {
        return (sel.single.id, e.key);
      }
    }
    return null;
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
    final (String, CoteToile)? poignee = d.pointerCount < 2
        ? _poigneeFleche(_debutFocal)
        : null;
    if (poignee case (final String id, final CoteToile cote)) {
      _mode = _Mode.connexion;
      _e.commencerConnexion(id, cote, monde);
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
      case _Mode.connexion:
        _e.etendreConnexion(camera.value.versMonde(d.localFocalPoint));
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
      case _Mode.connexion:
        final ConnexionToile? c = _e.finirConnexion();
        if (c != null) unawaited(widget.surNouvelleFleche?.call(c));
      case _Mode.camera || _Mode.aucun:
        break;
    }
    _mode = _Mode.aucun;
  }

  /// Flèche sous [ecran] (tolérance de 8 pixels).
  String? _flecheSous(Offset ecran) =>
      _e.connexionSous(camera.value.versMonde(ecran), 8 / camera.value.echelle);

  void _tap(TapUpDetails d) {
    _focus.requestFocus();
    final Offset monde = camera.value.versMonde(d.localPosition);
    final String? id = _e.elementSous(monde);
    final String? fleche = _flecheSous(d.localPosition);
    // Une flèche passe au-dessus d'un groupe, pas d'une carte.
    if (fleche != null && (id == null || _e.element(id) is ElementGroupe)) {
      _e.selectionnerConnexion(fleche);
    } else if (id == null) {
      _e.deselectionner();
    } else {
      _e.selectionner(id, basculer: HardwareKeyboard.instance.isShiftPressed);
    }
  }

  // --- Édition sur place --------------------------------------------------

  void _editer(String id) {
    final ElementToile? e = _e.element(id);
    if (e is! ElementTexte) return;
    _e.selectionner(id);
    setState(() {
      _edition = id;
      _texteEdition.text = e.texte;
    });
    _focusEdition.requestFocus();
  }

  void _terminerEdition() {
    final String? id = _edition;
    if (id == null) return;
    _e.modifierTexte(id, _texteEdition.text);
    setState(() => _edition = null);
    _focus.requestFocus();
  }

  Future<void> _renommerGroupe(ElementGroupe g) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? nom = await _demanderTexte(
      l10n.toileRenommerGroupe,
      l10n.toileNomGroupe,
      g.libelle ?? '',
    );
    if (nom != null) _e.renommerGroupe(g.id, nom);
  }

  Future<void> _libellerFleche(ConnexionToile c) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? l = await _demanderTexte(
      l10n.toileLibelleFleche,
      l10n.toileLibelleFlecheChamp,
      c.libelle ?? '',
    );
    if (l == null) return;
    _e.modifierConnexion(
      c.id,
      (ConnexionToile x) => l.trim().isEmpty
          ? x.avec(effacer: <String>{ClesCanvas.libelle})
          : x.avec(libelle: l.trim()),
    );
  }

  /// Texte libre (vide permis) ; `null` si annulé.
  Future<String?> _demanderTexte(String titre, String libelle, String initial) {
    final TextEditingController c = TextEditingController(text: initial);
    final MaterialLocalizations m = MaterialLocalizations.of(context);
    return showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(titre),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: libelle),
          onSubmitted: (String v) => Navigator.of(context).pop(v),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(m.cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(c.text),
            child: Text(m.okButtonLabel),
          ),
        ],
      ),
    ).whenComplete(c.dispose);
  }

  /// Couleur choisie : `(true, couleur ou null pour « par défaut »)`, ou
  /// `(false, null)` si annulé.
  Future<(bool, CouleurToile?)> _choisirCouleur() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<String> noms = <String>[
      l10n.toileCouleurRouge,
      l10n.toileCouleurOrange,
      l10n.toileCouleurJaune,
      l10n.toileCouleurVert,
      l10n.toileCouleurCyan,
      l10n.toileCouleurViolet,
    ];
    final String? choix = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text(l10n.toileCouleur),
        children: <Widget>[
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(''),
            child: Row(
              children: <Widget>[
                const Icon(Icons.format_color_reset_outlined),
                const SizedBox(width: Espacements.m),
                Text(l10n.toileCouleurAucune),
              ],
            ),
          ),
          for (int i = 0; i < 6; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop('${i + 1}'),
              child: Row(
                children: <Widget>[
                  Icon(Icons.circle, color: CouleursToile.prefinies[i]),
                  const SizedBox(width: Espacements.m),
                  Text(noms[i]),
                ],
              ),
            ),
        ],
      ),
    );
    if (choix == null) return (false, null);
    return (true, choix.isEmpty ? null : CouleurToile(choix));
  }

  Future<void> _colorer() async {
    final (bool ok, CouleurToile? c) = await _choisirCouleur();
    if (ok) _e.colorer(c);
  }

  /// Supprime la sélection ; une flèche-relation demande d'abord quoi
  /// faire de la relation.
  Future<void> _supprimer() async {
    final ConnexionToile? c = _e.connexion;
    if (c != null) {
      final bool continuer =
          await widget.demanderSuppressionFleche?.call(c) ?? true;
      if (!continuer) return;
    }
    _e.supprimerSelection();
  }

  void _double() {
    final Offset? p = _doubleClic;
    if (p == null) return;
    final Offset monde = camera.value.versMonde(p);
    final String? id = _e.elementSous(monde);
    final ElementToile? el = id == null ? null : _e.element(id);
    if (el == null || el is ElementGroupe) {
      final String? fleche = _flecheSous(p);
      if (fleche != null) {
        final ConnexionToile? c = _e.connexion?.id == fleche
            ? _e.connexion
            : (_e..selectionnerConnexion(fleche)).connexion;
        if (c != null) unawaited(_libellerFleche(c));
        return;
      }
    }
    switch (el) {
      case null:
        _editer(_e.ajouterTexte(monde));
      case ElementTexte(:final String id):
        _editer(id);
      case ElementGroupe():
        unawaited(_renommerGroupe(el));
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
    final String? fleche = _flecheSous(ecran);
    if (fleche != null && (id == null || _e.element(id) is ElementGroupe)) {
      _e.selectionnerConnexion(fleche);
    } else if (id != null && !_e.selection.contains(id)) {
      _e.selectionner(id);
    }
    final RenderBox boite = context.findRenderObject()! as RenderBox;
    final Offset global = boite.localToGlobal(ecran);
    final List<PopupMenuEntry<VoidCallback>> items = _e.connexion == null
        ? _menuElements(l10n, monde)
        : _menuFleche(l10n, _e.connexion!);
    final VoidCallback? action = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(
        global.dx,
        global.dy,
        global.dx,
        global.dy,
      ),
      items: items,
    );
    action?.call();
  }

  List<PopupMenuEntry<VoidCallback>> _menuElements(
    AppLocalizations l10n,
    Offset monde,
  ) {
    final List<ElementToile> sel = _e.elementsSelectionnes;
    final ElementToile? seul = sel.length == 1 ? sel.single : null;
    PopupMenuItem<VoidCallback> item(String t, VoidCallback a) =>
        PopupMenuItem<VoidCallback>(value: a, child: Text(t));
    return <PopupMenuEntry<VoidCallback>>[
      if (sel.isEmpty)
        item(l10n.toileAjouterTexte, () => _e.ajouterTexte(monde)),
      item(l10n.toileColler, () => unawaited(_coller(monde))),
      if (seul case ElementTexte(:final String id))
        item(l10n.toileModifierTexte, () => _editer(id)),
      if (seul case final ElementGroupe g)
        item(l10n.toileRenommerGroupe, () => unawaited(_renommerGroupe(g))),
      if (seul case ElementFichier(:final String fichier)
          when widget.surOuvrirFichier != null)
        item(l10n.toileOuvrirFiche, () => widget.surOuvrirFichier!(fichier)),
      if (sel.isNotEmpty) ...<PopupMenuEntry<VoidCallback>>[
        item(l10n.toileCouleur, () => unawaited(_colorer())),
        item(l10n.toileGrouper, () => _e.creerGroupe('', monde)),
        item(l10n.toileCopier, () => unawaited(_copier())),
        item(l10n.toileDupliquer, _e.dupliquer),
        item(l10n.toileSupprimerSelection, () => unawaited(_supprimer())),
      ],
      item(l10n.toileToutSelectionner, _e.toutSelectionner),
    ];
  }

  List<PopupMenuEntry<VoidCallback>> _menuFleche(
    AppLocalizations l10n,
    ConnexionToile c,
  ) {
    PopupMenuItem<VoidCallback> item(String t, VoidCallback a) =>
        PopupMenuItem<VoidCallback>(value: a, child: Text(t));
    void sens(ExtremiteToile de, ExtremiteToile vers) => _e.modifierConnexion(
      c.id,
      (ConnexionToile x) => x.avec(extremiteDe: de, extremiteVers: vers),
    );
    final bool entreFiches =
        _e.element(c.de) is ElementFichier &&
        _e.element(c.vers) is ElementFichier;
    return <PopupMenuEntry<VoidCallback>>[
      item(l10n.toileLibelleFleche, () => unawaited(_libellerFleche(c))),
      if (entreFiches && widget.surNouvelleFleche != null)
        item(
          l10n.toileRelationAction,
          () => unawaited(widget.surNouvelleFleche!(c)),
        ),
      item(l10n.toileCouleur, () => unawaited(_colorer())),
      item(
        l10n.toileSensVers,
        () => sens(ExtremiteToile.aucune, ExtremiteToile.fleche),
      ),
      item(
        l10n.toileSensDe,
        () => sens(ExtremiteToile.fleche, ExtremiteToile.aucune),
      ),
      item(
        l10n.toileSensDeux,
        () => sens(ExtremiteToile.fleche, ExtremiteToile.fleche),
      ),
      item(
        l10n.toileSensAucun,
        () => sens(ExtremiteToile.aucune, ExtremiteToile.aucune),
      ),
      if (c.trace == TraceFleche.droit)
        item(
          l10n.toileTraceCourbe,
          () => _e.modifierConnexion(
            c.id,
            (ConnexionToile x) => x.avec(effacer: <String>{ClesCanvas.trace}),
          ),
        )
      else
        item(
          l10n.toileTraceDroit,
          () => _e.modifierConnexion(
            c.id,
            (ConnexionToile x) => x.avec(trace: TraceFleche.droit),
          ),
        ),
      item(l10n.toileSupprimerSelection, () => unawaited(_supprimer())),
    ];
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
      const SingleActivator(LogicalKeyboardKey.delete): () =>
          unawaited(_supprimer()),
      const SingleActivator(LogicalKeyboardKey.backspace): () =>
          unawaited(_supprimer()),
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
        unawaited(_supprimer());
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
        final Widget canevas = CallbackShortcuts(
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
                            ressources: widget.ressources,
                            repaint: Listenable.merge(<Listenable>[
                              _e,
                              camera,
                              _cache,
                              ?widget.ressources,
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
                        surAjouterFiche: widget.surAjouterFiche,
                        surAjouterImage: widget.surAjouterImage == null
                            ? null
                            : () => unawaited(
                                widget.surAjouterImage!(_centreMonde),
                              ),
                        surColorer: () => unawaited(_colorer()),
                        surRafraichir: widget.surRafraichir,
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
        // L'édition sur place est HORS des raccourcis de la toile : Suppr
        // ou Retour arrière y effacent du texte, pas la carte.
        return Stack(
          children: <Widget>[
            Positioned.fill(child: canevas),
            if (_edition case final String id) _champEdition(id, theme),
          ],
        );
      },
    );
  }

  /// Champ de saisie posé exactement sur la carte texte éditée.
  Widget _champEdition(String id, ThemeData theme) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[camera, _e]),
    builder: (BuildContext context, Widget? _) {
      final ElementToile? e = _e.element(id);
      if (e == null) return const SizedBox.shrink();
      final Rect r = camera.value.rectVersEcran(GeometrieToile.rect(e));
      final double taille = (17 * camera.value.echelle).clamp(12, 40);
      return Positioned.fromRect(
        rect: r,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): _terminerEdition,
            const SingleActivator(LogicalKeyboardKey.enter, control: true):
                _terminerEdition,
          },
          child: Material(
            color: theme.colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12 * camera.value.echelle),
              side: BorderSide(color: theme.colorScheme.primary, width: 2),
            ),
            child: TapRegion(
              onTapOutside: (_) => _terminerEdition(),
              child: TextField(
                key: ClesEditeurToile.edition,
                controller: _texteEdition,
                focusNode: _focusEdition,
                expands: true,
                maxLines: null,
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: taille),
                decoration: InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.all(16 * camera.value.echelle),
                  hintText: AppLocalizations.of(context).toileEditionAide,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _BarreOutils extends StatelessWidget {
  const new({
    required this.editeur,
    required this.camera,
    required this.surZoom,
    required this.surToutVoir,
    required this.surCentreMonde,
    required this.surColorer,
    this.surAjouterFiche,
    this.surAjouterImage,
    this.surRafraichir,
  });

  final VoidCallback? surRafraichir;
  final EditeurToile editeur;
  final ValueNotifier<CameraToile> camera;
  final void Function(double facteur) surZoom;
  final VoidCallback surToutVoir;
  final Offset Function() surCentreMonde;
  final VoidCallback surColorer;
  final VoidCallback? surAjouterFiche;
  final VoidCallback? surAjouterImage;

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
              if (surAjouterFiche != null)
                IconButton(
                  key: ClesEditeurToile.ajouterFiche,
                  tooltip: l10n.toileAjouterFiche,
                  icon: const Icon(Icons.person_add_alt_outlined),
                  onPressed: surAjouterFiche,
                ),
              if (surAjouterImage != null)
                IconButton(
                  key: ClesEditeurToile.ajouterImage,
                  tooltip: l10n.toileAjouterImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  onPressed: surAjouterImage,
                ),
              IconButton(
                key: ClesEditeurToile.grouper,
                tooltip: l10n.toileGrouper,
                icon: const Icon(Icons.crop_free),
                onPressed: () => editeur.creerGroupe('', surCentreMonde()),
              ),
              IconButton(
                key: ClesEditeurToile.couleur,
                tooltip: l10n.toileCouleur,
                icon: const Icon(Icons.palette_outlined),
                onPressed:
                    editeur.selection.isEmpty &&
                        editeur.connexionSelectionnee == null
                    ? null
                    : surColorer,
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
              PopupMenuButton<TypeDisposition>(
                key: ClesEditeurToile.disposer,
                tooltip: l10n.toileDisposer,
                icon: const Icon(Icons.account_tree_outlined),
                onSelected: editeur.disposer,
                itemBuilder: (BuildContext _) =>
                    <PopupMenuEntry<TypeDisposition>>[
                      for (final TypeDisposition t in TypeDisposition.values)
                        PopupMenuItem<TypeDisposition>(
                          value: t,
                          child: Text(libelleDisposition(l10n, t)),
                        ),
                    ],
              ),
              if (surRafraichir != null && editeur.estGeneree)
                IconButton(
                  key: ClesEditeurToile.rafraichir,
                  tooltip: l10n.toileRafraichir,
                  icon: const Icon(Icons.sync_alt),
                  onPressed: surRafraichir,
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
