/// Downloads the Korean Basic Dictionary and keeps it on the device, so
/// that later sessions use it offline ([DictionaryStore]).
library;

import '../../../services/dictionary/dictionary_file.dart';
import '../../../services/dictionary/dictionary_store.dart';
import 'krdict_data.dart';
import 'krdict_index.dart';

/// krdict on this device: per device, for no lesson or account, and neither
/// synced nor backed up, as it can be downloaded again.
class KrdictStore
    extends DictionaryStore<KrdictHeader, KrdictIndex, KrdictEntry> {
  /// The store the app uses. Tests replace it.
  static KrdictStore instance = KrdictStore();

  /// The dictionary's copyright policy, which gives its licence (CC BY-SA
  /// 2.0 KR) and which its page and Settings link to.
  static const licenceUrl =
      'https://krdict.korean.go.kr/kor/kboardPolicy/copyRightTermsInfo';

  static const fileName = 'krdict.jsonl.gz';
  static const releaseName = 'krdict.json';

  KrdictStore({super.newClient});

  @override
  String get file => fileName;

  @override
  String get releaseFile => releaseName;

  @override
  int get format => KrdictHeader.format;

  @override
  DictionaryLines<KrdictIndex> Function() get newIndex =>
      KrdictIndexBuilder.new;

  @override
  KrdictHeader Function(String line) get readHeader => KrdictFormat.header;

  @override
  KrdictEntry Function(List<Object?> row, KrdictHeader header) get readEntry =>
      _entry;

  @override
  Iterable<String> Function(List<Object?> row) get readWords => _words;

  static Iterable<String> _words(List<Object?> row) => [row[2]! as String];

  static KrdictEntry _entry(List<Object?> row, KrdictHeader header) =>
      KrdictFormat.entry(row, header.tags);
}
