import 'language_support.dart';

/// What the AI chats ask about the words of one language and tell the AI
/// about it ([LanguageSupport.aiQuestions]). Every language gets the same
/// first questions and follow-ups (`AiQuestionSuggestions`); a language with
/// its own rules adds follow-ups of its own ([languageFollowUps]) and says
/// more about itself to the AI. A language without a subclass gets
/// [NeutralAiQuestions].
abstract class LanguageAiQuestions {
  const LanguageAiQuestions();

  /// The English name of the language.
  String get name;

  /// What a lesson can call the language instead of its code, lower case.
  List<String> get names => [name.toLowerCase()];

  /// A line telling the AI what kind of follow-up questions are the most
  /// useful to a learner of this language.
  String get practicalFocus =>
      'Favor practical use: common, natural ways to use a word, useful '
      'expressions, how it sounds, and how native speakers actually say it.';

  /// A few short questions that show the AI the style that is wanted.
  List<String> get exampleQuestions => const [
    'How else can I use this word?',
    'How else could I say "[short phrase]"?',
    'What are common mistakes with this word?',
    'Is this word formal or casual?',
    'Show me a short dialogue using it.',
  ];

  /// Whether [word] looks like a verb or adjective in its dictionary form, for
  /// when the data does not say. A guess that can be wrong; false when
  /// nothing in how the language is written tells.
  bool looksLikeVerbOrAdjective(String word) => false;

  /// Whether [text] has words written in this language. False when the
  /// language's script does not tell it apart from the learner's.
  bool hasTargetText(String text) => false;

  /// The question that breaks down the grammar of the card's sentence.
  String get sentenceGrammar => "Break down this sentence's grammar.";

  /// Follow-up questions only this language has, offered after the ones every
  /// language has, most useful first.
  List<String> languageFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => const [];

  /// The questions for an entry with [categories] (its part of speech and
  /// its sections). These ones, unless the language asks something else about
  /// a kind of entry.
  LanguageAiQuestions forCategories(Iterable<String> categories) => this;

  /// The first questions about [word], in place of the ones every language
  /// has about a word, most useful first. Null to ask those.
  List<String>? ownFirstQuestions(String word) => null;

  /// What the entry is called on screen and to the AI, when it isn't a word.
  /// Null for a word.
  String? get entryKind => null;

  /// What a chat's system prompt says about [word] when it isn't a word: what
  /// it is, and how to answer about it. Null for a word.
  String? entryInstructions(String word) => null;
}

/// The questions of a language with none of its own, named [name].
class NeutralAiQuestions extends LanguageAiQuestions {
  const NeutralAiQuestions(this.name);

  @override
  final String name;
}
