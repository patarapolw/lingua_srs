import '../../models/suggested_question_tap.dart';
import '../../models/typed_question.dart';
import 'ai_question_suggestions.dart';

/// Counts the questions the AI chats offer as buttons that were tapped and
/// sent as they were, so that it can be told which ones are used (#340).
///
/// A question edited before it is sent counts as typed (`TypedQuestions`),
/// and one offered because it was typed before counts there too, so neither
/// is counted here. Counts are kept per language as typed questions are
/// ([AiQuestionSuggestions.learnerKey]) and per chat kind.
abstract final class SuggestedQuestionTaps {
  /// The id of the count [question] adds to. A fixed question has its own,
  /// from its text with [subject] (the chat's word or lesson title) taken
  /// out; the AI's questions share one per language and chat kind.
  static String id({
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionSource source,
    String? template,
  }) => [
    AiQuestionSuggestions.learnerKey(language),
    scope.name,
    source.name,
    if (source == SuggestedQuestionSource.fixed)
      (template ?? '')
          .split(scope.placeholder)
          .map(AiQuestionSuggestions.questionKey)
          .join('{}'),
  ].join(':');

  /// [question] with [subject] replaced by [scope]'s placeholder.
  static String template({
    required String question,
    required String subject,
    required TypedQuestionScope scope,
  }) {
    final text = question.trim().replaceAll(RegExp(r'\s+'), ' ');
    final name = subject.trim();
    if (name.isEmpty) return text;
    return text.replaceAll(
      RegExp(RegExp.escape(name), caseSensitive: false),
      scope.placeholder,
    );
  }

  /// [counts] with one more tap on [question], sent at [now] in a chat about
  /// [subject]. [counts] is returned unchanged for an empty question.
  static Map<String, SuggestedQuestionTap> recordTap(
    Map<String, SuggestedQuestionTap> counts, {
    required String question,
    required String subject,
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionSource source,
    required DateTime now,
  }) {
    if (AiQuestionSuggestions.questionKey(question).isEmpty) return counts;
    final fixedText = source == SuggestedQuestionSource.fixed
        ? template(question: question, subject: subject, scope: scope)
        : null;
    final code = AiQuestionSuggestions.learnerKey(language);
    final key = id(
      language: code,
      scope: scope,
      source: source,
      template: fixedText,
    );
    final existing = counts[key];
    return {
      ...counts,
      key:
          existing?.copyWith(
            template: fixedText,
            uses: existing.uses + 1,
            lastUsed: now,
          ) ??
          SuggestedQuestionTap(
            language: code,
            scope: scope,
            source: source,
            template: fixedText,
            uses: 1,
            lastUsed: now,
          ),
    };
  }
}
