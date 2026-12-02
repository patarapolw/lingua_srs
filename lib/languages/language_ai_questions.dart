import 'language_support.dart';

/// The questions the AI chats ask about the words of one language
/// ([LanguageSupport.aiQuestions]), and what the AI is told about it.
abstract class LanguageAiQuestions {
  const LanguageAiQuestions();

  /// The English name of the language.
  String get name;

  /// What a lesson can call the language instead of its code, lower case.
  List<String> get names => [name.toLowerCase()];

  /// A line telling the AI what kind of follow-up questions are the most
  /// useful to a learner of this language.
  String get practicalFocus;

  /// A few short questions that show the AI the style that is wanted.
  List<String> get exampleQuestions;

  /// Whether [word] looks like a verb or adjective in its dictionary form, for
  /// when the data does not say. A guess that can be wrong.
  bool looksLikeVerbOrAdjective(String word);

  /// Whether [text] has words written in this language.
  bool hasTargetText(String text);

  /// For a chat with no messages. `AiQuestionSuggestions.maxQuestions` of them
  /// are shown, from the first.
  List<String> wordFirst({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  });

  /// For a chat with messages, most useful first.
  List<String> wordFollowUps({
    required String word,
    required bool hasSentence,
    required bool verbOrAdjective,
  });
}
