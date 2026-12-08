import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import '../languages/language_support.dart';
import '../models/lesson.dart';
import '../models/vocab_item.dart';
import '../providers/app_provider.dart';

/// The readings of [vocab] as a lesson of [language] shows them
/// ([LanguageSupport.displayReading]: `xue2sheng5` is shown `xuésheng`).
List<String> _readingsShown(VocabItem vocab, String? language) {
  final support = LanguageSupport.of(language);
  return [
    for (final reading in vocab.readings)
      support.displayReading(reading, language ?? ''),
  ];
}

/// A word's reading and the other ways it is written, under the word: the
/// reading as a line of text, its alternatives split by a muted ` / `
/// (shéi / shuí), then one small tag per other form with each of its
/// variants (*Traditional:* 學生, *Traditional:* 臺灣 / 台灣). A screen
/// reader hears the alternatives joined by "or". Tapping a tag opens
/// [CharacterZoom]. Nothing is built when the word has neither.
class VocabForms extends StatelessWidget {
  const VocabForms({
    super.key,
    required this.vocab,
    this.language,
    this.alignment = WrapAlignment.center,
    this.readingStyle,
  });

  final VocabItem vocab;

  /// The language of the lesson, which says how the reading is shown
  /// (`LanguageSupport.displayReading`).
  final String? language;

  /// How the reading and the tags line up: centred on a card, at the start
  /// in a list.
  final WrapAlignment alignment;

  /// The reading's style; [TextTheme.titleMedium] by default.
  final TextStyle? readingStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readings = _readingsShown(vocab, language);
    // A kanji entry's on'yomi and kun'yomi are tags like its other forms.
    final forms = [
      ...vocab.otherForms,
      for (final reading in vocab.kanjiReadings)
        (label: reading.label, forms: reading.readings),
    ];
    if (readings.isEmpty && forms.isEmpty) return const SizedBox.shrink();
    final muted = theme.colorScheme.onSurfaceVariant;
    // Alternatives one after another, split by a muted slash.
    List<TextSpan> alternatives(List<String> variants, TextStyle? style) => [
      for (final (i, variant) in variants.indexed) ...[
        if (i > 0)
          TextSpan(
            text: VocabItem.variantsSeparator,
            style: style?.copyWith(color: muted.withValues(alpha: 0.6)),
          ),
        TextSpan(text: variant, style: style),
      ],
    ];
    final readingTextStyle = (readingStyle ?? theme.textTheme.titleMedium)
        ?.copyWith(color: muted);
    final textAlign = switch (alignment) {
      WrapAlignment.center => TextAlign.center,
      WrapAlignment.end => TextAlign.end,
      _ => TextAlign.start,
    };
    return Column(
      crossAxisAlignment: switch (alignment) {
        WrapAlignment.center => CrossAxisAlignment.center,
        WrapAlignment.end => CrossAxisAlignment.end,
        _ => CrossAxisAlignment.start,
      },
      mainAxisSize: MainAxisSize.min,
      children: [
        if (readings.isNotEmpty)
          Text.rich(
            TextSpan(children: alternatives(readings, readingTextStyle)),
            key: const ValueKey('vocab-reading'),
            semanticsLabel: readings.length > 1
                ? 'Read as ${readings.join(' or ')}'
                : null,
            textAlign: textAlign,
          ),
        if (forms.isNotEmpty)
          Padding(
            key: const ValueKey('vocab-other-forms'),
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Wrap(
              alignment: alignment,
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final other in forms)
                  Material(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: CharacterZoom.canZoom(vocab, language: language)
                          ? () => CharacterZoom.show(
                              context,
                              vocab,
                              language: language,
                            )
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${other.label}: ',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: muted,
                                ),
                              ),
                              ...alternatives(
                                other.forms,
                                theme.textTheme.titleMedium,
                              ),
                            ],
                          ),
                          semanticsLabel: other.forms.length > 1
                              ? '${other.label}: ${other.forms.join(' or ')}'
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The word's Han characters drawn large in a dialog, to see the strokes:
/// the word and its other forms (simplified, traditional, Hanja) that are
/// written in Han characters, each variant of a form drawn on its own under
/// the form's label (臺灣 and 台灣, both *Traditional*). A Hangul word is
/// left out, so a Korean word shows its Hanja, or the word itself when `ko:`
/// is already in Hanja.
/// Pinch or scroll to zoom further.
/// The dialog is as wide as its characters, up to 440 pixels, and wraps
/// the forms onto more rows past that.
class CharacterZoom extends StatelessWidget {
  const CharacterZoom({super.key, required this.vocab, this.language});

  final VocabItem vocab;

  /// The language of the lesson, which says how the reading in the heading
  /// is shown (`LanguageSupport.displayReading`).
  final String? language;

  static final _han = RegExp(r'\p{Script=Han}', unicode: true);

