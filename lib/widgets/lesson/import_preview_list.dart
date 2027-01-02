/// The words of a typed or pasted lesson on the import screen (its Words
/// tab on a phone, beside the editor on a wider window): what they are, by
/// section, which are new and which are words already in the app, and what
/// may be wrong with them.
library;

import 'package:material_ui/material_ui.dart';

import '../../languages/language_support.dart';
import '../../models/lesson.dart';
import '../../models/sentence.dart';
import '../../models/srs_card.dart';
import '../../models/vocab_item.dart';
import '../../services/yaml_parser_service.dart';
import '../emphasis_text.dart';

/// [preview]'s lesson as one page that scrolls: [leading] (the screen's
/// banners), a summary of the words, then the words under their sections,
/// each with its forms, readings, examples and cards. On a phone this keeps
/// the summary from taking the screen from the words, as a fixed card
/// above the list did.
class ImportPreviewList extends StatelessWidget {
  const ImportPreviewList({
    super.key,
    required this.preview,
    required this.savedWords,
    this.withoutCloze = const {},
    this.fillPlaceOf,
    this.onChangeMeaning,
    this.leading = const [],
  });

  final YamlParseResult preview;

  /// The saved words the preview's words are, by the preview word's id:
  /// the import links to them rather than adds them, and they keep their
  /// progress and cards.
  final Map<String, VocabItem> savedWords;

  /// The ids of the new words the import turns the cloze card off for
  /// (`AppProvider.newWordsWithoutCloze`).
  final Set<String> withoutCloze;

  /// For a word a dictionary filled in, which of the dictionary's meanings it
  /// has, from 1, and how many there are; null for any other word.
  final (int, int)? Function(VocabItem vocab)? fillPlaceOf;

  /// Picks another of those meanings.
  final void Function(VocabItem vocab)? onChangeMeaning;

  /// Shown first, scrolling with the rest.
  final List<Widget> leading;

  @override
  Widget build(BuildContext context) {
    final lesson = preview.lesson;
    final sections = importPreviewSections(lesson);
    final sentences = {
      for (final sentence in preview.sentences) sentence.id: sentence,
    };
    return ListView(
      key: const ValueKey('import-preview-list'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        ...leading,
        _Summary(preview: preview, sections: sections, savedWords: savedWords),
        for (final section in sections) ...[
          _SectionHeader(name: section.name, count: section.words.length),
          for (final vocab in section.words)
            _WordRow(
              lesson: lesson,
              vocab: vocab,
              sentences: [for (final id in vocab.sentenceIds) ?sentences[id]],
              saved: savedWords[vocab.id],
              withoutCloze: withoutCloze.contains(vocab.id),
              fillPlace: fillPlaceOf?.call(vocab),
              onChangeMeaning: onChangeMeaning,
            ),
        ],
      ],
    );
  }
}

/// [lesson]'s words grouped by section, in the order the sections first
/// appear in the lesson.
List<({String name, List<VocabItem> words})> importPreviewSections(
  Lesson lesson,
) {
  final sections = <String, List<VocabItem>>{};
  final support = LanguageSupport.of(lesson.targetLanguage);
  for (final vocab in lesson.vocabularies) {
    final path = vocab.effectiveSectionPath;
    final name = path.isEmpty
        ? 'Words'
        : path.map((n) => _capitalized(support.sectionTitle(n))).join(' › ');
    (sections[name] ??= []).add(vocab);
  }
  return [
    for (final MapEntry(key: name, value: words) in sections.entries)
      (name: name, words: words),
  ];
}

/// What may be wrong with [lesson]'s words, one line each: words with no
/// meaning, and words listed more than once, which share one set of cards.
List<String> importPreviewWarnings(Lesson lesson) {
  final warnings = <String>[];
  final noMeaning = [
    for (final vocab in lesson.vocabularies)
      if (vocab.translation.trim().isEmpty) vocab.targetWord,
  ];
  if (noMeaning.isNotEmpty) {
    warnings.add(
      '${_count(noMeaning.length, 'word has', 'words have')} no meaning: '
      '${noMeaning.join(', ')}.',
    );
  }
  if (misplacedKanjiReadingsWarning([lesson]) case final warning?) {
    warnings.add(warning);
  }
  final times = <String, int>{};
  final wordOf = <String, String>{};
  for (final vocab in lesson.vocabularies) {
    times[vocab.id] = (times[vocab.id] ?? 0) + 1;
    wordOf[vocab.id] = vocab.targetWord;
  }
  final repeated = [
    for (final MapEntry(key: id, value: count) in times.entries)
      if (count > 1) wordOf[id]!,
  ];
  if (repeated.isNotEmpty) {
    warnings.add(
      'Listed more than once, sharing one set of cards: '
      '${repeated.join(', ')}.',
    );
  }
  return warnings;
}

