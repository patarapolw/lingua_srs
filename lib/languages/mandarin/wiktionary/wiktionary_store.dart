/// Downloads Wiktionary's Mandarin words and keeps them on the device, so
/// that later sessions use them offline ([DictionaryStore]).
library;

import '../../../services/dictionary/dictionary_file.dart';
import '../../../services/dictionary/dictionary_store.dart';
import 'wiktionary_data.dart';
import 'wiktionary_index.dart';

/// The dictionary on this device: per device, for no lesson or account, and
/// neither synced nor backed up, as it can be downloaded again.
class WiktionaryStore
    extends
        DictionaryStore<WiktionaryHeader, WiktionaryIndex, WiktionaryEntry> {
  /// The store the app uses. Tests replace it.
  static WiktionaryStore instance = WiktionaryStore();

  /// The licence of Wiktionary's text, which its page and Settings link to.
  static const licenceUrl = 'https://creativecommons.org/licenses/by-sa/4.0/';

  static const fileName = 'wiktionary-mandarin.jsonl.gz';
  static const releaseName = 'wiktionary-mandarin.json';

  WiktionaryStore({super.newClient});

  @override
  String get file => fileName;

  @override
  String get releaseFile => releaseName;

  @override
  int get format => WiktionaryHeader.format;

  @override
  DictionaryLines<WiktionaryIndex> Function() get newIndex =>
      WiktionaryIndexBuilder.new;

  @override
  WiktionaryHeader Function(String line) get readHeader =>
      WiktionaryFormat.header;

  @override
  WiktionaryEntry Function(List<Object?> row, WiktionaryHeader header)
  get readEntry => _entry;

  @override
  Iterable<String> Function(List<Object?> row) get readWords => _words;

  static Iterable<String> _words(List<Object?> row) =>
      row.take(2).cast<String>();

  static WiktionaryEntry _entry(List<Object?> row, WiktionaryHeader header) =>
      WiktionaryFormat.entry(row, header.tags);
}
