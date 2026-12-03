import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/cartes/editeur/application/controleur_editeur.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/editeur_carte_screen.dart';

/// Clés des tests.
abstract final class ClesPanneauEditeur {
  static Key terrain(TerrainCarte t) => Key('editeur.terrain.${t.name}');
  static Key tampon(String cle) => Key('editeur.tampon.$cle');
  static Key categorie(String c) => Key('editeur.categorie.$c');
  static Key calque(String id) => Key('editeur.calque.$id');
  static Key visibilite(String id) => Key('editeur.calque.visible.$id');
  static Key verrou(String id) => Key('editeur.calque.verrou.$id');
  static const Key taille = Key('editeur.taille');
  static const Key ongletCalques = Key('editeur.onglet.calques');
  static const Key ongletEffets = Key('editeur.onglet.effets');
  static const Key ajouterCalque = Key('editeur.calque.ajouter');
  static const Key courber = Key('editeur.texte.courber');
  static const Key supprimer = Key('editeur.selection.supprimer');
  static const Key grille = Key('editeur.effets.grille');
  static const Key rose = Key('editeur.effets.rose');
  static const Key style = Key('editeur.style');
}

String libelleOutil(AppLocalizations l10n, OutilEditeur o) => switch (o) {
  OutilEditeur.pinceau => l10n.editeurOutilPinceau,
  OutilEditeur.gomme => l10n.editeurOutilGomme,
  OutilEditeur.tampon => l10n.editeurOutilTampon,
  OutilEditeur.dispersion => l10n.editeurOutilDispersion,
  OutilEditeur.texte => l10n.editeurOutilTexte,
  OutilEditeur.selection => l10n.editeurOutilSelection,
  OutilEditeur.main => l10n.editeurOutilMain,
};

IconData iconeOutil(OutilEditeur o) => switch (o) {
  OutilEditeur.pinceau => Icons.brush_outlined,
  OutilEditeur.gomme => Icons.auto_fix_normal_outlined,
  OutilEditeur.tampon => Icons.approval_outlined,
  OutilEditeur.dispersion => Icons.grain,
  OutilEditeur.texte => Icons.text_fields,
  OutilEditeur.selection => Icons.near_me_outlined,
  OutilEditeur.main => Icons.pan_tool_outlined,
};

String libelleTerrain(AppLocalizations l10n, TerrainCarte t) => switch (t) {
  TerrainCarte.eau => l10n.terrainEau,
  TerrainCarte.terre => l10n.terrainTerre,
  TerrainCarte.sable => l10n.terrainSable,
  TerrainCarte.herbe => l10n.terrainHerbe,
  TerrainCarte.foret => l10n.terrainForet,
  TerrainCarte.desert => l10n.terrainDesert,
  TerrainCarte.neige => l10n.terrainNeige,
  TerrainCarte.roche => l10n.terrainRoche,
};

String libelleStyle(AppLocalizations l10n, StyleCarte s) => switch (s) {
  StyleCarte.parchemin => l10n.styleParchemin,
  StyleCarte.couleur => l10n.styleCouleur,
  StyleCarte.nuit => l10n.styleNuit,
  StyleCarte.sahel => l10n.styleSahel,
};

String libelleCalque(AppLocalizations l10n, CalqueCarte c) => c.nom.isNotEmpty
    ? c.nom
    : switch (c.type) {
        TypeCalque.terrain => l10n.calqueTerrain,
        TypeCalque.tampons => l10n.calqueTampons,
        TypeCalque.textes => l10n.calqueTextes,
        TypeCalque.reperes => l10n.calqueReperes,
        TypeCalque.effets => l10n.calqueEffets,
      };

String libelleCategorie(AppLocalizations l10n, String c) => switch (c) {
  'montagnes' => l10n.categorieMontagnes,
  'collines' => l10n.categorieCollines,
  'arbres' => l10n.categorieArbres,
  'forets' => l10n.categorieForets,
  'villes' => l10n.categorieVilles,
  'chateaux' => l10n.categorieChateaux,
  'ruines' => l10n.categorieRuines,
  'navires' => l10n.categorieNavires,
  'rochers' => l10n.categorieRochers,
  'sahel' => l10n.categorieSahel,
  'divers' => l10n.categorieDivers,
  _ => c,
};

