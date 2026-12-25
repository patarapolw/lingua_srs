import '../../models/lesson.dart';
import '../language_support.dart';

/// The Chinese a Pleco export is imported as, by the import screen's
/// language: one card makes another word in each, with an id, a lesson folder
/// and progress of its own, since each is learned apart.
enum PlecoVariety {
  /// Mainland Mandarin: the simplified headwords, read in pinyin.
  mainland(folder: 'Pleco', idPrefix: 'pleco', target: 'zh-CN'),

  /// Taiwan Mandarin: the traditional headwords, read in pinyin.
  taiwan(folder: 'Pleco (Taiwan)', idPrefix: 'pleco-tw', target: 'zh-TW'),

  /// Cantonese (#12): the traditional headwords, read in Jyutping. Only the
  /// cards with a Cantonese reading are imported.
  cantonese(folder: 'Pleco (Cantonese)', idPrefix: 'pleco-yue', target: 'yue');

  /// The folder all its lessons go in.
  final String folder;

  /// What its words' ids start with. Up to the first `-` it is the app
  /// (`AppProvider.matchExportedWords`).
  final String idPrefix;

  /// The language of its lessons.
  final String target;

  const PlecoVariety({
    required this.folder,
    required this.idPrefix,
    required this.target,
  });

  /// Whether its words are the traditional headwords.
  bool get traditional => this != mainland;

  /// Pleco's two exports, in the import screen's *Import from* menu: its
  /// text (`PlecoText`), and its XML, which has the review progress too
  /// (`PlecoFlashcards`).
  List<ImportFormat> get importFormats {
    final note = traditional ? 'Traditional' : null;
    return [
      ImportFormat(
        app: 'Pleco',
        name: 'Pleco flashcards',
        extensions: const ['txt'],
        note: note,
      ),
      ImportFormat(
        app: 'Pleco',
        name: 'Pleco flashcards with progress',
        extensions: const ['xml'],
        note: note,
      ),
    ];
  }

  /// The one for lessons in [language]: [mainland] for any but Taiwan
  /// Mandarin and Cantonese.
  static PlecoVariety of(String? language) =>
      switch (language == null ? null : Lesson.languageKeyOf(language)) {
        'zh-tw' => taiwan,
        'yue' => cantonese,
        _ => mainland,
      };
}
