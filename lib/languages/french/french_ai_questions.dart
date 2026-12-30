import '../../models/vocab_item.dart';
import '../language_ai_questions.dart';
import 'french_reflexive_verb.dart';
import 'french_word_forms.dart';

/// What French words get in AI chats besides the questions every language has:
/// follow-ups about a noun's gender and article, a verb's `avoir` or `être`,
/// tenses and prepositions, an adjective's place and forms, false friends and
/// silent letters, and what the AI is told about French.
class FrenchAiQuestions extends LanguageAiQuestions {
  const FrenchAiQuestions() : _kind = null;

  const FrenchAiQuestions._of(this._kind);

  /// What the word's categories say it is; null when they don't.
  final _Kind? _kind;

  @override
  String get name => 'French';

  @override
  String get practicalFocus =>
      'Favor practical use: common, natural ways to use a word, useful '
      'expressions, how it sounds where the spelling hides it, and how French '
      'speakers actually say it. '
      'Give a noun with its article, so that its gender shows (la maison), and '
      "say its gender when the article hides it (l'école, feminine). Give a "
      'verb with the preposition it takes. Only call a word a false friend '
      'when it is one.';

  @override
  List<String> get exampleQuestions => const [
    'Is it c\'est or il est here?',
    'How else can I use this word?',
    'How else could I say "[short phrase]"?',
    'What are common mistakes with this word?',
    'Show me a short dialogue using it.',
  ];

  /// A verb with its pronoun (`se lever`), or a word written as an infinitive.
  /// A few nouns are too, such as `dîner`, and are taken for one when nothing
  /// else says they are not.
  @override
  bool looksLikeVerbOrAdjective(String word) => _looksLikeVerb(word);

  static bool _looksLikeVerb(String word) {
    final form = word.trim().toLowerCase();
    return FrenchReflexiveVerb.parse(form) != null ||
        FrenchWordForms.of(form).present.isNotEmpty;
  }

  @override
  LanguageAiQuestions forCategories(Iterable<String> categories) {
    final labels = categories.join(' ').toLowerCase();
    return FrenchAiQuestions._of(
      _adjective.hasMatch(labels)
          ? _Kind.adjective
          : categories.any(VocabItem.isVerbOrAdjective)
          ? _Kind.verb
          : _noun.hasMatch(labels)
          ? _Kind.noun
          : null,
    );
  }

  static final _adjective = RegExp(r'\badj(?:ective)?s?\b');
  static final _noun = RegExp(r'(?<!pro)\bnouns?\b');

  @override
  List<String> languageFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => [
    if (hasSentence) _tuOrVous,
    ...switch (_kind) {
      _Kind.noun => [_rememberGender(word), _article(word)],
      _Kind.adjective => [_place(word), _feminine(word)],
      _ when verbOrAdjective => [
        _avoirOrEtre(word),
        _tenses(word),
        _prepositions(word),
        _isReflexive(word) ? _withoutSe(word) : _withSe(word),
      ],
      _ => const <String>[],
    },
    _falseFriend(word),
    _silentLetters(word),
    verbOrAdjective && _kind != _Kind.adjective
        ? _quizInSentences(word)
        : _quiz(word),
  ];

  static bool _isReflexive(String word) =>
      FrenchReflexiveVerb.parse(word.trim().toLowerCase()) != null;

  static const _tuOrVous =
      'Is this sentence formal or casual? How would I say it the other way?';

  static String _rememberGender(String word) =>
      'How can I remember the gender of "$word"? Does its ending help?';

  static String _article(String word) =>
      'When do I use un or une, le or la, and du or de la with "$word"?';

  static String _place(String word) =>
      'Does "$word" go before or after the noun? Does that change its '
      'meaning?';

  static String _feminine(String word) =>
      'How do the feminine and plural of "$word" look and sound?';

  static String _avoirOrEtre(String word) =>
      'Does "$word" take avoir or être in the passé composé?';

  static String _tenses(String word) =>
      'How does "$word" conjugate? Show the main tenses.';

  static String _prepositions(String word) =>
      'Which prepositions go with "$word", such as à or de?';

  static String _withSe(String word) =>
      'Can "$word" be used with se? How does its meaning change?';

  static String _withoutSe(String word) =>
      'How does "$word" differ from the same verb without se?';

  static String _falseFriend(String word) =>
      'Is "$word" a false friend of an English word?';

  static String _silentLetters(String word) =>
      'How is "$word" pronounced? Which letters are silent?';

  static String _quiz(String word) =>
      'Quiz me on "$word" with 3 short questions.';

  static String _quizInSentences(String word) =>
      'Quiz me on "$word" in sentences, 3 questions.';
}

enum _Kind { noun, verb, adjective }
