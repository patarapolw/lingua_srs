/// The Korean Basic Dictionary (한국어기초사전, krdict) as the app keeps it:
/// a gzipped text file laid out as every dictionary's ([DictionaryFile]),
/// made from the dictionary's own export by `tool/krdict/build.dart`
/// ([KrdictJson]) and downloaded by the app (`KrdictStore`). Plain Dart,
/// since the tool runs without Flutter.
library;

import 'dart:convert';

import '../../../services/dictionary/dictionary_file.dart';

/// The kinds of tag an entry has, in the order the tag page lists them.
enum KrdictTagKind {
  level('Learner level'),
  partOfSpeech('Part of speech'),
  meaning('Meaning'),
  topic('Topic and situation'),
  origin('Origin'),
  unit('Kind of entry');

  /// Its heading on the tag page.
  final String label;

  const KrdictTagKind(this.label);
}

/// A tag of krdict's entries, such as `level:초급` (*beginner (초급)*).
class KrdictTag implements DictionaryTag {
  /// The kind, a colon and krdict's own Korean name (`pos:명사`), or for
  /// the [KrdictTagKind.origin] tags, [sinoKorean] or [loanword].
  @override
  final String code;
  final KrdictTagKind kind;

  /// What it means in English, with krdict's Korean name in brackets, so a
  /// search finds either.
  @override
  final String label;

  const KrdictTag({
    required this.code,
    required this.kind,
    required this.label,
  });

  @override
  int get kindIndex => kind.index;

  /// The learner levels, the easiest first: krdict's 초급, 중급 and 고급,
  /// and 없음 for a word it gives none.
  static const levels = ['초급', '중급', '고급', '없음'];

  /// The tag of the words learners meet first, ticked when the page opens.
  static const beginner = 'level:초급';

  /// A word with Hanja in its origin.
  static const sinoKorean = 'origin:hanja';

  /// A word whose origin is in Latin letters, from another language.
  static const loanword = 'origin:loan';
}

/// One meaning of an entry: krdict's definitions in Korean and English,
/// its English equivalents, and example sentences in Korean.
class KrdictSense {
  /// The definition in Korean: `대기의 온도가 낮다.`
  final String korean;

  /// The definition in English: `(temperature) Low.`
  final String english;

  /// The English words for it: `cold`, `chilly`.
  final List<String> glosses;

  /// Phrases, sentences and lines of dialogue that use it, sentences
  /// first.
  final List<String> examples;

  const KrdictSense({
    required this.korean,
    required this.english,
    required this.glosses,
    this.examples = const [],
  });
}

/// An entry of krdict: a word, or an idiom or proverb listed under one.
class KrdictEntry {
  /// krdict's number for it, which stays the same between versions. An
  /// idiom or proverb has the number of the word it is listed under.
  final int id;

  /// Whether it is an idiom or proverb listed under the word [id].
  final bool phrase;
  final String word;

  /// Its Hanja, with any Hangul part (`尖銳하다`), or empty for a word
  /// without.
  final String hanja;

  /// How early learners meet it ([KrdictRank]).
  final int rank;

  /// The codes of its tags, which krdict gives the entry, not a meaning.
  final List<String> tags;

  /// Conjugated forms krdict lists (`추워`, `추운` for `춥다`), to find the
  /// word in a sentence.
  final List<String> forms;
  final List<KrdictSense> senses;

  const KrdictEntry({
    required this.id,
    required this.word,
    required this.rank,
    required this.senses,
    this.phrase = false,
    this.hanja = '',
    this.tags = const [],
    this.forms = const [],
  });
}

/// How early learners meet a word, from krdict's learner level: beginner,
/// intermediate, advanced, then the rest. Words of one level keep the file's
/// order, in which `KrdictOrder` puts the common ones first.
abstract final class KrdictRank {
  static const unranked = 3;

  /// The rank of krdict's [level] (`초급`), or [unranked].
  static int of(String? level) {
    final place = KrdictTag.levels.indexOf(level ?? '');
    return place < 0 ? unranked : place;
  }

  /// Every sense of an entry has its tags, so only the first is found.
  static int order(int rank, {required bool laterSense}) => rank;
}

/// The first line of the file: which version of krdict it is, and its tags.
class KrdictHeader {
  /// The version of the file's format. A file of another is not read.
  static const format = 1;

  /// The date krdict's export was made, `2026-12-19`.
  final String date;
  final int entries;
  final List<KrdictTag> tags;

  const KrdictHeader({
    required this.date,
    required this.entries,
    required this.tags,
  });
}

/// Reads and writes the file. An entry is `[id, phrase, word, hanja, rank,
/// [tags], [forms], sense…]`, with each tag by its place in the header,
/// and a sense `[korean, english, [glosses], [examples]]`.
abstract final class KrdictFormat {
  static Iterable<String> encode(
    KrdictHeader header,
    List<KrdictEntry> entries,
  ) sync* {
    final codes = {
      for (final (index, tag) in header.tags.indexed) tag.code: index,
    };
    yield jsonEncode({
      'format': KrdictHeader.format,
      'date': header.date,
      'entries': entries.length,
      'tags': [
        for (final tag in header.tags) [tag.code, tag.kind.name, tag.label],
      ],
    });
    yield* DictionaryFile.encodeRows([
      for (final entry in entries)
        [
          entry.id,
          entry.phrase ? 1 : 0,
          entry.word,
          entry.hanja,
          entry.rank,
          [for (final tag in entry.tags) codes[tag]!],
          entry.forms,
          for (final sense in entry.senses)
            [sense.korean, sense.english, sense.glosses, sense.examples],
        ],
    ]);
  }

  /// Reads the whole file, which [encode] wrote.
  static (KrdictHeader, List<KrdictEntry>) decode(Iterable<String> lines) {
    final header = KrdictFormat.header(lines.first);
    return (
      header,
      [
        for (final line in lines.skip(1))
          for (final row in DictionaryFile.rows(line)) entry(row, header.tags),
      ],
    );
  }

  /// Throws a [FormatException] for a file of another format.
  static KrdictHeader header(String line) {
    final json = jsonDecode(line);
    if (json is! Map || json['format'] != KrdictHeader.format) {
      throw const FormatException('Not a krdict file this version reads.');
    }
    return KrdictHeader(
      date: json['date'] as String,
      entries: json['entries'] as int,
      tags: [
        for (final tag in json['tags'] as List)
          if (tag case [String code, String kind, String label])
            KrdictTag(
              code: code,
              kind: KrdictTagKind.values.byName(kind),
              label: label,
            ),
      ],
    );
  }

  static int rank(List<Object?> row) => row[4]! as int;

  /// The places of the tags of [row].
  static List<int> tags(List<Object?> row) => (row[5]! as List).cast<int>();

  static KrdictEntry entry(List<Object?> row, List<KrdictTag> tags) =>
      KrdictEntry(
        id: row[0]! as int,
        phrase: row[1] == 1,
        word: row[2]! as String,
        hanja: row[3]! as String,
        rank: rank(row),
        tags: [for (final tag in KrdictFormat.tags(row)) tags[tag].code],
        forms: (row[6]! as List).cast<String>(),
        senses: [
          for (final sense in row.skip(7).cast<List<Object?>>())
            KrdictSense(
              korean: sense[0]! as String,
              english: sense[1]! as String,
              glosses: (sense[2]! as List).cast<String>(),
              examples: (sense[3]! as List).cast<String>(),
            ),
        ],
      );
}
