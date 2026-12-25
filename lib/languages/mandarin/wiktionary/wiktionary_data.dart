/// English Wiktionary's Mandarin words as the app keeps them: a gzipped
/// text file laid out as every dictionary's ([DictionaryFile]), made from
/// Kaikki's extract of Wiktionary by `tool/wiktionary/build.dart`
/// (`WiktionaryJson`) and downloaded by the app (`WiktionaryStore`). Plain
/// Dart, since the tool runs without Flutter.
library;

import 'dart:convert';

import '../../../services/dictionary/dictionary_file.dart';

/// The kinds of tag a sense has, in the order the tag page lists them.
enum WiktionaryTagKind {
  level('Level (old HSK)'),
  example('Example sentence'),
  partOfSpeech('Part of speech'),
  subject('Subject'),
  usage('Usage'),
  region('Region');

  /// Its heading on the tag page.
  final String label;

  const WiktionaryTagKind(this.label);
}

/// A tag of Wiktionary's senses, such as `subject:Foods`.
class WiktionaryTag implements DictionaryTag {
  /// The kind, a colon and the name Wiktionary or wiktextract has for it.
  @override
  final String code;
  final WiktionaryTagKind kind;
  @override
  final String label;

  const WiktionaryTag({
    required this.code,
    required this.kind,
    required this.label,
  });

  @override
  int get kindIndex => kind.index;

  /// A meaning with an example, the app's own tag: the biggest ones, such as
  /// nouns and chengyu, only fit in a folder of lessons once narrowed down.
  static const withExample = WiktionaryTag(
    code: 'example:any',
    kind: WiktionaryTagKind.example,
    label: 'with an example sentence',
  );
}

/// An example phrase or sentence of a meaning, written by Wiktionary's
/// editors: quotations from published works are left out, as they keep
/// their own copyright.
class WiktionaryExample {
  /// With the word in `**`, as lessons mark it.
  final String traditional;

  /// The same in simplified characters, or empty when it is the same.
  final String simplified;
  final String pinyin;
  final String english;

  const WiktionaryExample({
    required this.traditional,
    required this.simplified,
    required this.pinyin,
    required this.english,
  });
}

/// One meaning of an entry.
class WiktionarySense {
  /// The codes of its tags.
  final List<String> tags;
  final String gloss;

  /// The wider meaning Wiktionary lists it under (`to hit; to strike` for
  /// *to play (a percussion instrument)*), or empty.
  final String context;
  final List<WiktionaryExample> examples;

  const WiktionarySense({
    required this.tags,
    required this.gloss,
    this.context = '',
    this.examples = const [],
  });
}

/// A word in one reading: 行 *xíng* and 行 *háng* are two.
class WiktionaryEntry {
  final String traditional;

  /// Its simplified form, or empty when it is the same.
  final String simplified;
  final String pinyin;

  /// The reading in Taiwan, or empty when it is the same.
  final String taiwanPinyin;

  /// How early learners are likely to need it ([WiktionaryRank]).
  final int rank;
  final List<WiktionarySense> senses;

  const WiktionaryEntry({
    required this.traditional,
    required this.simplified,
    required this.pinyin,
    required this.taiwanPinyin,
    required this.rank,
    required this.senses,
  });
}

/// How early learners are likely to need a word: Wiktionary has no
/// frequencies, only the old HSK's levels on a few thousand words. After
/// those come the words Wiktionary's editors wrote an example for, then the
/// rest.
abstract final class WiktionaryRank {
  static const withExample = 4;
  static const others = 5;

  /// Where a word of [rank] goes, lower first, when the meaning found is its
  /// first or a [laterSense]: the levels are of the word, not of a meaning.
  static int order(int rank, {required bool laterSense}) =>
      rank * 2 + (laterSense ? 1 : 0);
}

/// The first line of the file: which extract it is, and its tags.
class WiktionaryHeader {
  /// The version of the file's format. A file of another is not read.
  static const format = 1;

  /// The date Kaikki made its extract, `2026-10-30`.
  final String date;
  final int entries;
  final List<WiktionaryTag> tags;

  const WiktionaryHeader({
    required this.date,
    required this.entries,
    required this.tags,
  });
}

/// Reads and writes the file. An entry is `[traditional, simplified,
/// pinyin, taiwanPinyin, rank, sense…]`, and a sense `[[tags], gloss,
/// context?, example…]`, with each tag by its place in the header.
abstract final class WiktionaryFormat {
  static Iterable<String> encode(
    WiktionaryHeader header,
    List<WiktionaryEntry> entries,
  ) sync* {
    final codes = {
      for (final (index, tag) in header.tags.indexed) tag.code: index,
    };
    yield jsonEncode({
      'format': WiktionaryHeader.format,
      'date': header.date,
      'entries': entries.length,
      'tags': [
        for (final tag in header.tags) [tag.code, tag.kind.name, tag.label],
      ],
    });
    yield* DictionaryFile.encodeRows([
      for (final entry in entries)
        [
          entry.traditional,
          entry.simplified,
          entry.pinyin,
          entry.taiwanPinyin,
          entry.rank,
          for (final sense in entry.senses)
            [
              [for (final tag in sense.tags) codes[tag]!],
              sense.gloss,
              if (sense.context.isNotEmpty) sense.context,
              // Lists, where the context is a string.
              for (final example in sense.examples)
                [
                  example.traditional,
                  example.simplified,
                  example.pinyin,
                  example.english,
                ],
            ],
        ],
    ]);
  }

  /// Throws a [FormatException] for a file of another format.
  static WiktionaryHeader header(String line) {
    final json = jsonDecode(line);
    if (json is! Map || json['format'] != WiktionaryHeader.format) {
      throw const FormatException('Not a Wiktionary file this version reads.');
    }
    return WiktionaryHeader(
      date: json['date'] as String,
      entries: json['entries'] as int,
      tags: [
        for (final tag in json['tags'] as List)
          if (tag case [String code, String kind, String label])
            WiktionaryTag(
              code: code,
              kind: WiktionaryTagKind.values.byName(kind),
              label: label,
            ),
      ],
    );
  }

  static int rank(List<Object?> row) => row[4]! as int;

  /// The places of the tags of each sense of [row].
  static Iterable<List<int>> senseTags(List<Object?> row) =>
      row.skip(5).map((sense) => ((sense! as List).first as List).cast<int>());

  static WiktionaryEntry entry(List<Object?> row, List<WiktionaryTag> tags) =>
      WiktionaryEntry(
        traditional: row[0]! as String,
        simplified: row[1]! as String,
        pinyin: row[2]! as String,
        taiwanPinyin: row[3]! as String,
        rank: rank(row),
        senses: [
          for (final sense in row.skip(5).cast<List<Object?>>())
            WiktionarySense(
              tags: [for (final tag in sense.first! as List) tags[tag].code],
              gloss: sense[1]! as String,
              context: sense.skip(2).whereType<String>().firstOrNull ?? '',
              examples: [
                for (final example in sense.skip(2).whereType<List<Object?>>())
                  WiktionaryExample(
                    traditional: example[0]! as String,
                    simplified: example[1]! as String,
                    pinyin: example[2]! as String,
                    english: example[3]! as String,
                  ),
              ],
            ),
        ],
      );
}