/// Says which words of [lessons] have an on'yomi or kun'yomi though they
/// aren't in a kanji section of their lesson's language, where alone those
/// are studied: a word's reading is its `reading:`. Null when there are none.
String? misplacedKanjiReadingsWarning(Iterable<Lesson> lessons) {
  final misplaced = {
    for (final lesson in lessons)
      for (final vocab in lesson.vocabularies)
        if (!vocab.isKanjiEntryIn(LanguageSupport.of(lesson.targetLanguage)) &&
            vocab.kanjiReadings.isNotEmpty)
          vocab.targetWord,
  };
  if (misplaced.isEmpty) return null;
  return 'On\'yomi or kun\'yomi outside a kanji section: '
      '${misplaced.join(', ')}. Imported as words, not kanji: these readings '
      'are shown, but no card asks for them. Write a word\'s reading as '
      'reading:, or list a kanji under kanji:.';
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.preview,
    required this.sections,
    required this.savedWords,
  });

  final YamlParseResult preview;
  final List<({String name, List<VocabItem> words})> sections;
  final Map<String, VocabItem> savedWords;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lesson = preview.lesson;
    final words = lesson.vocabularies;
    final saved = words.where((v) => savedWords.containsKey(v.id)).length;
    final warnings = importPreviewWarnings(lesson);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Card(
      key: const ValueKey('import-preview-summary'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lesson.displayTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (lesson.effectiveUnitTitle case final unit?) ...[
              const SizedBox(height: 2),
              Text(
                unit,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              // The lesson's language, and that of its meanings when it
              // names one (#352).
              '${lesson.directionLabel(toNative: true)} · '
              '${_count(words.length, 'word', 'words')} · '
              '${_count(preview.sentences.length, 'example sentence', 'example sentences')}',
              key: const ValueKey('preview-languages'),
              style: muted,
            ),
            if (words.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _CountBadge(
                    key: const ValueKey('import-preview-new'),
                    icon: Icons.add_circle_outline,
                    label: '${words.length - saved} new',
                    color: scheme.primary,
                  ),
                  _CountBadge(
                    key: const ValueKey('import-preview-saved'),
                    icon: Icons.check_circle_outline,
                    label: '$saved already in the app',
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (saved > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Words already in the app keep their progress.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                [
                  for (final section in sections)
                    '${section.name} ${section.words.length}',
                ].join(' · '),
                key: const ValueKey('import-preview-sections'),
                style: muted,
              ),
            ],
            for (final (index, warning) in warnings.indexed) ...[
              const SizedBox(height: 10),
              Row(
                key: ValueKey('import-preview-warning-$index'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: scheme.tertiary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      warning,
                      style: TextStyle(color: scheme.tertiary),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A count with its icon, such as "5 new".
class _CountBadge extends StatelessWidget {
  const _CountBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
        ),
      ),
    ],
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.name, required this.count});

  final String name;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
      child: Text(
        '$name · $count',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// One word: its word, reading and meaning, whether it is new, its other
/// forms, readings, examples and the cards it gets.
class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.lesson,
    required this.vocab,
    required this.sentences,
    required this.saved,
    required this.withoutCloze,
    this.fillPlace,
    this.onChangeMeaning,
  });

  final Lesson lesson;
  final VocabItem vocab;
  final List<Sentence> sentences;

  /// The saved word this one is, if any: its cards are kept.
  final VocabItem? saved;

  /// Whether it comes in with its cloze card off, and so studied from the
  /// word to its meaning.
  final bool withoutCloze;

  /// [ImportPreviewList.fillPlaceOf] this word.
  final (int, int)? fillPlace;
  final void Function(VocabItem vocab)? onChangeMeaning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final meaning = vocab.translation.trim();
    // The reading, or for a word in kana, the kanji it is written in.
    final aside = vocab.reading.trim().isNotEmpty
        ? vocab.reading.trim()
        : vocab.otherForms.firstOrNull?.forms.first ?? '';
    // A saved word keeps its cards, and gets the reading cards the lesson
    // turns on that it lacks; a new word gets the lesson's.
    final directions = {
      for (final card in (saved ?? vocab).cards)
        if (card.isEnabled) card.direction,
      if (saved != null)
        for (final card in vocab.shared.readingCards.values)
          if (card.isEnabled) card.direction,
    };
    if (withoutCloze) {
      directions
        ..remove(CardDirection.nativeToTarget)
        ..add(CardDirection.targetToNative);
    }
    final cards = [
      for (final direction in CardDirection.values)
        if (directions.contains(direction)) lesson.cardLabel(direction),
    ];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: vocab.targetWord,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            if (aside.isNotEmpty)
                              TextSpan(text: '  $aside', style: muted),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        meaning.isEmpty ? 'No meaning' : vocab.translation,
                        style: meaning.isEmpty
                            ? TextStyle(color: scheme.tertiary)
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatusBadge(saved: saved != null),
              ],
            ),
            if (fillPlace case (final place, final count) when count > 1)
              TextButton(
                key: ValueKey('change-meaning-${vocab.targetWord}'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () => onChangeMeaning?.call(vocab),
                child: Text('Change meaning ($place of $count)'),
              ),
            const SizedBox(height: 4),
            for (final form in vocab.otherForms)
              _Detail(label: form.label, text: form.forms.join(', ')),
            for (final reading in vocab.kanjiReadings)
              _Detail(label: reading.label, text: reading.readings.join(', ')),
            for (final sentence in sentences)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EmphasisText(vocab.targetTextFor(sentence)),
                    EmphasisText(
                      vocab.translationTextFor(sentence),
                      style: muted,
                    ),
                  ],
                ),
              ),
            if (sentences.isEmpty &&
                !vocab.isKanjiEntryIn(
                  LanguageSupport.of(lesson.targetLanguage),
                ))
              const _Detail(label: 'Examples', text: 'None'),
            _Detail(
              label: cards.length == 1 ? 'Card' : 'Cards',
              text: cards.isEmpty ? 'None' : cards.join(', '),
            ),
          ],
        ),
      ),
    );
  }
}

/// New, or already in the app.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.saved});

  final bool saved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: saved ? scheme.surfaceContainerHighest : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        saved ? 'In app' : 'New',
        style: theme.textTheme.labelMedium?.copyWith(
          color: saved ? scheme.onSurfaceVariant : scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

/// A labelled detail of an open word, such as "Kanji: 寿司".
class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, right: 8),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextSpan(text: text),
          ],
        ),
      ),
    );
  }
}

String _capitalized(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

String _count(int count, String one, String many) =>
    count == 1 ? '1 $one' : '$count $many';
