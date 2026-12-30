/// Reads one language's words of English Wiktionary, as wiktextract extracts
/// them and Kaikki publishes them (https://kaikki.org/dictionary/), a JSON
/// object a line. What every language has in common; plain Dart, for
/// `tool/wiktionary/build.dart`.
library;

import 'wiktionary_data.dart';

/// Give it every line with [add], then [build].
abstract class WiktionaryReader {
  /// The most examples kept for a sense, as for krdict.
  static const maxExamples = 3;

  /// The fewest words a subject has to be a tag: a lesson's worth. Most of
  /// Wiktionary's thousands of categories have fewer.
  static const minSubjectWords = 20;

  /// The words read, by the word and its reading.
  final words = <(String, String), KaikkiWord>{};

  /// Reads a line, into [words] when it has one of the language's.
  void add(String line);

  /// The names of the parts of speech that are tags, by Wiktionary's.
  Map<String, String> get partsOfSpeech;

  /// Wiktionary's categories for levels, the easiest first.
  List<String> get levels => const [];

  /// Whether the words with an example go before the rest
  /// ([WiktionaryRank]). A language that has a better order says it with
  /// [inOrder] instead.
  bool get examplesFirst => true;

  /// [words] in the order they have in the file, which is the order of those
  /// of one rank. By default as they were read.
  Iterable<KaikkiWord> inOrder(Iterable<KaikkiWord> words) => words;

  /// The tags of [sense] of its usage and region.
  Iterable<(WiktionaryTagKind, String name, String label)> usageOf(
    KaikkiSense sense,
  ) => const [];

  (WiktionaryHeader, List<WiktionaryEntry>) build({required String date}) {
    final sizes = <String, int>{};
    for (final word in words.values) {
      for (final subject in {for (final s in word.senses) ...s.subjects}) {
        sizes[subject] = (sizes[subject] ?? 0) + 1;
      }
    }
    const example = WiktionaryTag.withExample;
    final tags = <String, WiktionaryTag>{example.code: example};
    String tag(WiktionaryTagKind kind, String name, String label) {
      final code = '${kind.name}:$name';
      tags[code] ??= WiktionaryTag(code: code, kind: kind, label: label);
      return code;
    }

    final entries = [
      for (final word in inOrder(words.values))
        () {
          final level = levels.indexWhere(word.names.contains);
          return WiktionaryEntry(
            word: word.word,
            simplified: word.simplified,
            reading: word.reading,
            otherReading: word.otherReading,
            rank: level >= 0
                ? level
                : examplesFirst && word.senses.any((sense) => sense.hasExample)
                ? WiktionaryRank.withExample
                : WiktionaryRank.others,
            senses: [
              for (final sense in word.senses)
                WiktionarySense(
                  tags: [
                    if (level >= 0)
                      tag(
                        WiktionaryTagKind.level,
                        levels[level],
                        levels[level],
                      ),
                    if (sense.hasExample) example.code,
                    if (partsOfSpeech[sense.pos] case final label?)
                      tag(WiktionaryTagKind.partOfSpeech, sense.pos, label),
                    for (final (kind, name, label) in usageOf(sense))
                      tag(kind, name, label),
                    for (final subject in sense.subjects)
                      if (sizes[subject]! >= minSubjectWords)
                        tag(WiktionaryTagKind.subject, subject, subject),
                  ],
                  gloss: sense.gloss,
                  context: sense.context,
                  grammar: sense.grammar,
                  labelled: sense.labelled,
                  sound: sense.sound,
                  examples: sense.examples,
                ),
            ],
          );
        }(),
    ];
    return (
      WiktionaryHeader(
        date: date,
        entries: entries.length,
        tags: [...tags.values],
      ),
      entries,
    );
  }

  /// The places in [text], in characters rather than UTF-16 units, that
  /// Wiktionary emphasizes in an [example]. Those past its end are left out:
  /// a few are counted in some other text.
  static List<(int, int)> emphasis(Map<String, Object?> example, int length) =>
      [
        if (example['bold_text_offsets'] case final List<Object?> offsets)
          for (final offset in offsets)
            if (offset case [final int start, final int end]
                when start >= 0 && end > start && end <= length)
              (start, end),
      ];

  /// [text] with `**` around each of [places], joining those that touch
  /// (啱啱) and leaving out one that starts inside another.
  static String mark(String text, List<(int, int)> places) {
    final runes = text.runes.toList();
    final joined = <(int, int)>[];
    for (final (start, end) in places) {
      final last = joined.lastOrNull;
      if (last != null && start < last.$2) continue;
      if (last != null && start == last.$2) {
        joined.last = (last.$1, end);
      } else {
        joined.add((start, end));
      }
    }
    final marked = StringBuffer();
    var from = 0;
    for (final (start, end) in joined) {
      marked
        ..write(String.fromCharCodes(runes, from, start))
        ..write('**${String.fromCharCodes(runes, start, end)}**');
      from = end;
    }
    marked.write(String.fromCharCodes(runes, from));
    return marked.toString();
  }

  /// The gloss of a sense, [json], as Wiktionary shows it: with its labels
  /// and the words it goes with. Empty when that is the gloss alone.
  static String labelledGloss(Map<String, Object?> json) {
    final gloss = strings(json['glosses']).lastOrNull ?? '';
    final raw = strings(json['raw_glosses']).lastOrNull ?? '';
    return raw == gloss ? '' : raw;
  }

  /// The names of [json]'s categories. Kaikki's file of one language has
  /// objects with the name as `orig`, its raw data only the names.
  static Set<String> categories(Map<String, Object?> json) => {
    if (json['categories'] case final List<Object?> categories)
      for (final category in categories)
        if (category case final String name)
          name
        else if (category case {'name': final String name})
          '${category['orig'] ?? name}',
  };

  /// Those about a subject, which Wiktionary marks with the language's
  /// [code] (`fr:Foods`).
  static Set<String> subjects(Set<String> names, String code) => {
    for (final name in names)
      if (name.startsWith('$code:')) name.substring(code.length + 1),
  };

  static Iterable<Map<String, Object?>> maps(Object? json) => json is List
      ? json.whereType<Map<Object?, Object?>>().map((m) => m.cast())
      : const [];

  static List<String> strings(Object? json) =>
      json is List ? json.whereType<String>().toList() : const [];
}

/// A word as it is read, before its tags are known.
class KaikkiWord {
  final String word;
  final String reading;
  String simplified = '';
  String otherReading = '';

  /// Every category of it and its meanings.
  final names = <String>{};
  final senses = <KaikkiSense>[];

  KaikkiWord(this.word, this.reading);
}

/// A meaning as it is read.
class KaikkiSense {
  final String pos;
  final String gloss;
  final String context;
  final String grammar;
  final String labelled;
  final String sound;

  /// Wiktextract's tags, such as `colloquial`.
  final Set<String> tags;
  final Set<String> subjects;
  final List<WiktionaryExample> examples;

  KaikkiSense({
    required this.pos,
    required this.gloss,
    required this.context,
    this.grammar = '',
    this.labelled = '',
    this.sound = '',
    required this.tags,
    required this.subjects,
    required this.examples,
  });

  /// Whether a lesson gets an example of it, rather than only a note.
  bool get hasExample => examples.any((e) => e.text.contains('**'));
}
