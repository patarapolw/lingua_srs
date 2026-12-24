/// Finds the words of the Korean Basic Dictionary that have the tags
/// picked, fast enough to count them at every tap ([TagIndex]).
library;

import '../../../services/dictionary/dictionary_file.dart';
import '../../../services/dictionary/tag_index.dart';
import 'krdict_data.dart';

/// The tags of every entry of krdict, without the words. krdict tags an
/// entry, not a meaning, so each entry counts as one sense. Entries are
/// found by their place in the file, beginner words first
/// ([KrdictRank.order]).
class KrdictIndex extends TagIndexOf {
  final KrdictHeader header;

  KrdictIndex._(this.header, super.tagIndex);

  @override
  String get date => header.date;

  @override
  List<KrdictTag> get tags => header.tags;
}

/// Builds a [KrdictIndex] from the file's lines, the header first.
class KrdictIndexBuilder implements DictionaryLines<KrdictIndex> {
  KrdictHeader? _header;
  late TagIndexBuilder _tags;

  @override
  void add(String line) {
    if (_header == null) {
      final header = _header = KrdictFormat.header(line);
      _tags = TagIndexBuilder([for (final tag in header.tags) tag.kindIndex]);
      return;
    }
    for (final row in DictionaryFile.rows(line)) {
      _tags.add(KrdictFormat.rank(row), [KrdictFormat.tags(row)]);
    }
  }

  /// Throws a [FormatException] when lines are missing, as from a download
  /// that was cut short.
  @override
  KrdictIndex build() {
    final header = _header;
    if (header == null || _tags.entries != header.entries) {
      throw const FormatException('The krdict file is incomplete.');
    }
    return KrdictIndex._(header, _tags.build(KrdictRank.order));
  }
}
