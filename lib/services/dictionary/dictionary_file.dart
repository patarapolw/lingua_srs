/// What every dictionary file the app downloads has in common (JMdict,
/// krdict), and what the tag page (`DictionaryTagsView`) asks of a
/// dictionary's tags. Plain Dart, since the tools that make the files run
/// without Flutter.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'tag_index.dart';

/// A tag of a dictionary's senses, such as JMdict's *food, cooking*.
abstract interface class DictionaryTag {
  /// The dictionary's own code for it, unique among its tags.
  String get code;

  /// The number of its kind, in the order the tag page lists the kinds.
  int get kindIndex;

  /// What the tag page calls it.
  String get label;
}

/// The tags of a downloaded dictionary, with the entries each finds.
abstract interface class DictionaryIndex {
  /// The date the dictionary was made, `2026-12-24`.
  String get date;

  /// How many entries it has.
  int get entries;
  List<DictionaryTag> get tags;

  /// How many entries have each tag, by its place in [tags].
  List<int> get counts;

  /// The places of the entries that have the tags of [codes]
  /// ([TagIndex.matching]).
  List<int> matching(Set<String> codes);

  /// How many entries each tag would find with the tags of [codes] of other
  /// kinds ([TagIndex.countsWith]).
  List<int> countsWith(Set<String> codes);
}

/// A [DictionaryIndex] that finds entries with a [TagIndex].
abstract class TagIndexOf implements DictionaryIndex {
  final TagIndex tagIndex;

  TagIndexOf(this.tagIndex);

  @override
  int get entries => tagIndex.entries;

  @override
  List<int> get counts => tagIndex.counts;

  Set<int> _places(Set<String> codes) => {
    for (final (place, tag) in tags.indexed)
      if (codes.contains(tag.code)) place,
  };

  @override
  List<int> matching(Set<String> codes) => tagIndex.matching(_places(codes));

  @override
  List<int> countsWith(Set<String> codes) =>
      tagIndex.countsWith(_places(codes));
}

/// Builds an index from a file's lines, the header first.
abstract interface class DictionaryLines<I> {
  void add(String line);

  /// Throws a [FormatException] when lines are missing, as from a download
  /// that was cut short.
  I build();
}

/// The layout of every file: a header line, then lines of up to
/// [lineEntries] entries each, all JSON. The web has no isolate to read it
/// in, so it reads a line at a time and lets the page draw in between.
abstract final class DictionaryFile {
  static const lineEntries = 1000;

  /// The name [stem]'s file has on the web demo's site, `jmdict-2.jsonl.gz`.
  /// It has the [format], so that a released app, which reads only its own,
  /// still finds it there after a later version moves to another
  /// (docs/web-demo.md).
  static String hosted(String stem, int format) => '$stem-$format.jsonl.gz';

  /// The name of the small JSON file next to it, which says its version.
  static String hostedRelease(String stem, int format) => '$stem-$format.json';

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

  /// The entries of a [line] after the header, as JSON.
  static List<List<Object?>> rows(String line) =>
      (jsonDecode(line) as List).cast<List<Object?>>();

  /// [rows] as the lines of the file, [lineEntries] to a line.
  static Iterable<String> encodeRows(List<List<Object?>> rows) sync* {
    for (var start = 0; start < rows.length; start += lineEntries) {
      yield jsonEncode(
        rows.sublist(start, (start + lineEntries).clamp(0, rows.length)),
      );
    }
  }
}
