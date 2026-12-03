import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/manuscrit/application/export_manuscrit.dart';
import 'package:projet_univers/features/manuscrit/data/generateur_pdf_livre.dart';
import 'package:projet_univers/features/manuscrit/domain/journal_ecriture.dart';
import 'package:projet_univers/features/manuscrit/domain/livre.dart';
import 'package:projet_univers/features/manuscrit/presentation/libelles_manuscrit.dart';

/// Dialogues du manuscrit : objectif d'un chapitre, réglages, export.
abstract final class DialoguesManuscrit {
  /// Objectif de mots d'un chapitre ; `null` : annulé, `(valeur: null)` :
  /// objectif retiré.
  static Future<({int? valeur})?> objectifChapitre(
    BuildContext context, {
    int? actuel,
  }) => showDialog<({int? valeur})>(
    context: context,
    builder: (BuildContext _) => _DialogueObjectif(actuel: actuel),
  );

  /// Objectifs et page de titre ; `null` : annulé.
  static Future<ReglagesManuscrit?> reglages(
    BuildContext context,
    ReglagesManuscrit actuels, {
    required String titreParDefaut,
  }) => showDialog<ReglagesManuscrit>(
    context: context,
    builder: (BuildContext _) =>
        _DialogueReglages(actuels: actuels, titreParDefaut: titreParDefaut),
  );

  /// Choix du format, de la destination, puis génération (dans un
  /// isolate, avec progression) et écriture du fichier.
  static Future<void> exporter(
    BuildContext context,
    WidgetRef ref, {
    required List<Chapitre> chapitres,
    required ReglagesManuscrit reglages,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context);
    if (chapitres.isEmpty) {
      messager.showSnackBar(SnackBar(content: Text(l10n.exportLivreVide)));
      return;
    }
    final CoffreOuvert? ouvert = ref.read(coffreOuvertControleurProvider);
    final EntiteRepository? depot = ref.read(entiteServiceProvider)?.depot;
    if (ouvert == null || depot == null) return;

    final FormatLivre? format = await showDialog<FormatLivre>(
      context: context,
      builder: (BuildContext _) => const _DialogueFormat(),
    );
    if (format == null || !context.mounted) return;

    final String titre = reglages.titre ?? ouvert.coffre.nom;
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String base = CoffreRepository.nomDeDossier(titre);
    final String nom =
        '${base.isEmpty ? 'Manuscrit' : base}.${format.extension}';
    final String? destination = plateforme.coffresDansDossierAppli
        ? p.join(await plateforme.dossierExports(), nom)
        : await plateforme.choisirDestinationLivre(
            nomSuggere: nom,
            extension: format.extension,
          );
    if (destination == null || !context.mounted) return;

    final ValueNotifier<double> avancement = ValueNotifier<double>(0);
    final NavigatorState navigateur = Navigator.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) => _DialogueProgression(avancement),
    );
    Failure? echec;
    try {
      final Livre livre = ExportManuscrit.preparer(
        chapitres: chapitres,
        reglages: reglages,
        titreParDefaut: ouvert.coffre.nom,
        depot: depot,
        cheminCouverture: ouvert.coffre.cheminCouverture,
        libelles: LibellesLivre(
          tableDesMatieres: l10n.exportLivreTableMatieres,
          chapitre: l10n.exportLivreChapitre,
        ),
      );
      final PolicesLivre? polices = format == FormatLivre.pdf
          ? await ExportManuscrit.polices()
          : null;
      final Uint8List octets = await ExportManuscrit.generer(
        format,
        livre,
        polices: polices,
        progression: (double v) => avancement.value = v,
      );
      await EcritureAtomique.ecrireOctets(destination, octets);
    } on Object catch (erreur, pile) {
      echec = EchecFichier(
        message: 'Export du manuscrit impossible.',
        chemin: destination,
        cause: erreur,
        pileAppels: pile,
      );
      JournalErreurs.consigner(echec);
    } finally {
      navigateur.pop();
      avancement.dispose();
    }
    if (echec != null) {
      if (context.mounted) afficherEchec(context, echec);
      return;
    }
    messager.showSnackBar(
      SnackBar(content: Text(l10n.exportLivreTermine(destination))),
    );
  }
}

class _DialogueFormat extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    Widget choix(FormatLivre f, IconData icone, String libelle) => ListTile(
      key: ClesManuscrit.format(f.extension),
      leading: Icon(icone),
      title: Text(libelle),
      onTap: () => Navigator.of(context).pop(f),
    );
    return SimpleDialog(
      title: Text(l10n.exportLivreTitre),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Espacements.l,
            0,
            Espacements.l,
            Espacements.s,
          ),
          child: Text(
            l10n.exportLivreDetail,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        choix(
          FormatLivre.epub,
          Icons.tablet_android_outlined,
          l10n.exportLivreEpub,
        ),
        choix(
          FormatLivre.pdf,
          Icons.picture_as_pdf_outlined,
          l10n.exportLivrePdf,
        ),
        choix(
          FormatLivre.docx,
          Icons.description_outlined,
          l10n.exportLivreDocx,
        ),
      ],
    );
  }
}

class _DialogueProgression extends StatelessWidget {
  const new(this.avancement);

