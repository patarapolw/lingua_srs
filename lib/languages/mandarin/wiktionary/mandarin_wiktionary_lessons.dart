/// Makes lesson files of Wiktionary's Mandarin words, for the region the
/// lessons are for.
library;

import '../../../services/dictionary/wiktionary/wiktionary_data.dart';
import '../../../services/dictionary/wiktionary/wiktionary_language.dart';
import '../../../services/dictionary/wiktionary/wiktionary_lessons.dart';
import '../mandarin_support.dart';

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
}
