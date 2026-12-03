import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:projet_univers/features/aide/presentation/aide.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/application/controleur_editeur.dart';
import 'package:projet_univers/features/cartes/editeur/application/editeur_providers.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/export_png.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/panneaux_editeur.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';
import 'package:projet_univers/features/cartes/presentation/dialogues_carte.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Clés des tests.
abstract final class ClesEditeur {
  static const Key canevas = Key('editeur.canevas');
  static const Key annuler = Key('editeur.annuler');
  static const Key retablir = Key('editeur.retablir');
  static const Key exporter = Key('editeur.exporter');
  static const Key menu = Key('editeur.menu');
  static const Key termine = Key('editeur.termine');
  static Key outil(OutilEditeur o) => Key('editeur.outil.${o.name}');
}

/// Ouvre l'éditeur de la carte dessinée [chemin].
void ouvrirEditeurCarte(BuildContext context, String chemin) => unawaited(
  context.push(
    Uri(
      path: RouteApp.editeurCarte.chemin,
      queryParameters: <String, String>{RouteApp.parametreChemin: chemin},
    ).toString(),
  ),
);

/// Éditeur de cartes : pinceaux de terrain, tampons, textes, calques,
/// effets, génération, export PNG.
class EditeurCarteScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, super.key});

  final String chemin;

  @override
  ConsumerState<EditeurCarteScreen> createState() => _EtatEditeur();
}

enum _Geste { aucun, trait, vue, deplacement, pincement }

class _EtatEditeur extends ConsumerState<EditeurCarteScreen> {
  ControleurEditeur? _c;
  Object? _erreur;
  CameraCarte? _camera;
  Size _taille = Size.zero;
  Offset? _survol;
  final FocusNode _focus = FocusNode(debugLabel: 'éditeur de carte');

  final Map<int, Offset> _pointeurs = <int, Offset>{};
  _Geste _geste = _Geste.aucun;
  int? _poignee;
  double _ecartPincement = 0;
  Offset _centrePincement = Offset.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<void> _charger() async {
    final CarteRepository? depot = ref.read(carteRepositoryProvider);
    final ProviderContainer conteneur = ProviderScope.containerOf(
      context,
      listen: false,
    );
    try {
      if (depot == null) throw StateError('Aucun univers ouvert.');
      final Carte? carte = (await depot.lire(widget.chemin)).valeurOuNull;
      if (carte?.dessin == null) throw StateError('Carte non dessinée.');
      final List<PackTampons> packs = await ref.read(
        packsTamponsProvider.future,
      );
      await RenduDessin.preparer();
      final ControleurEditeur c = await ControleurEditeur.ouvrir(
        depot,
        carte!,
        packs: packs,
      );
      c.apresEnregistrement = () => conteneur.invalidate(cartesProvider);
      if (packs.isNotEmpty && packs.first.tampons.isNotEmpty) {
        c.asset = packs.first.cle(packs.first.tampons.first);
      }
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() => _c = c);
    } on Object catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  @override
  void dispose() {
    final ControleurEditeur? c = _c;
    if (c != null) unawaited(c.fermer().whenComplete(c.dispose));
    _focus.dispose();
    super.dispose();
  }

