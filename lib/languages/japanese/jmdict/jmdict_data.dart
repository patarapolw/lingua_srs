/// JMdict as the app keeps it: a gzipped text file, made from JMdict's XML
/// by `tool/jmdict/build.dart` ([JmdictXml]) and downloaded by the app
/// (`JmdictStore`). Plain Dart, since the tool runs without Flutter.
library;

import 'dart:convert';
import 'dart:typed_data';

/// The kinds of tag a sense has, in the order the tag page lists them.
enum JmdictTagKind {
  commonness('How common'),
  partOfSpeech('Part of speech'),
  subject('Subject'),
  usage('Usage'),
  dialect('Dialect');

  /// Its heading on the tag page.
  final String label;

  const JmdictTagKind(this.label);
}

/// A tag of JMdict's senses, such as `food` (*food, cooking*).
class JmdictTag {
  /// JMdict's own code for it (`v5k`), or one of [JmdictTag.common],
  /// [JmdictTag.anyVerb] and [JmdictTag.anyAdjective].
  final String code;
  final JmdictTagKind kind;

  /// What it means, as JMdict describes it.
  final String label;

  const JmdictTag({
    required this.code,
    required this.kind,
    required this.label,
  });

  /// Words JMdict marks as common; its other marks only order the words.
  static const common = JmdictTag(
    code: 'common',
    kind: JmdictTagKind.commonness,
    label: 'common words',
  );

  /// Every kind of verb, which JMdict only has by conjugation. Not する
  /// nouns (`vs`), which are nouns.
  static const anyVerb = JmdictTag(
    code: 'any-verb',
    kind: JmdictTagKind.partOfSpeech,
    label: 'verb (any)',
  );

  /// い- and な-adjectives, and the rarer kinds.
  static const anyAdjective = JmdictTag(
    code: 'any-adjective',
    kind: JmdictTagKind.partOfSpeech,
    label: 'adjective (any)',
  );

  static final _verb = RegExp(r'^v(1|2|4|5|k$|n$|r$|z$|s-|-unspec)');

  /// Whether the part of speech [code] is a verb's, conjugated as one.
  static bool isVerb(String code) => _verb.hasMatch(code);

  /// Whether the part of speech [code] is an adjective's. A noun that can
  /// go before another with の (`adj-no`) or alone (`adj-f`, `adj-pn`)
  /// isn't one here.
  static bool isAdjective(String code) =>
      const {'adj-i', 'adj-ix', 'adj-na', 'adj-t'}.contains(code);
}

/// One meaning of an entry: the codes of its tags, its English meanings and
/// its example sentences.
class JmdictSense {
  final List<String> tags;
  final List<String> glosses;
  final List<JmdictExample> examples;

  const JmdictSense({
    required this.tags,
    required this.glosses,
    this.examples = const [],
  });
}

/// An example sentence of a meaning, from the Tatoeba Project, which JMdict
/// links to the meaning it uses (CC BY 2.0 FR; [JmdictExample.url] names
/// its author).
class JmdictExample {
  /// Tatoeba's number for the Japanese sentence.
  final int tatoeba;

  /// The word as the sentence writes it, conjugated or not: `食べた`.
  final String word;
  final String japanese;
  final String english;

  const JmdictExample({
    required this.tatoeba,
    required this.word,
    required this.japanese,
    required this.english,
  });

  /// The sentence's page on Tatoeba, which names who wrote it.
  String get url => 'https://tatoeba.org/en/sentences/show/$tatoeba';
}

/// A word of JMdict, in the one way of writing and reading it that a lesson
/// gives.
class JmdictEntry {
  /// JMdict's number for it, which stays the same between versions.
  final int id;

  /// The word in kanji, or empty when it is written in kana only.
  final String kanji;
  final String kana;

  /// How common it is, lower first ([JmdictRank]).
  final int rank;
  final List<JmdictSense> senses;

  const JmdictEntry({
    required this.id,
    required this.kanji,
    required this.kana,
    required this.rank,
    required this.senses,
  });

  bool get isCommon => rank < JmdictRank.uncommon;
}

/// How common a word is, from JMdict's priority marks. First the common
/// words that are in the vocabulary book *Ichimango goi bunruishuu*
/// (`ichi1`), then its other common words, many of them newspaper words
/// (安保), then others with a mark, then the rest. In each, by newspaper
/// frequency (`nf01` for the first 500 words, to `nf48`).
abstract final class JmdictRank {
  static const otherCommon = 50;
  static const uncommon = 100;
  static const unmarked = 150;

  /// What JMdict counts as a common word.
  static const _common = {'news1', 'ichi1', 'spec1', 'spec2', 'gai1'};

