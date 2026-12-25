/// Downloads Wiktionary's words of a language and keeps them on the device, so
/// that later sessions use them offline ([DictionaryStore]).
library;

import '../dictionary_file.dart';
import '../dictionary_store.dart';
import 'wiktionary_data.dart';
import 'wiktionary_index.dart';
import 'wiktionary_language.dart';

/// The dictionary of [source] on this device: per device, for no lesson or
/// account, and neither synced nor backed up, as it can be downloaded again.
class WiktionaryStore
    extends
        DictionaryStore<WiktionaryHeader, WiktionaryIndex, WiktionaryEntry> {
  /// Makes the store the app uses for a language. Tests replace it.
  static WiktionaryStore Function(WiktionaryLanguage source) of =
      WiktionaryStore.new;

  final WiktionaryLanguage source;

  /// The licence of Wiktionary's text, which its page and Settings link to.
  static const licenceUrl = 'https://creativecommons.org/licenses/by-sa/4.0/';

  WiktionaryStore(this.source, {super.newClient});

  @override
  String get file => '${source.file}.jsonl.gz';

  @override
  String get releaseFile => '${source.file}.json';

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