/// Outils, en colonne (ordinateur) ou en ligne (téléphone). En Mode
/// Simple : pinceau, gomme, tampon, texte.
class BarreOutilsEditeur extends StatelessWidget {
  const new({
    required this.controleur,
    required this.avance,
    required this.vertical,
    super.key,
  });

  final ControleurEditeur controleur;
  final bool avance;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<Widget> boutons = <Widget>[
      for (final OutilEditeur o
          in avance ? OutilEditeur.values : OutilEditeur.simples)
        IconButton(
          key: ClesEditeur.outil(o),
          tooltip: libelleOutil(l10n, o),
          isSelected: controleur.outil == o,
          icon: Icon(iconeOutil(o)),
          onPressed: () => controleur.regler(() => controleur.outil = o),
        ),
    ];
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(Espacements.xs),
        child: vertical
            ? Column(children: boutons)
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: boutons),
              ),
      ),
    );
  }
}

/// Réglages de l'outil ; en Mode Avancé, aussi les calques et les effets.
class PanneauEditeur extends StatelessWidget {
  const new({required this.controleur, required this.avance, super.key});

  final ControleurEditeur controleur;
  final bool avance;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Widget outil = _ReglagesOutil(controleur: controleur, avance: avance);
    if (!avance) return outil;
    return DefaultTabController(
      length: 3,
      child: Column(
        children: <Widget>[
          TabBar(
            tabs: <Widget>[
              Tab(text: l10n.editeurOngletOutil),
              Tab(
                key: ClesPanneauEditeur.ongletCalques,
                text: l10n.editeurOngletCalques,
              ),
              Tab(
                key: ClesPanneauEditeur.ongletEffets,
                text: l10n.editeurOngletEffets,
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                outil,
                _Calques(controleur: controleur),
                _Effets(controleur: controleur),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Curseur extends StatelessWidget {
  const new({
    required this.libelle,
    required this.valeur,
    required this.min,
    required this.max,
    required this.surChangement,
    this.texte,
    super.key,
  });

  final String libelle;
  final double valeur;
  final double min;
  final double max;
  final ValueChanged<double> surChangement;
  final String? texte;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      SizedBox(
        width: 84,
        child: Text(libelle, style: Theme.of(context).textTheme.labelMedium),
      ),
      Expanded(
        child: Slider(
          value: valeur.clamp(min, max),
          min: min,
          max: max,
          onChanged: surChangement,
        ),
      ),
      SizedBox(
        width: 44,
        child: Text(
          texte ?? valeur.round().toString(),
          textAlign: TextAlign.end,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
    ],
  );
}

class _ReglagesOutil extends StatelessWidget {
  const new({required this.controleur, required this.avance});

  final ControleurEditeur controleur;
  final bool avance;

  ControleurEditeur get c => controleur;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final double tailleMax = math.max(200, c.dessin.largeur * 0.08);
    final List<Widget> enfants = <Widget>[
      Text(libelleOutil(l10n, c.outil), style: theme.textTheme.titleSmall),
      const SizedBox(height: Espacements.s),
    ];
    switch (c.outil) {
      case OutilEditeur.pinceau:
        enfants.addAll(<Widget>[
          _Terrains(controleur: c, avance: avance),
          _Curseur(
            key: ClesPanneauEditeur.taille,
            libelle: l10n.editeurTaille,
            valeur: c.taille,
            min: 4,
            max: tailleMax,
            surChangement: (double v) => c.regler(() => c.taille = v),
          ),
          if (avance) ...<Widget>[
            _Curseur(
              libelle: l10n.editeurDurete,
              valeur: c.durete * 100,
              min: 0,
              max: 100,
              texte: '${(c.durete * 100).round()} %',
              surChangement: (double v) => c.regler(() => c.durete = v / 100),
            ),
            _Curseur(
              libelle: l10n.editeurOpacite,
              valeur: c.opacite * 100,
              min: 5,
              max: 100,
              texte: '${(c.opacite * 100).round()} %',
              surChangement: (double v) => c.regler(() => c.opacite = v / 100),
            ),
          ],
        ]);
      case OutilEditeur.gomme:
        enfants.addAll(<Widget>[
          Text(l10n.editeurGommeAide, style: theme.textTheme.bodySmall),
          _Curseur(
            key: ClesPanneauEditeur.taille,
            libelle: l10n.editeurTaille,
            valeur: c.taille,
            min: 4,
            max: tailleMax,
            surChangement: (double v) => c.regler(() => c.taille = v),
          ),
        ]);
      case OutilEditeur.tampon || OutilEditeur.dispersion:
        enfants.addAll(<Widget>[
          _Curseur(
            libelle: l10n.editeurEchelle,
            valeur: c.echelleTampon * 100,
            min: 20,
            max: 400,
            texte: '${(c.echelleTampon * 100).round()} %',
            surChangement: (double v) =>
                c.regler(() => c.echelleTampon = v / 100),
          ),
          if (avance) ...<Widget>[
            _Curseur(
              libelle: l10n.editeurRotation,
              valeur: c.rotationTampon * 180 / math.pi,
              min: -180,
              max: 180,
              texte: '${(c.rotationTampon * 180 / math.pi).round()}°',
              surChangement: (double v) =>
                  c.regler(() => c.rotationTampon = v * math.pi / 180),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.editeurMiroir),
              value: c.miroirTampon,
              onChanged: (bool v) => c.regler(() => c.miroirTampon = v),
            ),
          ],
          if (c.outil == OutilEditeur.dispersion) ...<Widget>[
            _Curseur(
              libelle: l10n.editeurTaille,
              valeur: c.taille,
              min: 4,
              max: tailleMax,
              surChangement: (double v) => c.regler(() => c.taille = v),
            ),
            _Curseur(
              libelle: l10n.editeurDensite,
              valeur: c.densite * 100,
              min: 20,
              max: 300,
              texte: '${(c.densite * 100).round()} %',
              surChangement: (double v) => c.regler(() => c.densite = v / 100),
            ),
            _Curseur(
              libelle: l10n.editeurVariation,
              valeur: c.variation * 100,
              min: 0,
              max: 100,
              texte: '${(c.variation * 100).round()} %',
              surChangement: (double v) =>
                  c.regler(() => c.variation = v / 100),
            ),
          ],
          const SizedBox(height: Espacements.s),
          _Bibliotheque(controleur: c),
        ]);
      case OutilEditeur.texte:
        enfants.addAll(<Widget>[
          SegmentedButton<PoliceCarte>(
            segments: <ButtonSegment<PoliceCarte>>[
              ButtonSegment<PoliceCarte>(
                value: PoliceCarte.titre,
                label: Text(l10n.editeurPoliceTitre),
              ),
              ButtonSegment<PoliceCarte>(
                value: PoliceCarte.carte,
                label: Text(l10n.editeurPoliceLieu),
              ),
            ],
            selected: <PoliceCarte>{c.police},
            onSelectionChanged: (Set<PoliceCarte> s) =>
                c.regler(() => c.police = s.first),
          ),
          _Curseur(
            libelle: l10n.editeurTaille,
            valeur: c.tailleTexte,
            min: 8,
            max: math.max(160, c.dessin.largeur * 0.05),
            surChangement: (double v) => c.regler(() => c.tailleTexte = v),
          ),
          Text(l10n.editeurTexteAide, style: theme.textTheme.bodySmall),
        ]);
      case OutilEditeur.selection || OutilEditeur.main:
        enfants.add(
          Text(
            c.outil == OutilEditeur.main
                ? l10n.editeurMainAide
                : l10n.editeurSelectionAide,
            style: theme.textTheme.bodySmall,
          ),
        );
    }
    final Widget? sel = _selection(context);
    return ListView(
      padding: const EdgeInsets.all(Espacements.m),
      children: <Widget>[
        ...enfants,
        if (sel != null) ...<Widget>[const Divider(), sel],
      ],
    );
  }

  /// Réglages de l'élément sélectionné (tampon ou texte).
  Widget? _selection(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TamponPose? t = c.tamponSelectionne;
    final TexteCarte? x = c.texteSelectionne;
    if (t == null && x == null) return null;
    final Widget supprimer = TextButton.icon(
      key: ClesPanneauEditeur.supprimer,
      onPressed: c.supprimerSelection,
      icon: const Icon(Icons.delete_outline),
      label: Text(l10n.editeurSupprimerSelection),
    );
    if (t != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            c.rendu.asset(t.asset)?.nom ?? t.asset,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          _Curseur(
            libelle: l10n.editeurEchelle,
            valeur: t.echelle * 100,
            min: 20,
            max: 400,
            texte: '${(t.echelle * 100).round()} %',
            surChangement: (double v) =>
                c.modifierTampon(t.copier(echelle: v / 100)),
          ),
          if (avance) ...<Widget>[
            _Curseur(
              libelle: l10n.editeurRotation,
              valeur: t.rotation * 180 / math.pi,
              min: -180,
              max: 180,
              texte: '${(t.rotation * 180 / math.pi).round()}°',
              surChangement: (double v) =>
                  c.modifierTampon(t.copier(rotation: v * math.pi / 180)),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.editeurMiroir),
              value: t.miroir,
              onChanged: (bool v) => c.modifierTampon(t.copier(miroir: v)),
            ),
          ],
          supprimer,
        ],
      );
    }
    final TexteCarte texte = x!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          key: ValueKey<String>('texte.${texte.id}'),
          initialValue: texte.texte,
          decoration: InputDecoration(labelText: l10n.editeurTexte),
          onChanged: (String v) {
            if (v.trim().isNotEmpty) c.modifierTexte(texte.copier(texte: v));
          },
        ),
        _Curseur(
          libelle: l10n.editeurTaille,
          valeur: texte.taille,
          min: 8,
          max: math.max(160, c.dessin.largeur * 0.05),
          surChangement: (double v) => c.modifierTexte(texte.copier(taille: v)),
        ),
        if (texte.points.length < 4)
          OutlinedButton.icon(
            key: ClesPanneauEditeur.courber,
            onPressed: () => c.modifierTexte(texte.courbe()),
            icon: const Icon(Icons.gesture),
            label: Text(l10n.editeurCourber),
          ),
        if (avance) ...<Widget>[
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.editeurContour),
            value: texte.contour,
            onChanged: (bool v) => c.modifierTexte(texte.copier(contour: v)),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.editeurOmbre),
            value: texte.ombre,
            onChanged: (bool v) => c.modifierTexte(texte.copier(ombre: v)),
          ),
        ],
        supprimer,
      ],
    );
  }
}

