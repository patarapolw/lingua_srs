/// How two words of one language relate by how they are written and read
/// (#517): the same word, another form of it, or neither. The merge picker,
/// Find duplicates and the search of words share it, and each language adds
/// its own rules through [LanguageSupport].
library;

import '../../languages/language_support.dart';
import '../../models/vocab_item.dart';
import '../ai/vocab_ai_service.dart';

/// How one word is written and read, as [WordForms.relation] compares it.
class WordForms {
  WordForms(VocabItem entry, String language)
    : support = LanguageSupport.of(language),
      isCharacterEntry = entry.isCharacterEntryIn(LanguageSupport.of(language)),
      spellings = _spellingsOf(entry),
      readings = _readingsOf(entry, LanguageSupport.of(language), language);

  final LanguageSupport support;

  /// Whether the entry is a single Han character
  /// ([VocabItem.isCharacterEntryIn]): a kanji, Hanzi or Hanja.
  final bool isCharacterEntry;

  /// Every way the word is written: its word, its simplified, traditional,
  /// Hanja, kanji and other written forms, as [VocabSimilarity.normalizeTarget]
  /// writes them. The word itself comes first.
  final List<String> spellings;

  /// Its readings as the language shows them (pinyin with tone marks),
  /// without spaces or apostrophes, in lowercase. Empty when it has none.
  final Set<String> readings;

  /// [spellings], then the [readings] that aren't one of them when the
  /// language writes words in their reading ([LanguageSupport.readingIsWritten]):
  /// how a typed word or another word's spelling may match this one.
  List<String> get writings => [
    ...spellings,
    if (support.readingIsWritten)
      for (final reading in readings)
        if (!spellings.contains(reading)) reading,
  ];

  static List<String> _spellingsOf(VocabItem entry) {
    final spellings = <String>{};
    for (final value in [
      entry.targetWord,
      entry.simplified,
      entry.traditional,
      entry.hanja,
      entry.kanji,
      entry.variants,
    ]) {
      for (final form in VocabItem.variantsOf(value)) {
        final normalized = VocabSimilarity.normalizeTarget(form);
        if (normalized.isNotEmpty) spellings.add(normalized);
      }
    }
    // A word written with the separator itself is still written.
    final word = VocabSimilarity.normalizeTarget(entry.targetWord);
    return [
      if (word.isNotEmpty) word,
      for (final spelling in spellings)
        if (spelling != word) spelling,
    ];
  }

  static Set<String> _readingsOf(
    VocabItem entry,
    LanguageSupport support,
    String language,
  ) => {
    for (final reading in entry.readings)
      if (support
              .displayReading(reading, language)
              .replaceAll(RegExp(r"[\s'’]"), '')
              .toLowerCase()
          case final shown when shown.isNotEmpty)
        shown,
  };

  /// How [b] relates to [a], two words of the language [a] is for; null
  /// when neither:
  ///
  /// - [WordRelation.same]: a way one is written is a way the other is
  ///   (学生 is 學生; すし written 寿司 is 寿司), and their readings agree:
  ///   they have one in common, or one of them has none. So 行 xíng and 行
  ///   háng are not the same word, as on import (#501).
  /// - [WordRelation.similar]: one is another form of the other
  ///   ([LanguageSupport.areWordForms]: 아름답다 and 아름답고, 食べる and
  ///   食べました, 看 and 看看), and their readings don't tell them apart.
  /// - [WordRelation.similarByReading]: the same, but only through a reading
  ///   that is a way to write the word ([LanguageSupport.readingIsWritten]):
  ///   a word in kana is the other word read that way (すし and 寿司 read
  ///   すし), or a form of it (たべました and 食べる read たべる). Sounding
  ///   alike is weak evidence (はし is 橋 or 箸), so callers only count it
  ///   when the meanings overlap too.
  ///
  /// A character entry (a kanji, Hanzi or Hanja) is only ever related to a
  /// character entry (#211).
  static WordRelation? relation(WordForms a, WordForms b) {
    if (a.isCharacterEntry != b.isCharacterEntry) return null;
    final support = a.support;
    final readingsAgree =
        a.readings.isEmpty ||
        b.readings.isEmpty ||
        a.readings.any(b.readings.contains);
    if (readingsAgree && a.spellings.any(b.spellings.contains)) {
      return WordRelation.same;
    }
    final readingsAreForms =
        readingsAgree ||
        a.readings.any(
          (x) => b.readings.any((y) => support.areWordForms(x, y)),
        );
    if (!readingsAreForms) return null;
    WordRelation? found;
    for (final x in a.writings) {
      final xSpelled = a.spellings.contains(x);
      for (final y in b.writings) {
        final ySpelled = b.spellings.contains(y);
        // Two readings alike are only words that sound alike (橋, 箸).
        if (!xSpelled && !ySpelled) continue;
        if (x == y || support.areWordForms(x, y)) {
          if (xSpelled && ySpelled) return WordRelation.similar;
          found = WordRelation.similarByReading;
        }
      }
    }
    return found;
  }

  /// Keys that group this word with words it may relate to ([relation]),
  /// to compare only words that share one: each way it is written, and the
  /// language's keys for each ([LanguageSupport.wordFormKeys]).
  Iterable<String> get keys => {
    for (final writing in writings) ...support.wordFormKeys(writing),
  };
}

/// See [WordForms.relation].
enum WordRelation { same, similar, similarByReading }