  final ValueNotifier<double> avancement;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: AlertDialog(
      title: Text(AppLocalizations.of(context).exportLivreEnCours),
      content: ValueListenableBuilder<double>(
        valueListenable: avancement,
        builder: (BuildContext _, double v, Widget? _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LinearProgressIndicator(value: v <= 0 ? null : v),
            const SizedBox(height: Espacements.s),
            Text('${(v * 100).round()} %'),
          ],
        ),
      ),
    ),
  );
}

/// Champ numérique positif, vide = pas d'objectif.
class _ChampNombre extends StatelessWidget {
  const new({
    required this.controleur,
    required this.libelle,
    this.cle,
    this.autofocus = false,
  });

  final TextEditingController controleur;
  final String libelle;
  final Key? cle;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    key: cle,
    controller: controleur,
    autofocus: autofocus,
    keyboardType: TextInputType.number,
    inputFormatters: <TextInputFormatter>[
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(7),
    ],
    decoration: InputDecoration(
      labelText: libelle,
      helperText: AppLocalizations.of(context).manuscritObjectifIndice,
    ),
  );
}

int? _nombre(TextEditingController c) {
  final int? n = int.tryParse(c.text.trim());
  return n == null || n <= 0 ? null : n;
}

String? _texte(TextEditingController c) {
  final String t = c.text.trim();
  return t.isEmpty ? null : t;
}

class _DialogueObjectif extends StatefulWidget {
  const new({this.actuel});

  final int? actuel;

  @override
  State<_DialogueObjectif> createState() => _DialogueObjectifState();
}

class _DialogueObjectifState extends State<_DialogueObjectif> {
  late final TextEditingController _c = TextEditingController(
    text: widget.actuel?.toString() ?? '',
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _valider() => Navigator.of(context).pop((valeur: _nombre(_c)));

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.manuscritObjectifTitre),
      content: _ChampNombre(
        cle: ClesManuscrit.champObjectif,
        controleur: _c,
        libelle: l10n.manuscritObjectifLibelle,
        autofocus: true,
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.manuscritAnnuler),
        ),
        FilledButton(
          key: ClesManuscrit.enregistrer,
          onPressed: _valider,
          child: Text(l10n.manuscritEnregistrer),
        ),
      ],
    );
  }
}

class _DialogueReglages extends StatefulWidget {
  const new({required this.actuels, required this.titreParDefaut});

  final ReglagesManuscrit actuels;
  final String titreParDefaut;

  @override
  State<_DialogueReglages> createState() => _DialogueReglagesState();
}

class _DialogueReglagesState extends State<_DialogueReglages> {
  late final ReglagesManuscrit _r = widget.actuels;
  late final TextEditingController _jour = TextEditingController(
    text: _r.objectifJour?.toString() ?? '',
  );
  late final TextEditingController _tome = TextEditingController(
    text: _r.objectifTome?.toString() ?? '',
  );
  late final TextEditingController _titre = TextEditingController(
    text: _r.titre ?? '',
  );
  late final TextEditingController _sousTitre = TextEditingController(
    text: _r.sousTitre ?? '',
  );
  late final TextEditingController _auteur = TextEditingController(
    text: _r.auteur ?? '',
  );
  late final TextEditingController _langue = TextEditingController(
    text: _r.langue,
  );

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _jour,
      _tome,
      _titre,
      _sousTitre,
      _auteur,
      _langue,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _valider() {
    final String langue = _langue.text.trim();
    Navigator.of(context).pop(
      _r.copier(
        objectifJour: () => _nombre(_jour),
        objectifTome: () => _nombre(_tome),
        titre: () => _texte(_titre),
        sousTitre: () => _texte(_sousTitre),
        auteur: () => _texte(_auteur),
        langue: RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$').hasMatch(langue)
            ? langue
            : _r.langue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.reglagesManuscritTitre),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l10n.reglagesManuscritObjectifs,
                style: theme.textTheme.titleSmall,
              ),
              _ChampNombre(
                cle: ClesManuscrit.champObjectifJour,
                controleur: _jour,
                libelle: l10n.reglagesManuscritObjectifJour,
              ),
              _ChampNombre(
                cle: ClesManuscrit.champObjectifTome,
                controleur: _tome,
                libelle: l10n.reglagesManuscritObjectifTome,
              ),
              const SizedBox(height: Espacements.l),
              Text(
                l10n.reglagesManuscritPageTitre,
                style: theme.textTheme.titleSmall,
              ),
              TextField(
                key: ClesManuscrit.champTitreLivre,
                controller: _titre,
                decoration: InputDecoration(
                  labelText: l10n.reglagesManuscritTitreLivre,
                  hintText: widget.titreParDefaut,
                ),
              ),
              TextField(
                controller: _sousTitre,
                decoration: InputDecoration(
                  labelText: l10n.reglagesManuscritSousTitre,
                ),
              ),
              TextField(
                key: ClesManuscrit.champAuteur,
                controller: _auteur,
                decoration: InputDecoration(
                  labelText: l10n.reglagesManuscritAuteur,
                ),
              ),
              TextField(
                controller: _langue,
                decoration: InputDecoration(
                  labelText: l10n.reglagesManuscritLangue,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.manuscritAnnuler),
        ),
        FilledButton(
          key: ClesManuscrit.enregistrer,
          onPressed: _valider,
          child: Text(l10n.manuscritEnregistrer),
        ),
      ],
    );
  }
}