  /// The forms of [vocab] that have Han characters, the word first and
  /// unlabelled, then each variant of its other forms with its form's label.
  /// In a Japanese lesson ([language]), only the kanji of each form are
  /// drawn, each apart: 食べる is zoomed as 食, and 落ち着く as 落 and 着.
  /// The kana are what the learner can read already, and are in the
  /// heading with the word.
  static List<({String label, String form})> zoomForms(
    VocabItem vocab, {
    String? language,
  }) {
    final japanese = Lesson.languageKeyOf(language ?? '') == 'ja';
    final seen = <String>{};
    return [
      for (final f in [
        (label: '', form: vocab.targetWord.trim()),
        for (final other in vocab.otherForms)
          for (final form in other.forms) (label: other.label, form: form),
      ])
        if (_han.hasMatch(f.form))
          if (japanese ? _kanjiOf(f.form) : f.form case final form
              when seen.add(form))
            (label: f.label, form: form),
    ];
  }

  /// The kanji of [form], each apart: 落ち着く is `落 着`.
  static String _kanjiOf(String form) =>
      form.characters.where((character) => _han.hasMatch(character)).join(' ');

  /// Whether [vocab] has Han characters to zoom into, in the word or in
  /// another form of it.
  static bool canZoom(VocabItem vocab, {String? language}) =>
      zoomForms(vocab, language: language).isNotEmpty;

  static Future<void> show(
    BuildContext context,
    VocabItem vocab, {
    String? language,
  }) => showDialog<void>(
    context: context,
    builder: (_) => CharacterZoom(vocab: vocab, language: language),
  );

  /// Wraps [child] (the word as shown) so that tapping it opens the zoom,
  /// when [canZoom]; otherwise returns [child] as it is.
  static Widget tappable({
    required BuildContext context,
    required VocabItem vocab,
    required Widget child,
    String? language,
  }) {
    if (!canZoom(vocab, language: language)) return child;
    return Tooltip(
      message: 'Zoom characters',
      child: InkWell(
        key: const ValueKey('vocab-zoom-word'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => show(context, vocab, language: language),
        child: child,
      ),
    );
  }

  /// The kanji entries of the library ([VocabItem.isKanjiEntry]) for the
  /// characters of [forms], in the lesson's language, each once and in the
  /// order the characters come: what the zoom shows under the characters.
  /// [vocab] itself is left out, as its card already shows it. Empty with
  /// no library to look in (a dialog opened outside the app's provider).
  List<VocabItem> _kanjiEntries(
    BuildContext context,
    List<({String label, String form})> forms,
  ) {
    final AppProvider provider;
    try {
      provider = Provider.of<AppProvider>(context, listen: false);
    } on ProviderNotFoundException {
      return const [];
    }
    final languageKey = Lesson.languageKeyOf(language ?? '');
    final seen = <String>{};
    return [
      for (final f in forms)
        for (final character in f.form.characters)
          if (_han.hasMatch(character) && seen.add(character))
            if (provider.kanjiEntryFor(character, languageKey) case final entry?
                when entry.id != vocab.id)
              entry,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final word = vocab.targetWord.trim();
    final forms = zoomForms(vocab, language: language);
    final kanji = _kanjiEntries(context, forms);
    final muted = theme.colorScheme.onSurfaceVariant;
    final readingStyle = theme.textTheme.bodyMedium?.copyWith(color: muted);
    // The heading says what the characters read as: the reading, and the
    // word when it is not drawn below (a Hangul word with its Hanja).
    final heading = {
      if (forms.every((f) => f.form != word)) word,
      _readingsShown(vocab, language).join(VocabItem.variantsSeparator),
    }.where((text) => text.isNotEmpty).join(' · ');
    return Dialog(
      key: const ValueKey('character-zoom'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 8, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      heading,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Flexible(
                child: InteractiveViewer(
                  maxScale: 6,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(right: 16),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 24,
                      runSpacing: 16,
                      children: [
                        for (final f in forms)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                f.form,
                                style: theme.textTheme.displayLarge?.copyWith(
                                  fontSize: 96,
                                  height: 1.2,
                                  color: f.label.isEmpty
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                              ),
                              if (f.label.isNotEmpty)
                                Text(
                                  f.label,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Each kanji of the library in these characters: its meaning
              // and readings, as its own card's back has them.
              for (final entry in kanji)
                Padding(
                  key: ValueKey('zoom-kanji-${entry.targetWord.trim()}'),
                  padding: const EdgeInsets.only(top: 8, right: 16),
                  // A node of its own, so a screen reader reads it.
                  child: Semantics(
                    container: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${entry.targetWord.trim()}  ',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              TextSpan(
                                text: entry.translation,
                                style: theme.textTheme.bodyLarge,
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                        // The readings on a line of their own, half a line
                        // under the kanji and its meaning.
                        if (entry.kanjiReadings.isNotEmpty)
                          Padding(
                            padding: EdgeInsets.only(
                              top: (readingStyle?.fontSize ?? 14) / 2,
                            ),
                            child: Text(
                              [
                                for (final reading in entry.kanjiReadings)
                                  '${reading.label} '
                                      '${reading.readings.join(VocabItem.variantsSeparator)}',
                              ].join('  '),
                              style: readingStyle,
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
