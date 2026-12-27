import '../../models/vocab_item.dart';
import '../language_ai_questions.dart';
import '../language_support.dart';
import 'japanese_conjugation.dart';

/// What Japanese words get in AI chats besides the questions every language
/// has: follow-ups about their kanji and readings, conjugation and
/// politeness, and what the AI is told about Japanese. A kanji on its own gets
/// [JapaneseKanjiAiQuestions].
class JapaneseAiQuestions extends LanguageAiQuestions {
  const JapaneseAiQuestions();

  @override
  String get name => 'Japanese';

  @override
  String get practicalFocus =>
      'Favor practical use: common, natural ways to use a word, useful '
      'expressions, how its kanji are read and what they mean, and how '
      'Japanese people actually say it. '
      'A verb or adjective conjugates, and its polite forms (です, ます) are '
      'endings; its dictionary form is plain. A noun has no such forms, but '
      'can have a more polite, humble or honorific word for it.';

  /// A word in kanji with the ending of a verb or い-adjective: 食べる, 高い,
  /// 勉強する. A few nouns and adverbs have one too, such as 違い and 全く,
  /// and are taken for one when nothing else says they are not. A word all
  /// in kana is not guessed: too many nouns end alike (はる, いぬ).
  @override
  bool looksLikeVerbOrAdjective(String word) =>
      Scripts.han.hasMatch(word) &&
      !_counted.hasMatch(word.trim()) &&
      JapaneseConjugation.patternOf(word) != null;

  /// Things counted with つ (一つ), which is also a verb's ending (待つ).
  static final _counted = RegExp(r'^[一二三四五六七八九幾]つ$');

  @override
  bool hasTargetText(String text) =>
      Scripts.kana.hasMatch(text) || Scripts.han.hasMatch(text);

  @override
  List<String> get exampleQuestions => const [
    'How do I say this politely?',
    'How else can I use this word?',
    'How else could I say "[short phrase]"?',
    'What are common mistakes with this word?',
    'Show me a short dialogue using it.',
  ];

  /// An entry of a `kanji` section (`VocabItem.isKanjiEntry`) is a kanji on
  /// its own.
  @override
  LanguageAiQuestions forCategories(Iterable<String> categories) =>
      categories.any(
        (label) => VocabItem.kanjiSections.contains(label.trim().toLowerCase()),
      )
      ? const JapaneseKanjiAiQuestions()
      : this;

  // A word is asked about its kanji when it has any. One all in hiragana may
  // have kanji it isn't written with here; one in katakana is mostly a
  // loanword, which has none. A verb or adjective is on the card in its
  // dictionary form, so it is asked about its forms, and any other word about
  // its politeness.

  @override
  List<String> languageFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => [
    if (hasSentence) _sentencePoliteness,
    if (Scripts.han.hasMatch(word)) ...[
      _kanjiMeanings(word),
      _kanjiReadings(word),
      _sameKanji(word),
    ] else if (_hiraganaOnly.hasMatch(word.trim()))
      _writtenInKanji(word),
    verbOrAdjective ? _conjugation(word) : _politeness(word),
    verbOrAdjective ? _quizInSentences(word) : _quiz(word),
  ];

  static final _hiraganaOnly = RegExp(
    r'^[\p{Script=Hiragana}ー\s]+$',
    unicode: true,
  );

  static const _sentencePoliteness =
      'What politeness level is this sentence in? Show the other levels.';

  static String _kanjiMeanings(String word) =>
      'What does each kanji in "$word" mean, and how does it add to the '
      "word's meaning?";

  static String _kanjiReadings(String word) =>
      'Is each kanji in "$word" read with its on\'yomi or kun\'yomi? '
      'Is the reading irregular?';

  static String _sameKanji(String word) =>
      'Which other common words use the kanji in "$word"?';

  static String _writtenInKanji(String word) =>
      'Is "$word" also written in kanji? Which is more common?';

  static String _conjugation(String word) =>
      'How does "$word" conjugate? Show the main forms.';

  static String _politeness(String word) =>
      'How polite is "$word"? Is there a more polite or more casual word '
      'for it?';

  static String _quiz(String word) =>
      'Quiz me on "$word" with 3 short questions.';

  static String _quizInSentences(String word) =>
      'Quiz me on "$word" in sentences, 3 questions.';
}

/// What a kanji on its own gets in AI chats (#639): questions about its
/// components, its readings and the kanji that look like it, in place of those
/// about a word.
class JapaneseKanjiAiQuestions extends JapaneseAiQuestions {
  const JapaneseKanjiAiQuestions();

  @override
  String get entryKind => 'kanji';

  @override
  String entryInstructions(String word) =>
      '"$word" is a kanji the learner studies on its own, not a word, and '
      'its saved meaning is the meaning of the character. Answer about the '
      "kanji: its meaning, its components, its on'yomi and kun'yomi, and the "
      'words written with it. Never call it a word, even if a word is '
      'written with it alone. In an example sentence, it is usually part of '
      'a longer word: name that word and say what the kanji adds to it. '
      'Where these instructions say "word" or "vocabulary" of "$word", they '
      'mean this kanji.';

  @override
  String get practicalFocus =>
      'The learner is studying a kanji on its own, not a word. Favor what '
      'helps to know it: its meaning, its components, common words that use its '
      "on'yomi and its kun'yomi, and kanji that are easy to confuse with it.";

  @override
  List<String> get exampleQuestions => const [
    'Which reading is more common?',
    'What does its radical mean?',
    'Which words with it should I learn first?',
    'How else could I say "[short phrase]"?',
  ];

  @override
  List<String> ownFirstQuestions(String word) => [
    'What are the components of "$word", and how can I remember it?',
    'Which common words use the on\'yomi of "$word", and which its '
        "kun'yomi?",
    'Which kanji look like "$word", and how do I tell them apart?',
  ];

  @override
  List<String> languageFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => [
    if (hasSentence) JapaneseAiQuestions._sentencePoliteness,
    JapaneseAiQuestions._quiz(word),
  ];
}
