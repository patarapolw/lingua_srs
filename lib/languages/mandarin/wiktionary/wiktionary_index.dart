/// Finds the Mandarin words of Wiktionary that have the tags picked, fast
/// enough to count them at every tap ([TagIndex]).
library;

import '../../../services/dictionary/dictionary_file.dart';
import '../../../services/dictionary/tag_index.dart';
import 'wiktionary_data.dart';

/// The tags of every sense, without the words. Words are found by their
/// place in the file, those learners need first ([WiktionaryRank.order]).
class WiktionaryIndex extends TagIndexOf {
  final WiktionaryHeader header;

  WiktionaryIndex._(this.header, super.tagIndex);

  @override
  String get date => header.date;

  @override
  List<WiktionaryTag> get tags => header.tags;

  /// The first sense of [entry] that [matching] finds [codes] in.
  static WiktionarySense? senseOf(
    WiktionaryEntry entry,
    Set<String> codes,
    List<WiktionaryTag> tags,
  ) {
    final byKind = <WiktionaryTagKind, Set<String>>{};
    for (final tag in tags) {
      if (codes.contains(tag.code)) (byKind[tag.kind] ??= {}).add(tag.code);
    }
    return entry.senses
        .where(
          (sense) =>
              byKind.values.every((picked) => sense.tags.any(picked.contains)),
        )
        .firstOrNull;
  }
}

/// Builds a [WiktionaryIndex] from the file's lines, the header first.
class WiktionaryIndexBuilder implements DictionaryLines<WiktionaryIndex> {
  WiktionaryHeader? _header;
  late TagIndexBuilder _tags;

  @override
  void add(String line) {
    if (_header == null) {
      final header = _header = WiktionaryFormat.header(line);
      _tags = TagIndexBuilder([for (final tag in header.tags) tag.kindIndex]);
      return;
    }
    for (final row in DictionaryFile.rows(line)) {
      _tags.add(WiktionaryFormat.rank(row), WiktionaryFormat.senseTags(row));
    }
  }

  /// Throws a [FormatException] when lines are missing, as from a download
  /// that was cut short.
  @override
  WiktionaryIndex build() {
    final header = _header;
    if (header == null || _tags.entries != header.entries) {
      throw const FormatException('The Wiktionary file is incomplete.');
    }
    return WiktionaryIndex._(header, _tags.build(WiktionaryRank.order));
  }
}
