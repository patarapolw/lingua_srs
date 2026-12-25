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

  /// The dictionary's copyright policy in English, which its page and Settings
  /// link to. It gives the licence as CC BY-SA; only the Korean page (`/kor/`)
  /// names the version, 2.0 KR.
  static const licenceUrl =
      'https://krdict.korean.go.kr/eng/kboardPolicy/copyRightTermsInfo';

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

  static KrdictEntry _entry(List<Object?> row, KrdictHeader header) =>
      KrdictFormat.entry(row, header.tags);
}
