import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'package:re_highlight/styles/atom-one-light.dart';

/// Coloration Markdown de l'éditeur, avec les wikilinks `[[…]]` en plus.
abstract final class ColorationMarkdown {
  static const String langage = 'markdown_univers';
  static const String classeLien = 'wikilink';

  /// Markdown standard + une règle prioritaire pour `[[…]]` et `![[…]]`.
  static final Mode mode = Mode(
    refs: langMarkdown.refs,
    name: 'Markdown (Projet Univers)',
    contains: <Mode>[
      Mode(scope: classeLien, begin: r'!?\[\[', end: r'\]\]'),
      // `contains` est typé `dynamic` dans re_highlight.
      ...(langMarkdown.contains as List<Mode>? ?? const <Mode>[]),
    ],
  );

  static CodeHighlightTheme theme(ThemeData theme) {
    final bool sombre = theme.brightness == Brightness.dark;
    return CodeHighlightTheme(
      languages: <String, CodeHighlightThemeMode>{
        langage: CodeHighlightThemeMode(mode: mode),
      },
      theme: <String, TextStyle>{
        ...(sombre ? atomOneDarkTheme : atomOneLightTheme),
        // Le fond du thème importé est remplacé par celui de l'appli.
        'root': TextStyle(color: theme.colorScheme.onSurface),
        classeLien: TextStyle(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      },
    );
  }
}
