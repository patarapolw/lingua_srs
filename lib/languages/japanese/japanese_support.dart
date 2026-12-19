import '../language_support.dart';
import 'japanese_conjugation.dart';

/// Japanese: kana readings of words written in kanji, and the kanji of words
/// written in kana.
class JapaneseSupport extends LanguageSupport {
  const JapaneseSupport() : super.withCode('ja');

  /// Whether [text] has hiragana or katakana in it.
  static bool isWrittenIn(String text) => Scripts.kana.hasMatch(text);

  @override
  Set<WordForm> get formFields => const {WordForm.reading, WordForm.kanji};

  @override
  String get hanCharactersForm => 'kanji';

  @override
  String get ttsHint => 'e.g. みっつ for 3つ';

  @override
  String get aiLessonWordFields =>
      '- "reading": the kana reading of a word written in kanji.\n'
      '- "kanji": for a word usually written in kana, its most common '
      'kanji form, when it has one.\n';

  @override
  String get aiSectionWordFields =>
      '- "reading": the kana reading, when the section gives it.\n'
      '- "kanji": the kanji of a word written in kana, when the section '
      'gives them.\n';

  /// How a word is written: in kanji with its kana `reading`, or in kana,
  /// as it is usually written, with its most common kanji form (#357).
  static const _aiWriting =
      'Write each word as it is usually written: in kanji, with its kana '
      '`reading`, or in kana when it is usually written in kana, with its '
      'most common kanji form as `kanji` when it has one. ';

  @override
  ({String instruction, String yaml}) aiVocabularyYamlFields(String language) =>
      (
        instruction: _aiWriting,
        yaml: '      reading: "..."\n      kanji: "..."\n',
      );

  @override
  ({String instruction, String yaml, Map<String, String> json})
  get aiNewWordFields => (
    instruction: '$_aiWriting`kanji` is for a word written in kana only. ',
    yaml: '  kanji: "..."\n',
    json: const {'kanji': '...'},
  );

  /// Verbs (godan, ichidan, する, 来る) and い-adjectives in their
  /// conjugated forms ([JapaneseConjugation]).
  @override
  RegExp? inflectedForms(String word) => JapaneseConjugation.patternOf(word);

  /// A verb or い-adjective and one of its conjugated forms ([JapaneseConjugation]),
  /// written alike: 食べる and 食べました, たべる and たべました.
  @override
  bool areWordForms(String a, String b) =>
      JapaneseConjugation.isFormOf(a, b) || JapaneseConjugation.isFormOf(b, a);

  /// Kana is how a word is read and also a way to write it.
  @override
  bool get readingIsWritten => true;

  /// A word in kanji to its kana `reading` (食べる to たべる), or a word
  /// written in kana that has its `kanji`, from the kanji to the word
  /// (寿司 to すし).
  @override
  ({String front, String answer})? readingCardOf({
    required String word,
    required String reading,
    String kanji = '',
    String hanja = '',
  }) =>
      super.readingCardOf(word: word, reading: reading) ??
      super.readingCardOf(word: kanji, reading: word);

  /// Besides the first two characters, a word that starts with kanji and
  /// goes on in kana is grouped by those kanji, the part its conjugated forms
  /// keep: 食べる and 食べました by 食, 見る and 見ました by 見.
  @override
  Iterable<String> wordFormKeys(String text) => {
    ...super.wordFormKeys(text),
    if (_leadingKanji.firstMatch(text) case final match?) match.group(1)!,
  };

  static final _leadingKanji = RegExp(
    r'^([\p{Script=Han}々]+)\p{Script=Hiragana}',
    unicode: true,
  );

  /// Kana alone is the reading of a word (`寿司 (すし)`); kanji after a word
  /// written in kana are its kanji (`すし (寿司)`).
  @override
  MapEntry<String, String>? classifyBracket(
    String group,
    String word,
    String language,
  ) {
    final latin = Scripts.latin.hasMatch(group);
    if (Scripts.kana.hasMatch(group) && !Scripts.han.hasMatch(group)) {
      return latin ? null : MapEntry('reading', group);
    }
    if (!Scripts.han.hasMatch(word) && Scripts.han.hasMatch(group) && !latin) {
      return MapEntry('kanji', group);
    }
    return null;
  }
}
