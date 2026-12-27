import '../language_ai_questions.dart';

/// What Mandarin Chinese words get in AI chats besides the questions every
/// language has: follow-ups about pinyin and tones, measure words, characters
/// and the like, and what the AI is told about Mandarin.
class ChineseAiQuestions extends LanguageAiQuestions {
  const ChineseAiQuestions();

  @override
  String get name => 'Mandarin Chinese';

  @override
  List<String> get names => const ['mandarin chinese', 'mandarin', 'chinese'];

  @override
  String get practicalFocus =>
      'Favor practical use: common, natural ways to use a word, its pinyin '
      'and tones, what its characters mean, common collocations, and '
      'measure words for nouns. Mandarin verbs and adjectives do not '
      'conjugate: they take aspect particles (了, 过, 着) and complements.';

  /// Nothing in how a Mandarin word is written says it is a verb.
  @override
  bool looksLikeVerbOrAdjective(String word) => false;

  /// Han characters, simplified or traditional.
  static final _han = RegExp(r'[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]');

  @override
  bool hasTargetText(String text) => _han.hasMatch(text);

  @override
  List<String> get exampleQuestions => const [
    'Which measure word goes with it?',
    'How else can I use this word?',
    'How else could I say "[short phrase]"?',
    'What are common mistakes with this word?',
    'Show me a short dialogue using it.',
  ];

  @override
  String get sentenceGrammar =>
      "Break down this sentence's word order and grammar.";

  // A noun is asked its measure word; a verb or adjective, which has no
  // forms to learn, how it takes aspect particles and complements.

  @override
  List<String> languageFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
    required bool kanjiEntry,
  }) => [
    _characters(word),
    _pronunciation(word),
    if (verbOrAdjective) _aspect(word) else _measureWord(word),
    _otherForm(word),
    _quiz(word),
  ];

  static String _characters(String word) =>
      'What does each character in "$word" mean?';

  static String _pronunciation(String word) =>
      'How is "$word" pronounced? Give the pinyin and any tone changes.';

  static String _measureWord(String word) =>
      'Which measure word goes with "$word"?';

  static String _aspect(String word) =>
      'How is "$word" used with 了, 过 and complements?';

  static String _otherForm(String word) =>
      'How is "$word" written in simplified and traditional characters?';

  static String _quiz(String word) =>
      'Quiz me on "$word" with 3 short questions.';
}
