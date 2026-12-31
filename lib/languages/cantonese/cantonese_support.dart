import '../../services/dictionary/wiktionary/wiktionary_dictionary.dart';
import '../../services/dictionary/wiktionary/wiktionary_language.dart';
import '../../services/dictionary/wiktionary/wiktionary_lessons.dart';
import '../language_ai_questions.dart';
import '../language_support.dart';
import '../mandarin/mandarin_support.dart';
import '../mandarin/tone_colors.dart';
import '../pleco/pleco_variety.dart';
import '../reading_check.dart';
import '../reading_style.dart';
import 'jyutping.dart';

/// Cantonese: Jyutping readings (`hok6 saang1`), and the Simplified and
/// Traditional forms it shares with Mandarin ([MandarinSupport], which it
/// builds on). It is a lesson in `yue`, or in Chinese of Hong Kong or Macau
/// (`zh-HK`, `zh-Hant-MO`, `zh-yue`), whose voices are Cantonese
/// ([isCantonese]). Mandarin's support is kept up to date first; Cantonese
/// changes only what its readings need.
class CantoneseSupport extends MandarinSupport {
  const CantoneseSupport() : super.withCode('yue');

  /// Whether [language] is Cantonese: `yue` (`yue-HK`), or a `zh` tag of
  /// Hong Kong or Macau, or `zh-yue` ([MandarinSupport.isCantonese]).
  static bool isCantonese(String language) {
    final code = LanguageSupport.codeOf(language);
    return code == 'yue' ||
        (code == 'zh' && MandarinSupport.isCantonese(language));
  }

  @override
  Set<String> get aliases => const {};

  /// Every way of writing Cantonese switches to `yue`.
  @override
  String switchKey(String language) => 'yue';

  /// Cantonese keeps its own AI instructions, apart from Mandarin's.
  @override
  String aiInstructionsKey(String switchKey) => switchKey;

  /// Jyutping is the reading; a word's pinyin is another form, offered
  /// but not shown until it has text (#566).
  @override
  Set<WordForm> get formFields => const {
    WordForm.reading,
    WordForm.simplified,
    WordForm.traditional,
    WordForm.pinyin,
  };

  /// Its Jyutping, and its Simplified characters.
  @override
  Map<String, String> aiEntryFields(String word, String language) => const {
    'reading': 'its Jyutping, with tone numbers',
    'simplified': MandarinSupport.aiSimplifiedField,
  };

  @override
  LessonExample lessonExample(String language) => const LessonExample(
    school: '學校 (hok6 haau6)',
    schoolSentence: '我去學校。',
    student: '學生 (hok6 saang1)',
    go: '去 (heoi3)',
    goSentence: '我去公園。',
  );

  /// Its Han characters alone read as Chinese.
  @override
  Set<String> get detectedAs => const {'zh'};

  @override
  String get readingLabel => 'Jyutping';

  @override
  String get readingHint => 'e.g. hok6 saang1';

  @override
  String get ttsHint => 'e.g. 三個 for 3個';

  @override
  String get readingKey => 'jyutping';

  /// Pleco's flashcard exports, for the cards that have a Cantonese reading
  /// ([PlecoVariety.cantonese]), and Wiktionary's words. Both are in
  /// traditional characters.
  @override
  List<ImportFormat> importFormats(String language) => [
    ...PlecoVariety.of(language).importFormats,
    wordDictionary(language).importFormat,
  ];

  @override
  WiktionaryDictionary wordDictionary(String language) => WiktionaryDictionary(
    WiktionaryLessons(WiktionaryLanguage.cantonese, switchKey(language)),
    readings: 'Jyutping',
  );

  @override
  String get otherReadingKey => 'pinyin';

  /// Jyutping's tone numbers are how it is written (`nei5 hou2`): it is
  /// shown as it is.
  @override
  String displayReading(String reading, String language) => reading;

  /// Jyutping has no tone marks: its numbers can be raised instead.
  @override
  ReadingOptions? get readingOptions => const ReadingOptions(
    tones: (example: 'hok6', name: 'Tone numbers'),
    otherTones: (example: 'hok⁶', name: 'Raised tone numbers'),
    toneColors: ToneColors.cantonese,
  );

  /// Jyutping's syllables ([Jyutping.parts]).
  @override
  List<ReadingPart> readingParts(
    String reading,
    String language,
    ReadingStyle style,
  ) => Jyutping.parts(reading, raised: style.otherTones);

  /// Not *Hanzi*, which is Mandarin's name for them.
  @override
  String get characterName => 'character';

  /// Jyutping's syllables each end in their tone number.
  @override
  List<String>? readingSyllables(String reading) => [
    for (final match in _syllable.allMatches(reading.toLowerCase())) match[0]!,
  ];

  static final _syllable = RegExp('[a-z]+[1-6]');

  /// Jyutping is compared whole, as in any language: its tone numbers are
  /// part of how it is written.
  @override
  ReadingCheck? checkReading(
    String typed,
    String answer, {
    required String language,
    String word = '',
  }) => ReadingCheck.compare(
    typed,
    answer,
    normalize: normalizeReading,
    forms: readingForms,
  );

  /// Jyutping reads as it is typed.
  @override
  String? typedReadingPreview(String typed, String language) => null;

  /// The AI chats ask about Cantonese with the questions every language
  /// gets: Mandarin's are about pinyin and Mandarin grammar.
  @override
  LanguageAiQuestions? get aiQuestions => null;

  /// Han characters alone are the word's other form, as in Mandarin.
  /// Latin letters with Jyutping's tone numbers (1 to 6) are its Jyutping.
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    if (_jyutping.hasMatch(group)) return MapEntry('reading', group);
    final form = super.classifyBracket(group, word, language);
    return form?.key == 'reading' ? null : form;
  }

  @override
  String get aiLessonWordFields =>
      '- "reading": the Jyutping, with tone numbers.\n'
      '- "simplified" and "traditional": the word\'s Simplified and '
      'Traditional Chinese forms.\n';

  @override
  String get aiSectionWordFields =>
      '- "reading": the Jyutping, with tone numbers, when the section '
      'gives it.\n'
      '- "simplified" and "traditional": the word\'s Simplified and '
      'Traditional Chinese forms, when the section gives them.\n';

  @override
  ({String instruction, String yaml}) aiVocabularyYamlFields(String language) =>
      (
        instruction:
            'Give every word its `jyutping` with tone numbers, written in '
            'the characters the lesson uses. ',
        yaml: '      jyutping: "..."\n',
      );

  // Jyutping: syllables of Latin letters, each ending in a tone number.
  static final _jyutping = RegExp(
    r"^[a-zA-Z]+[1-6](?:[\s'·-]*[a-zA-Z]+[1-6])*$",
  );
}
