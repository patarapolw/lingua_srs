import '../language_ai_questions.dart';

/// The questions Korean words get in AI chats: Sino-Korean or native, speech
/// levels, conjugation, pronunciation and the like.
class KoreanAiQuestions extends LanguageAiQuestions {
  const KoreanAiQuestions();

  @override
  String get name => 'Korean';

  @override
  String get practicalFocus =>
      'Favor practical use: common, natural ways to use a word, useful '
      'expressions, how it sounds, and how Koreans actually say it. '
      'A noun has a register (casual, neutral, formal, honorific words), not '
      'speech levels. A verb or adjective takes speech-level endings, and its '
      'dictionary form has none.';

  /// Verbs and adjectives are listed ending in 다: 먹다, 예쁘다, 공부하다. A few
  /// nouns end in it too, such as 바다, and are taken for verbs when nothing
  /// else says they are not.
  @override
  bool looksLikeVerbOrAdjective(String word) => word.trim().endsWith('다');

  /// Hangul syllables and jamo.
  static final _hangul = RegExp(r'[\u1100-\u11FF\u3130-\u318F\uAC00-\uD7A3]');

  @override
  bool hasTargetText(String text) => _hangul.hasMatch(text);

  @override
  List<String> get exampleQuestions => const [
    'How do I say this politely?',
    'How else can I use this word?',
    'How else could I say "[short phrase]"?',
    'What are common mistakes with this word?',
    'Show me a short dialogue using it.',
  ];

  // A verb or adjective is on the card in its dictionary form, so what is
  // asked about it is its forms, and speech levels show in the endings. A noun
  // has no endings, so it is asked about its register instead. A sentence has
  // a speech level whatever the word is.

  @override
  List<String> wordFirst({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => [
    _origin(word),
    if (hasSentence) _sentenceGrammar,
    if (verbOrAdjective) _irregular(word) else _register(word),
    if (verbOrAdjective) _anotherExample(word),
    if (verbOrAdjective) _speechLevels(word),
    if (hasSentence) _sentenceSpeechLevel,
    if (!verbOrAdjective) _anotherExample(word),
  ];

  @override
  List<String> wordFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => [
    if (hasSentence) _sentenceSpeechLevel,
    if (hasSentence) _sentenceExpressions,
    if (verbOrAdjective) _irregular(word),
    _otherUses(word),
    _anotherExample(word),
    verbOrAdjective ? _conjugatedSounds(word) : _pronunciation(word),
    if (verbOrAdjective) _speechLevels(word) else _register(word),
    verbOrAdjective ? _quizInSentences(word) : _quiz(word),
    _similarWords(word),
  ];

  static String _origin(String word) =>
      'Is "$word" Sino-Korean (Hanja) or native Korean?';

  static const _sentenceGrammar =
      "Break down this sentence's grammar and particles.";

  static const _sentenceSpeechLevel =
      'What speech level is this sentence in? Show the other levels.';

  static const _sentenceExpressions =
      'Which useful phrases from this sentence can I reuse?';

  static String _otherUses(String word) => 'What other ways can I use "$word"?';

  static String _register(String word) =>
      'What register is "$word"? Is there a more polite word for it?';

  static String _speechLevels(String word) =>
      'Show "$word" in the different speech levels.';

  static String _irregular(String word) =>
      'Is "$word" irregular? If so, how does it change?';

  static String _pronunciation(String word) =>
      'How is "$word" pronounced? Which sound rules apply?';

  static String _conjugatedSounds(String word) =>
      'Which sound rules affect "$word" when it conjugates?';

  static String _quiz(String word) =>
      'Quiz me on "$word" with 3 short questions.';

  static String _quizInSentences(String word) =>
      'Quiz me on "$word" in sentences, 3 questions.';

  static String _similarWords(String word) =>
      'How is "$word" different from similar words?';

  static String _anotherExample(String word) =>
      'Show me more example sentences with "$word".';
}
