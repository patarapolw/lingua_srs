/// Finds the words of JMdict that have the tags picked, fast enough to
/// count them at every tap ([TagIndex]).
library;

import '../../../services/dictionary/dictionary_file.dart';
import '../../../services/dictionary/tag_index.dart';
import 'jmdict_data.dart';

/// The tags of every sense of JMdict, without the words: small enough to
/// keep while the tag page is open. Words are found by their place in the
/// file, the most common first ([JmdictRank.order]).
class JmdictIndex extends TagIndexOf {
  final JmdictHeader header;

  JmdictIndex._(this.header, super.tagIndex);

  @override
  String get date => header.date;

  @override
  List<JmdictTag> get tags => header.tags;

  /// The first sense of [entry] that [matching] finds [codes] in.
  static JmdictSense? senseOf(
    JmdictEntry entry,
    Set<String> codes,
    List<JmdictTag> tags,
  ) {
    final byKind = <JmdictTagKind, Set<String>>{};
    for (final tag in tags) {
      if (codes.contains(tag.code)) {
        (byKind[tag.kind] ??= {}).add(tag.code);
      }
    }
    return entry.senses
        .where(
          (sense) =>
              byKind.values.every((picked) => sense.tags.any(picked.contains)),
        )
        .firstOrNull;
  }
}

/// Builds a [JmdictIndex] from the file's lines, the header first.
class JmdictIndexBuilder implements DictionaryLines<JmdictIndex> {
  JmdictHeader? _header;
  late TagIndexBuilder _tags;

  @override
  void add(String line) {
    if (_header == null) {
      final header = _header = JmdictFormat.header(line);
      _tags = TagIndexBuilder([for (final tag in header.tags) tag.kindIndex]);
      return;
    }
    for (final row in JmdictFormat.rows(line)) {
      _tags.add(JmdictFormat.rank(row), JmdictFormat.senseTags(row));
    }
  }

  /// Throws a [FormatException] when lines are missing, as from a download
  /// that was cut short.
  @override
  JmdictIndex build() {
    final header = _header;
    if (header == null || _tags.entries != header.entries) {
      throw const FormatException('The JMdict file is incomplete.');
    }
    return JmdictIndex._(header, _tags.build(JmdictRank.order));
  }
}
