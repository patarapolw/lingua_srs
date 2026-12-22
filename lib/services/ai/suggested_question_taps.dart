import '../../models/suggested_question_tap.dart';
import '../../models/typed_question.dart';
import 'ai_question_suggestions.dart';

/// Counts the questions the AI chats offer as buttons that were tapped and
/// sent as they were, so that it can be told which ones are used (#340).
///
/// A question edited before it is sent counts as typed (`TypedQuestions`),
/// and one offered because it was typed before counts there too, so neither
/// is counted here. Counts are kept per language as typed questions are
/// ([AiQuestionSuggestions.learnerKey]), per chat kind, and per turn: a
/// new chat's first questions apart from the follow-ups after an answer.
abstract final class SuggestedQuestionTaps {
  /// The id of the count [question] adds to. A fixed question has its own,
  /// from its text with [subject] (the chat's word or lesson title) taken
  /// out; the AI's questions share one per language and chat kind.
  ///
  /// A follow-up's id has [turn]'s name after [source]'s; a first
  /// question's has none, so a count saved before turns were counted apart
  /// keeps its id and is read as a first question's.
  static String id({
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionSource source,
    SuggestedQuestionTurn turn = SuggestedQuestionTurn.first,
    String? template,
  }) => [
    AiQuestionSuggestions.learnerKey(language),
    scope.name,
    source.name,
    if (turn != SuggestedQuestionTurn.first) turn.name,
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

  /// The fixed [questions] of a chat about [subject] in [language], the one
  /// tapped most often there in the last [SuggestedQuestionTap.recentDays]
  /// days first (#481). Only taps on a new chat's first questions count:
  /// a question tapped as a follow-up after an answer is not moved up the
  /// first questions by it (#340). A tie goes to the one tapped last;
  /// questions not tapped in that time keep their order, after the others.
  /// With no recent taps, [questions] come back in their order.
  ///
  /// The days run back from the latest first-question tap on any fixed
  /// question of [language] and [scope], not from today: after a break from
  /// a language, its questions keep the order they had when the learner
  /// stopped.
  static List<String> mostTappedFirst(
    List<String> questions,
    Map<String, SuggestedQuestionTap> counts, {
    required String subject,
    required String language,
    required TypedQuestionScope scope,
  }) {
    final latest = _latestTap(
      counts,
      language: language,
      scope: scope,
      turn: SuggestedQuestionTurn.first,
    );
    if (latest == null) return questions;
    final found = [
      for (final question in questions)
        counts[id(
          language: language,
          scope: scope,
          source: SuggestedQuestionSource.fixed,
          template: template(
            question: question,
            subject: subject,
            scope: scope,
          ),
        )],
    ];
    final recent = [for (final tap in found) tap?.recentUses(latest) ?? 0];
    final order = List.generate(questions.length, (index) => index);
    order.sort((a, b) {
      final uses = recent[b].compareTo(recent[a]);
      if (uses != 0) return uses;
      if (recent[a] > 0) {
        final last = found[b]!.lastUsed.compareTo(found[a]!.lastUsed);
        if (last != 0) return last;
      }
      return a.compareTo(b);
    });
    return [for (final index in order) questions[index]];
  }

  /// How many times the fixed [question] of a chat about [subject] was
  /// tapped on [turn] in the [SuggestedQuestionTap.recentDays] days that end
  /// on the latest tap on any fixed question of [language], [scope] and
  /// [turn]: for [SuggestedQuestionTurn.first], the count [mostTappedFirst]
  /// ranks by. 0 when it was not tapped then. For the question-offer log
  /// (#340), so the order shown can be worked out again.
  static int recentCount(
    Map<String, SuggestedQuestionTap> counts, {
    required String question,
    required String subject,
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionTurn turn,
  }) {
    final latest = _latestTap(
      counts,
      language: language,
      scope: scope,
      turn: turn,
    );
    if (latest == null) return 0;
    final count =
        counts[id(
          language: language,
          scope: scope,
          source: SuggestedQuestionSource.fixed,
          turn: turn,
          template: template(
            question: question,
            subject: subject,
            scope: scope,
          ),
        )];
    return count?.recentUses(latest) ?? 0;
  }

  /// The latest tap on [turn] on any fixed question of [language] and
  /// [scope], which the recent days run back from; null when there is none.
  static DateTime? _latestTap(
    Map<String, SuggestedQuestionTap> counts, {
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionTurn turn,
  }) {
    final code = AiQuestionSuggestions.learnerKey(language);
    DateTime? latest;
    for (final count in counts.values) {
      if (count.language != code ||
          count.scope != scope ||
          count.source != SuggestedQuestionSource.fixed ||
          count.turn != turn) {
        continue;
      }
      if (latest == null || count.lastUsed.isAfter(latest)) {
        latest = count.lastUsed;
      }
    }
    return latest;
  }

  /// [counts] with one more tap on [question], sent at [now] on [turn] of a
  /// chat about [subject]. [counts] is returned unchanged for an empty
  /// question.
  static Map<String, SuggestedQuestionTap> recordTap(
    Map<String, SuggestedQuestionTap> counts, {
    required String question,
    required String subject,
    required String language,
    required TypedQuestionScope scope,
    required SuggestedQuestionSource source,
    required SuggestedQuestionTurn turn,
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
      turn: turn,
      template: fixedText,
    );
    final existing = counts[key];
    return {
      ...counts,
      key:
          existing?.tappedAt(now, template: fixedText) ??
          SuggestedQuestionTap(
            language: code,
            scope: scope,
            source: source,
            turn: turn,
            template: fixedText,
            uses: 1,
            lastUsed: now,
            daily: {SuggestedQuestionTap.dayKey(now): 1},
          ),
    };
  }
}