  static int of(Iterable<String> marks) {
    if (marks.isEmpty) return unmarked;
    var frequency = 49;
    for (final mark in marks) {
      if (!mark.startsWith('nf')) continue;
      final band = int.tryParse(mark.substring(2));
      if (band != null && band < frequency) frequency = band;
    }
    final group = marks.contains('ichi1')
        ? 0
        : marks.any(_common.contains)
        ? otherCommon
        : uncommon;
    return group + frequency;
  }

  /// Where a word of [rank] goes, lower first, when the meaning found is its
  /// first or a [laterSense]. The marks are of the word, not of a meaning:
  /// 爆弾 is a common word, but not as food. So such a word goes after the
  /// others that are as common.
  static int order(int rank, {required bool laterSense}) {
    final group = rank < uncommon
        ? 0
        : rank < unmarked
        ? 1
        : 2;
    return group * 1000 + (laterSense ? 500 : 0) + rank;
  }
}

/// The first line of the file: which version of JMdict it is, and its tags.
class JmdictHeader {
  /// The version of the file's format. A file of another is not read: 2
  /// added example sentences.
  static const format = 2;

  /// The date JMdict was made, `2026-12-24`.
  final String date;
  final int entries;
  final List<JmdictTag> tags;

  const JmdictHeader({
    required this.date,
    required this.entries,
    required this.tags,
  });
}

/// Reads and writes the file: a header line, then lines of up to
/// [lineEntries] entries each, all JSON. The web has no isolate to read it
/// in, so it reads a line at a time and lets the page draw in between.
abstract final class JmdictFormat {
  static const lineEntries = 1000;

  static Iterable<String> encode(
    JmdictHeader header,
    List<JmdictEntry> entries,
  ) sync* {
    final codes = {
      for (final (index, tag) in header.tags.indexed) tag.code: index,
    };
    yield jsonEncode({
      'format': JmdictHeader.format,
      'date': header.date,
      'entries': entries.length,
      'tags': [
        for (final tag in header.tags) [tag.code, tag.kind.name, tag.label],
      ],
    });
    for (var start = 0; start < entries.length; start += lineEntries) {
      yield jsonEncode([
        for (final entry in entries.skip(start).take(lineEntries))
          [
            entry.id,
            entry.kanji,
            entry.kana,
            entry.rank,
            for (final sense in entry.senses)
              [
                [for (final tag in sense.tags) codes[tag]!],
                ...sense.glosses,
                // Lists, where the glosses are strings.
                for (final example in sense.examples)
                  [
                    example.tatoeba,
                    example.word,
                    example.japanese,
                    example.english,
                  ],
              ],
          ],
      ]);
    }
  }

  /// The lines of [bytes], the file once unzipped.
  static Iterable<String> lines(Uint8List bytes) sync* {
    var start = 0;
    while (start < bytes.length) {
      var end = bytes.indexOf(0x0a, start);
      if (end < 0) end = bytes.length;
      if (end > start) {
        yield utf8.decode(Uint8List.sublistView(bytes, start, end));
      }
      start = end + 1;
    }
  }

  /// Throws a [FormatException] for a file of another format.
  static JmdictHeader header(String line) {
    final json = jsonDecode(line);
    if (json is! Map || json['format'] != JmdictHeader.format) {
      throw const FormatException('Not a JMdict file this version reads.');
    }
    return JmdictHeader(
      date: json['date'] as String,
      entries: json['entries'] as int,
      tags: [
        for (final tag in json['tags'] as List)
          if (tag case [String code, String kind, String label])
            JmdictTag(
              code: code,
              kind: JmdictTagKind.values.byName(kind),
              label: label,
            ),
      ],
    );
  }

  /// The entries of a [line] after the header, as JSON: [entry] reads one.
  static List<List<Object?>> rows(String line) =>
      (jsonDecode(line) as List).cast<List<Object?>>();

  static int rank(List<Object?> row) => row[3]! as int;

  /// The numbers of the tags of each sense of [row].
  static Iterable<List<int>> senseTags(List<Object?> row) =>
      row.skip(4).map((sense) => ((sense! as List).first as List).cast<int>());

  static JmdictEntry entry(List<Object?> row, List<JmdictTag> tags) =>
      JmdictEntry(
        id: row[0]! as int,
        kanji: row[1]! as String,
        kana: row[2]! as String,
        rank: rank(row),
        senses: [
          for (final sense in row.skip(4).cast<List<Object?>>())
            JmdictSense(
              tags: [for (final tag in sense.first! as List) tags[tag].code],
              glosses: sense.skip(1).whereType<String>().toList(),
              examples: [
                for (final example in sense.skip(1).whereType<List<Object?>>())
                  JmdictExample(
                    tatoeba: example[0]! as int,
                    word: example[1]! as String,
                    japanese: example[2]! as String,
                    english: example[3]! as String,
                  ),
              ],
            ),
        ],
      );
}
