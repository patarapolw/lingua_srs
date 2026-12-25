/// Downloads JMdict and keeps it on the device, so that later sessions use
/// it offline ([DictionaryStore]).
library;

import '../../../services/dictionary/dictionary_file.dart';
import '../../../services/dictionary/dictionary_store.dart';
import 'jmdict_data.dart';
import 'jmdict_index.dart';

/// JMdict on this device: per device, for no lesson or account, and neither
/// synced nor backed up, as it can be downloaded again.
class JmdictStore
    extends DictionaryStore<JmdictHeader, JmdictIndex, JmdictEntry> {
  /// The store the app uses. Tests replace it.
  static JmdictStore instance = JmdictStore();

  /// The licence of JMdict, which its page and Settings link to.
  static const licenceUrl = 'https://www.edrdg.org/edrdg/licence.html';

  /// The Tatoeba Project, whose sentences the dictionary has as examples. It
  /// asks for a link to its site.
  static const examplesUrl = 'https://tatoeba.org/en/';

  /// The licence of those sentences (CC BY 2.0 FR), in English. Not Tatoeba's
  /// terms of use: its site goes by the browser's language, even under `/en/`,
  /// and shows them in French when they aren't translated into it.
  static const examplesLicenceUrl =
      'https://creativecommons.org/licenses/by/2.0/fr/deed.en';

  static const fileName = 'jmdict.jsonl.gz';
  static const releaseName = 'jmdict.json';

  JmdictStore({super.newClient});

  @override
  String get file => fileName;

  @override
  String get releaseFile => releaseName;

  @override
  int get format => JmdictHeader.format;

  @override
  DictionaryLines<JmdictIndex> Function() get newIndex =>
      JmdictIndexBuilder.new;

  @override
  JmdictHeader Function(String line) get readHeader => JmdictFormat.header;

  @override
  JmdictEntry Function(List<Object?> row, JmdictHeader header) get readEntry =>
      _entry;

  static JmdictEntry _entry(List<Object?> row, JmdictHeader header) =>
      JmdictFormat.entry(row, header.tags);
}
