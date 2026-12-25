/// Makes lesson files of Wiktionary's Mandarin words, for the region the
/// lessons are for.
library;

import '../../../services/dictionary/wiktionary/wiktionary_data.dart';
import '../../../services/dictionary/wiktionary/wiktionary_language.dart';
import '../../../services/dictionary/wiktionary/wiktionary_lessons.dart';
import '../../language_support.dart';
import '../mandarin_support.dart';
import '../pinyin.dart';

/// In simplified characters, or for Taiwan (`zh-tw`) in traditional ones and
/// with Taiwan's readings.
class MandarinWiktionaryLessons extends WiktionaryLessons {
  const MandarinWiktionaryLessons(String language)
    : super(WiktionaryLanguage.mandarin, language);

  @override
  bool get simplified => !MandarinSupport.isTraditional(language);

  @override
  String readingOf(WiktionaryEntry entry) =>
      language == 'zh-tw' && entry.otherReading.isNotEmpty
      ? entry.otherReading
      : entry.reading;

  /// Pinyin with tone numbers or marks; then without its tones, as a lesson
  /// may write a neutral tone where Wiktionary has the full one (*xuésheng*
  /// for *xuéshēng*).
  @override
  List<String Function(String reading)> get readingKeys => [
    (reading) =>
        LanguageSupport.of(language)
            .normalizeReading(Pinyin.toToneMarks(reading)),
    Pinyin.toneless,
  ];
}