  Future<void> _quitter() async {
    await _c?.fermer();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteApp.espace.chemin);
    }
  }

  // --- Caméra et gestes ---------------------------------------------------

  CameraCarte _cadrer(Size taille) =>
      CameraCarte.cadrer(_c!.dessin.taille, taille);

  double get _echelleMin => _cadrer(_taille).echelle * 0.5;

  Offset _versCarte(Offset ecran) => _camera!.versImage(ecran);

  void _zoomer(double facteur, Offset point) => setState(
    () => _camera = _camera!.zoomer(facteur, point, min: _echelleMin),
  );

  bool _boutonVue(PointerDownEvent e) =>
      e.kind == PointerDeviceKind.mouse &&
      (e.buttons & (kSecondaryMouseButton | kMiddleMouseButton)) != 0;

  void _appui(PointerDownEvent e) {
    final ControleurEditeur c = _c!;
    _focus.requestFocus();
    _pointeurs[e.pointer] = e.localPosition;
    if (_pointeurs.length >= 2) {
      if (c.traitEnCours) c.finTrait();
      if (_geste == _Geste.deplacement) c.finDeplacement();
      final List<Offset> p = _pointeurs.values.take(2).toList();
      _ecartPincement = (p[0] - p[1]).distance;
      _centrePincement = (p[0] + p[1]) / 2;
      _geste = _Geste.pincement;
      return;
    }
    if (_boutonVue(e) || c.outil == OutilEditeur.main) {
      _geste = _Geste.vue;
      return;
    }
    final Offset p = _versCarte(e.localPosition);
    switch (c.outil) {
      case OutilEditeur.pinceau ||
          OutilEditeur.gomme ||
          OutilEditeur.dispersion:
        c.debutTrait(p);
        _geste = _Geste.trait;
      case OutilEditeur.tampon:
        c.poserTampon(p);
        _geste = _Geste.aucun;
      case OutilEditeur.texte:
        _geste = _Geste.aucun;
        unawaited(_poserTexte(p));
      case OutilEditeur.selection:
        _poignee = c.poigneeSous(p, 10 / _camera!.echelle);
        if (_poignee == null) c.choisir(p);
        _geste = c.selection == null ? _Geste.aucun : _Geste.deplacement;
      case OutilEditeur.main:
        break;
    }
  }

  void _mouvement(PointerMoveEvent e) {
    final ControleurEditeur c = _c!;
    _pointeurs[e.pointer] = e.localPosition;
    _survol = e.localPosition;
    switch (_geste) {
      case _Geste.trait:
        c.continuerTrait(_versCarte(e.localPosition));
        setState(() {});
      case _Geste.vue:
        setState(() => _camera = _camera!.deplacer(e.delta));
      case _Geste.deplacement:
        c.deplacerSelection(e.delta / _camera!.echelle, poignee: _poignee);
      case _Geste.pincement:
        if (_pointeurs.length < 2) return;
        final List<Offset> p = _pointeurs.values.take(2).toList();
        final double ecart = (p[0] - p[1]).distance;
        final Offset centre = (p[0] + p[1]) / 2;
        setState(() {
          _camera = _camera!
              .deplacer(centre - _centrePincement)
              .zoomer(
                _ecartPincement == 0 ? 1 : ecart / _ecartPincement,
                centre,
                min: _echelleMin,
              );
        });
        _ecartPincement = ecart;
        _centrePincement = centre;
      case _Geste.aucun:
        break;
    }
  }

  void _relache(PointerEvent e) {
    final ControleurEditeur? c = _c;
    _pointeurs.remove(e.pointer);
    if (c == null || _pointeurs.isNotEmpty) return;
    switch (_geste) {
      case _Geste.trait:
        c.finTrait();
      case _Geste.deplacement:
        c.finDeplacement();
      case _Geste.vue || _Geste.pincement || _Geste.aucun:
        break;
    }
    _geste = _Geste.aucun;
    _poignee = null;
  }

  void _molette(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      _zoomer(math.pow(0.998, e.scrollDelta.dy).toDouble(), e.localPosition);
    }
  }

  Future<void> _poserTexte(Offset p) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? t = await dialogueTexte(
      context,
      titre: l10n.editeurNouveauTexte,
      libelle: l10n.editeurTexte,
    );
    if (t != null && t.isNotEmpty) _c?.poserTexte(p, t);
  }

  // --- Export ---------------------------------------------------------------

  Future<void> _exporter() async {
    final ControleurEditeur c = _c!;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int? largeur = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text(l10n.editeurExporterTitre),
        children: <Widget>[
          for (final int l in largeursExport)
            if (l <= math.max(c.dessin.largeur, 2048))
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(l),
                child: Text(
                  l10n.editeurExporterTaille(
                    l,
                    (c.dessin.hauteur * l / c.dessin.largeur).round(),
                  ),
                ),
              ),
        ],
      ),
    );
    if (largeur == null || !mounted) return;
    final String? destination = await ref
        .read(plateformeCoffresProvider)
        .choisirDestinationImage(
          nomSuggere: '${c.carte.titre}.png',
          extension: 'png',
        );
    if (destination == null || !mounted) return;
    final ValueNotifier<double> progression = ValueNotifier<double>(0);
    final NavigatorState nav = Navigator.of(context);
    // Fermée par nav.pop() à la fin de l'export.
    // ignore: unnecessary_unawaited
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) => AlertDialog(
          title: Text(l10n.editeurExportEnCours),
          content: ValueListenableBuilder<double>(
            valueListenable: progression,
            builder: (BuildContext context, double v, Widget? _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                LinearProgressIndicator(value: v),
                const SizedBox(height: Espacements.s),
                Text('${(v * 100).round()} %'),
              ],
            ),
          ),
        ),
      ),
    );
    final Result<void> r = await exporterPng(
      rendu: c.rendu,
      dessin: c.dessin,
      destination: destination,
      largeur: largeur,
      progression: (double v) => progression.value = v,
    );
    nav.pop();
    progression.dispose();
    if (!mounted) return;
    switch (r) {
      case Succes<void>():
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.editeurExportFait)));
      case Echec<void>(:final failure):
        afficherEchec(context, failure);
    }
  }

  // --- Affichage ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ControleurEditeur? c = _c;
    if (c == null) {
      return Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => context.pop())),
        body: Center(
          child: _erreur == null
              ? const CircularProgressIndicator()
              : Text(l10n.editeurOuvertureImpossible),
        ),
      );
    }
    final bool avance = PorteeModeInterface.avance(context);
    if (!avance && !OutilEditeur.simples.contains(c.outil)) {
      c.outil = OutilEditeur.pinceau;
    }
    return ListenableBuilder(
      listenable: c,
      builder: (BuildContext context, _) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (bool fait, Object? _) {
          if (!fait) unawaited(_quitter());
        },
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                c.annuler,
            const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
                c.annuler,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ): c.retablir,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                c.retablir,
            const SingleActivator(LogicalKeyboardKey.delete):
                c.supprimerSelection,
          },
          child: Focus(
            focusNode: _focus,
            autofocus: true,
            child: Scaffold(
              appBar: _barre(context, c, avance),
              body: BulleAide(
                sujet: SujetAide.editeurCarte,
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints b) {
                    final bool large = b.maxWidth >= 760;
                    final Widget panneau = PanneauEditeur(
                      controleur: c,
                      avance: avance,
                    );
                    final Widget outils = BarreOutilsEditeur(
                      controleur: c,
                      avance: avance,
                      vertical: large,
                    );
                    if (large) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          outils,
                          const VerticalDivider(width: 1),
                          Expanded(child: _canevas(c)),
                          const VerticalDivider(width: 1),
                          SizedBox(width: 300, child: panneau),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        outils,
                        Expanded(child: _canevas(c)),
                        const Divider(height: 1),
                        SizedBox(height: 230, child: panneau),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _barre(
    BuildContext context,
    ControleurEditeur c,
    bool avance,
  ) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AppBar(
      leading: BackButton(onPressed: () => unawaited(_quitter())),
      title: Text(c.carte.titre),
      actions: <Widget>[
        if (c.generationEnCours)
          const Padding(
            padding: EdgeInsets.all(Espacements.m),
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else
          Icon(
            c.nonEnregistre
                ? Icons.cloud_upload_outlined
                : Icons.cloud_done_outlined,
            semanticLabel: c.nonEnregistre
                ? l10n.editeurEnregistrement
                : l10n.editeurEnregistre,
          ),
        IconButton(
          key: ClesEditeur.annuler,
          tooltip: l10n.editeurAnnuler,
          icon: const Icon(Icons.undo),
          onPressed: c.peutAnnuler ? c.annuler : null,
        ),
        IconButton(
          key: ClesEditeur.retablir,
          tooltip: l10n.editeurRetablir,
          icon: const Icon(Icons.redo),
          onPressed: c.peutRetablir ? c.retablir : null,
        ),
        IconButton(
          key: ClesEditeur.exporter,
          tooltip: l10n.editeurExporter,
          icon: const Icon(Icons.image_outlined),
          onPressed: () => unawaited(_exporter()),
        ),
        PopupMenuButton<VoidCallback>(
          key: ClesEditeur.menu,
          onSelected: (VoidCallback f) => f(),
          itemBuilder: (BuildContext context) => <PopupMenuEntry<VoidCallback>>[
            PopupMenuItem<VoidCallback>(
              value: () => unawaited(_confirmerGeneration(DepartCarte.ile)),
              child: Text(l10n.editeurGenererIle),
            ),
            PopupMenuItem<VoidCallback>(
              value: () =>
                  unawaited(_confirmerGeneration(DepartCarte.continent)),
              child: Text(l10n.editeurGenererContinent),
            ),
            PopupMenuItem<VoidCallback>(
              value: () => setState(() => _camera = _cadrer(_taille)),
              child: Text(l10n.carteRecentrer),
            ),
            PopupMenuItem<VoidCallback>(
              value: () =>
                  unawaited(ouvrirAide(context, sujet: SujetAide.editeurCarte)),
              child: Text(l10n.editeurAide),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(right: Espacements.s),
          child: FilledButton(
            key: ClesEditeur.termine,
            onPressed: () => unawaited(_quitter()),
            child: Text(l10n.editeurTermine),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmerGeneration(DepartCarte d) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(
          d == DepartCarte.ile
              ? l10n.editeurGenererIle
              : l10n.editeurGenererContinent,
        ),
        content: Text(l10n.editeurGenererDetail),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.carteDialogueAnnuler),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.editeurGenerer),
          ),
        ],
      ),
    );
    if (ok ?? false) await _c?.generer(d);
  }

  Widget _canevas(ControleurEditeur c) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints b) {
      final Size taille = b.biggest;
      if (_camera == null || _taille != taille) {
        _camera = _camera == null
            ? _cadrer(taille)
            : _camera!.deplacer(
                Offset(
                      taille.width - _taille.width,
                      taille.height - _taille.height,
                    ) /
                    2,
              );
        _taille = taille;
      }
      final bool pinceau =
          c.outil == OutilEditeur.pinceau ||
          c.outil == OutilEditeur.gomme ||
          c.outil == OutilEditeur.dispersion;
      return ClipRect(
        child: MouseRegion(
          cursor: switch (c.outil) {
            OutilEditeur.main => SystemMouseCursors.grab,
            OutilEditeur.selection => SystemMouseCursors.basic,
            OutilEditeur.texte => SystemMouseCursors.text,
            _ => SystemMouseCursors.precise,
          },
          onHover: (PointerHoverEvent e) =>
              setState(() => _survol = e.localPosition),
          onExit: (_) => setState(() => _survol = null),
          child: Listener(
            onPointerDown: _appui,
            onPointerMove: _mouvement,
            onPointerUp: _relache,
            onPointerCancel: _relache,
            onPointerSignal: _molette,
            child: CustomPaint(
              key: ClesEditeur.canevas,
              size: taille,
              painter: _PeintreEditeur(
                controleur: c,
                camera: _camera!,
                curseur: pinceau ? _survol : null,
                rayon: c.taille,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PeintreEditeur extends CustomPainter {
  new({
    required this.controleur,
    required this.camera,
    required this.curseur,
    required this.rayon,
  }) : super(
         repaint: Listenable.merge(<Listenable>[controleur, controleur.rendu]),
       );

  final ControleurEditeur controleur;
  final CameraCarte camera;
  final Offset? curseur;
  final double rayon;

  @override
  void paint(Canvas canvas, Size size) {
    final DessinCarte d = controleur.dessin;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Color.lerp(d.style.papier, const Color(0xFF000000), 0.35)!,
    );
    controleur.rendu.peindre(
      canvas,
      d,
      camera,
      size,
      selection: controleur.selection,
    );
    final Offset? c = curseur;
    if (c != null) {
      final double r = rayon * camera.echelle;
      canvas
        ..drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0x88000000),
        )
        ..drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFFFFFFFF),
        );
    }
  }

  @override
  bool shouldRepaint(_PeintreEditeur old) =>
      old.camera != camera || old.curseur != curseur || old.rayon != rayon;
}

/// Image d'un tampon pour les listes (octets lus une fois).
class ImageTampon extends StatelessWidget {
  const new({required this.pack, required this.asset, super.key});

  final PackTampons pack;
  final AssetTampon asset;

  static final Map<String, Future<Uint8List>> _octets =
      <String, Future<Uint8List>>{};

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _octets.putIfAbsent(
      pack.cle(asset),
      () => pack.lire(asset.fichier),
    ),
    builder: (BuildContext context, AsyncSnapshot<Uint8List> s) =>
        s.data == null
        ? const SizedBox.shrink()
        : Image.memory(s.data!, fit: BoxFit.contain, gaplessPlayback: true),
  );
}