class _Terrains extends StatelessWidget {
  const new({required this.controleur, required this.avance});

  final ControleurEditeur controleur;
  final bool avance;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<Color> couleurs = controleur.dessin.style.terrains;
    return Wrap(
      spacing: Espacements.xs,
      runSpacing: Espacements.xs,
      children: <Widget>[
        for (final TerrainCarte t
            in avance ? TerrainCarte.values : TerrainCarte.simples)
          ChoiceChip(
            key: ClesPanneauEditeur.terrain(t),
            avatar: CircleAvatar(backgroundColor: couleurs[t.index]),
            label: Text(libelleTerrain(l10n, t)),
            selected: controleur.terrain == t,
            onSelected: (_) => controleur.regler(() => controleur.terrain = t),
          ),
      ],
    );
  }
}

/// Bibliothèque de tampons : catégories, puis vignettes.
class _Bibliotheque extends StatefulWidget {
  const new({required this.controleur});

  final ControleurEditeur controleur;

  @override
  State<_Bibliotheque> createState() => _EtatBibliotheque();
}

class _EtatBibliotheque extends State<_Bibliotheque> {
  String? _categorie;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ControleurEditeur c = widget.controleur;
    final List<PackTampons> packs = c.rendu.packs;
    final List<String> categories = <String>{
      for (final PackTampons p in packs) ...p.categories,
    }.toList();
    if (categories.isEmpty) return Text(l10n.editeurAucunTampon);
    final String choisie =
        _categorie ??
        (c.asset == null ? null : c.rendu.asset(c.asset!)?.categorie) ??
        categories.first;
    // Une vignette par modèle (les variantes d'un même nom se suivent).
    final List<(PackTampons, AssetTampon)> liste = <(PackTampons, AssetTampon)>[
      for (final PackTampons p in packs)
        for (final AssetTampon t in p.tampons)
          if (t.categorie == choisie) (p, t),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: Espacements.xs,
          runSpacing: Espacements.xs,
          children: <Widget>[
            for (final String k in categories)
              ChoiceChip(
                key: ClesPanneauEditeur.categorie(k),
                label: Text(libelleCategorie(l10n, k)),
                selected: k == choisie,
                onSelected: (_) => setState(() => _categorie = k),
              ),
          ],
        ),
        const SizedBox(height: Espacements.s),
        GridView.extent(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          maxCrossAxisExtent: 64,
          mainAxisSpacing: Espacements.xs,
          crossAxisSpacing: Espacements.xs,
          children: <Widget>[
            for (final (PackTampons p, AssetTampon t) in liste)
              Tooltip(
                message: t.nom,
                child: InkWell(
                  key: ClesPanneauEditeur.tampon(p.cle(t)),
                  borderRadius: BorderRadius.circular(Rayons.petit),
                  onTap: () => c.regler(() => c.asset = p.cle(t)),
                  child: Ink(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Rayons.petit),
                      border: Border.all(
                        width: 2,
                        color: c.asset == p.cle(t)
                            ? Theme.of(context).colorScheme.primary
                            : Colors.transparent,
                      ),
                    ),
                    child: ImageTampon(pack: p, asset: t),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Calques extends StatelessWidget {
  const new({required this.controleur});

  final ControleurEditeur controleur;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ControleurEditeur c = controleur;
    // Le calque du haut en premier.
    final List<CalqueCarte> calques = c.dessin.calques.reversed.toList();
    final int n = calques.length;
    final CalqueCarte? actif = c.calqueActif == null
        ? null
        : c.dessin.calque(c.calqueActif!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: false,
            onReorderItem: (int de, int vers) =>
                c.deplacerCalque(n - 1 - de, n - 1 - vers),
            children: <Widget>[
              for (int i = 0; i < n; i++)
                ListTile(
                  key: ClesPanneauEditeur.calque(calques[i].id),
                  dense: true,
                  selected: calques[i].id == c.calqueActif,
                  leading: ReorderableDragStartListener(
                    index: i,
                    child: const Icon(Icons.drag_indicator),
                  ),
                  title: Text(libelleCalque(l10n, calques[i])),
                  onTap: () => c.regler(() => c.calqueActif = calques[i].id),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        key: ClesPanneauEditeur.visibilite(calques[i].id),
                        tooltip: l10n.calqueVisible,
                        icon: Icon(
                          calques[i].visible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => c.modifierCalque(
                          calques[i].copier(visible: !calques[i].visible),
                        ),
                      ),
                      IconButton(
                        key: ClesPanneauEditeur.verrou(calques[i].id),
                        tooltip: l10n.calqueVerrou,
                        icon: Icon(
                          calques[i].verrouille
                              ? Icons.lock_outline
                              : Icons.lock_open_outlined,
                        ),
                        onPressed: () => c.modifierCalque(
                          calques[i].copier(verrouille: !calques[i].verrouille),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (actif != null) ...<Widget>[
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
            child: _Curseur(
              libelle: l10n.editeurOpacite,
              valeur: actif.opacite * 100,
              min: 0,
              max: 100,
              texte: '${(actif.opacite * 100).round()} %',
              surChangement: (double v) =>
                  c.modifierCalque(actif.copier(opacite: v / 100)),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.all(Espacements.s),
          child: Row(
            children: <Widget>[
              PopupMenuButton<TypeCalque>(
                key: ClesPanneauEditeur.ajouterCalque,
                tooltip: l10n.calqueAjouter,
                onSelected: c.ajouterCalque,
                itemBuilder: (BuildContext context) =>
                    <PopupMenuEntry<TypeCalque>>[
                      PopupMenuItem<TypeCalque>(
                        value: TypeCalque.tampons,
                        child: Text(l10n.calqueTampons),
                      ),
                      PopupMenuItem<TypeCalque>(
                        value: TypeCalque.textes,
                        child: Text(l10n.calqueTextes),
                      ),
                    ],
                child: Padding(
                  padding: const EdgeInsets.all(Espacements.s),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.add),
                      const SizedBox(width: Espacements.xs),
                      Text(l10n.calqueAjouter),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (actif != null &&
                  actif.type != TypeCalque.terrain &&
                  actif.type != TypeCalque.reperes)
                IconButton(
                  tooltip: l10n.calqueSupprimer,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => c.supprimerCalque(actif.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Effets extends StatelessWidget {
  const new({required this.controleur});

  final ControleurEditeur controleur;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ControleurEditeur c = controleur;
    final DessinCarte d = c.dessin;
    final EffetsCarte e = d.effets;
    void effets(EffetsCarte n) => c.modifierDessin(d.copier(effets: n));
    return ListView(
      padding: const EdgeInsets.all(Espacements.m),
      children: <Widget>[
        DropdownButtonFormField<StyleCarte>(
          key: ClesPanneauEditeur.style,
          initialValue: d.style,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.editeurStyle),
          items: <DropdownMenuItem<StyleCarte>>[
            for (final StyleCarte s in StyleCarte.values)
              DropdownMenuItem<StyleCarte>(
                value: s,
                child: Text(
                  libelleStyle(l10n, s),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (StyleCarte? s) {
            if (s != null) c.modifierDessin(d.copier(style: s));
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.effetContourCote),
          value: e.contourCote,
          onChanged: (bool v) => effets(e.copier(contourCote: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.effetOmbres),
          value: e.ombres,
          onChanged: (bool v) => effets(e.copier(ombres: v)),
        ),
        _Curseur(
          libelle: l10n.effetVieillissement,
          valeur: e.vieillissement * 100,
          min: 0,
          max: 100,
          texte: '${(e.vieillissement * 100).round()} %',
          surChangement: (double v) =>
              effets(e.copier(vieillissement: v / 100)),
        ),
        const SizedBox(height: Espacements.s),
        Text(l10n.effetGrille, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: Espacements.xs),
        SegmentedButton<GrilleCarte>(
          key: ClesPanneauEditeur.grille,
          segments: <ButtonSegment<GrilleCarte>>[
            ButtonSegment<GrilleCarte>(
              value: GrilleCarte.aucune,
              label: Text(l10n.effetGrilleAucune),
            ),
            ButtonSegment<GrilleCarte>(
              value: GrilleCarte.carree,
              label: Text(l10n.effetGrilleCarree),
            ),
            ButtonSegment<GrilleCarte>(
              value: GrilleCarte.hexagonale,
              label: Text(l10n.effetGrilleHexagonale),
            ),
          ],
          selected: <GrilleCarte>{e.grille},
          onSelectionChanged: (Set<GrilleCarte> s) =>
              effets(e.copier(grille: s.first)),
        ),
        if (e.grille != GrilleCarte.aucune)
          _Curseur(
            libelle: l10n.effetPasGrille,
            valeur: e.pasGrille,
            min: 32,
            max: math.max(512, d.largeur / 8),
            surChangement: (double v) => effets(e.copier(pasGrille: v)),
          ),
        SwitchListTile(
          key: ClesPanneauEditeur.rose,
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.effetRose),
          value: e.rose != null,
          onChanged: (bool v) => effets(
            e.copier(
              rose: () => v ? Offset(d.largeur * 0.9, d.hauteur * 0.15) : null,
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.effetEchelle),
          value: e.echelle != null,
          onChanged: (bool v) => effets(
            e.copier(
              echelle: () =>
                  v ? Offset(d.largeur * 0.05, d.hauteur * 0.9) : null,
            ),
          ),
        ),
        if (e.echelle != null)
          TextFormField(
            initialValue: e.libelleEchelle,
            decoration: InputDecoration(labelText: l10n.effetLibelleEchelle),
            onChanged: (String v) => effets(e.copier(libelleEchelle: v)),
          ),
      ],
    );
  }
}
