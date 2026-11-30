import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/calendriers/presentation/champ_date.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';

/// Saisie d'un champ du schéma, choisie selon son [TypeChamp].
///
/// Le widget ne réécrit la valeur que si l'utilisateur la modifie : une
/// valeur jamais touchée reste exactement celle du fichier. Une valeur
/// dont la forme ne correspond pas au type (liste dans un champ texte,
/// table imbriquée…) est affichée en lecture seule plutôt que convertie.
class ChampFormulaire extends StatefulWidget {
  const new({
    required this.definition,
    required this.valeur,
    required this.surChangement,
    super.key,
  });

  final DefinitionChamp definition;
  final Object? valeur;
  final ValueChanged<Object?> surChangement;

  /// Vrai si [valeur] peut être éditée par un champ de type [type] sans
  /// perte.
  static bool estEditable(TypeChamp type, Object? valeur) => switch (type) {
    _ when valeur == null => true,
    TypeChamp.texte ||
    TypeChamp.texteLong ||
    TypeChamp.nombre ||
    TypeChamp.lien => valeur is String || valeur is num,
    TypeChamp.choix => valeur is String,
    TypeChamp.liste || TypeChamp.listeLiens =>
      valeur is String ||
          (valeur is List<Object?> &&
              valeur.every((Object? e) => e is String || e is num)),
    // « Il y a 800 ans » n'est pas une date : lecture seule, pas perdue.
    TypeChamp.date => DateUnivers.depuisYaml(valeur) != null,
  };

  /// Texte affiché dans le champ pour [valeur].
  static String texteDe(TypeChamp type, Object? valeur) => switch (valeur) {
    null => '',
    final List<Object?> l =>
      l
          .map(
            (Object? e) =>
                type == TypeChamp.listeLiens ? Wikilien.contenu('$e') : '$e',
          )
          .join(', '),
    final String s
        when type == TypeChamp.lien || type == TypeChamp.listeLiens =>
      Wikilien.contenu(s),
    _ => '$valeur',
  };

  /// Valeur YAML pour le [texte] saisi.
  static Object? valeurDe(TypeChamp type, String texte) {
    final String t = texte.trim();
    List<String> elements() => <String>[
      for (final String e in t.split(','))
        if (e.trim().isNotEmpty) e.trim(),
    ];
    return switch (type) {
      _ when t.isEmpty => null,
      TypeChamp.texte || TypeChamp.texteLong || TypeChamp.choix => texte,
      // Nombre si possible, sinon le texte (« environ 300 ») est gardé.
      TypeChamp.nombre => num.tryParse(t.replaceAll(',', '.')) ?? t,
      TypeChamp.lien => Wikilien.envelopper(t),
      TypeChamp.liste => elements(),
      TypeChamp.listeLiens => <String>[
        for (final String e in elements()) Wikilien.envelopper(e),
      ],
      TypeChamp.date => DateUnivers.depuisYaml(t)?.versYaml() ?? texte,
    };
  }

  @override
  State<ChampFormulaire> createState() => _ChampFormulaireState();
}

class _ChampFormulaireState extends State<ChampFormulaire> {
  late final TextEditingController _controleur = TextEditingController(
    text: ChampFormulaire.texteDe(widget.definition.type, widget.valeur),
  );

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DefinitionChamp d = widget.definition;
    final String libelle = ApparenceFiche.libelleChamp(l10n, d);

    if (!ChampFormulaire.estEditable(d.type, widget.valeur)) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: libelle,
          helperText: l10n.ficheValeurNonModifiable,
        ),
        child: SelectableText('${widget.valeur}'),
      );
    }

    if (d.type == TypeChamp.date) {
      return ChampDate(
        libelle: libelle,
        valeur: widget.valeur,
        surChangement: widget.surChangement,
      );
    }

    if (d.type == TypeChamp.choix) {
      final String? actuelle = widget.valeur as String?;
      final List<String> options = <String>[
        ...d.options,
        // Valeur écrite à la main hors des options : elle reste choisie.
        if (actuelle != null && !d.options.contains(actuelle)) actuelle,
      ];
      return DropdownButtonFormField<String>(
        initialValue: actuelle,
        decoration: InputDecoration(labelText: libelle),
        items: <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(child: Text(l10n.ficheAucun)),
          for (final String o in options)
            DropdownMenuItem<String>(
              value: o,
              child: Text(
                d.estPersonnalise ? o : ApparenceFiche.libelleOption(l10n, o),
              ),
            ),
        ],
        onChanged: widget.surChangement,
      );
    }

    final bool long = d.type == TypeChamp.texteLong;
    return TextFormField(
      controller: _controleur,
      minLines: long ? 2 : 1,
      maxLines: long ? 8 : 1,
      keyboardType: switch (d.type) {
        TypeChamp.nombre => const TextInputType.numberWithOptions(
          decimal: true,
        ),
        TypeChamp.texteLong => TextInputType.multiline,
        _ => TextInputType.text,
      },
      decoration: InputDecoration(
        labelText: libelle,
        helperText: switch (d.type) {
          TypeChamp.lien => l10n.ficheLienAide,
          TypeChamp.listeLiens || TypeChamp.liste => l10n.ficheLiensAide,
          _ => null,
        },
        prefixIcon: switch (d.type) {
          TypeChamp.lien || TypeChamp.listeLiens => const Icon(Icons.link),
          _ => null,
        },
      ),
      onChanged: (String texte) =>
          widget.surChangement(ChampFormulaire.valeurDe(d.type, texte)),
    );
  }
}
