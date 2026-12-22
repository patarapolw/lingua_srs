import 'saved_time.dart';
import 'typed_question.dart';

/// Where a question the app offered as a button came from.
enum SuggestedQuestionSource {
  /// One of the app's fixed questions.
  fixed,

  /// One the AI suggested after an answer.
  ai,
}

/// Which turn of an AI chat a tapped question was offered on (#340).
enum SuggestedQuestionTurn {
  /// Among a new chat's first questions, before anything was asked.
  first,

  /// Among the follow-ups offered after an answer.
  followUp,
}

/// How often a question the app offered was tapped and sent as it was.
///
/// Counted to learn which suggestions are used, and to put the fixed questions
/// of a new word chat in that order (#481). It is saved on the device and in backups, not synced. A fixed
/// question is counted on its own, with the word or lesson title as
/// [scope]'s placeholder. The AI's questions are worded differently each
/// time, so they share one count per language and chat kind, with no
/// [template]. Taps on a new chat's first questions and on follow-ups after
/// an answer are counted apart ([turn]), since only the first ones order the
/// first questions. See `SuggestedQuestionTaps`.
class SuggestedQuestionTap {
  const SuggestedQuestionTap({
    required this.language,
    required this.scope,
    required this.source,
    required this.template,
    required this.uses,
    required this.lastUsed,
    this.turn = SuggestedQuestionTurn.first,
    this.daily = const {},
  });

  /// How many days of taps [recentUses] counts (#481). A week: in the chats
  /// behind #481, the question asked first changed from one week to the
  /// next, and 30 days kept the old one on top for weeks.
  static const recentDays = 7;

  /// How many days of taps [daily] keeps: more than [recentDays], so that
  /// the window can be checked again later against real taps (#340).
  static const keptDays = 90;

  /// The language being learned, as `AiQuestionSuggestions.learnerKey`
  /// gives it: `ko`, `zh` for every Mandarin region, `yue`, `en-gb`.
  final String language;
  final TypedQuestionScope scope;
  final SuggestedQuestionSource source;

  /// The turn the question was tapped on. A count saved before turns were
  /// counted apart has none, and is read as [SuggestedQuestionTurn.first].
  final SuggestedQuestionTurn turn;

  /// The fixed question, with the word or lesson title as [scope]'s
  /// placeholder. Null for [SuggestedQuestionSource.ai].
  final String? template;

  /// How many times it was sent, ever.
  final int uses;
  final DateTime lastUsed;

  /// How many times it was sent on each of the last [keptDays] days, by
  /// local calendar day ([dayKey]). Older days are dropped at the next tap.
  /// Empty for a count saved before it was kept (#481).
  final Map<String, int> daily;

  /// [time]'s local calendar day as a key of [daily]: `2026-12-21`.
  static String dayKey(DateTime time) {
    final day = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${day.year}-${two(day.month)}-${two(day.day)}';
  }

  /// The first of the [days] days that end on [last]'s day.
  static String _firstDay(DateTime last, int days) {
    final today = last.toLocal();
    return dayKey(DateTime(today.year, today.month, today.day - (days - 1)));
  }

  /// How many times it was sent in the [recentDays] days that end on
  /// [last]'s day, that day included.
  int recentUses(DateTime last) {
    final first = _firstDay(last, recentDays);
    var total = 0;
    for (final MapEntry(:key, :value) in daily.entries) {
      if (key.compareTo(first) >= 0) total += value;
    }
    return total;
  }

  /// This count with one more tap at [now]: in [uses], [lastUsed] and
  /// [daily], from which days past [keptDays] are dropped.
  SuggestedQuestionTap tappedAt(DateTime now, {String? template}) {
    final first = _firstDay(now, keptDays);
    final today = dayKey(now);
    return copyWith(
      template: template,
      uses: uses + 1,
      lastUsed: now,
      daily: {
        for (final MapEntry(:key, :value) in daily.entries)
          if (key.compareTo(first) >= 0 && key != today) key: value,
        today: (daily[today] ?? 0) + 1,
      },
    );
  }

  SuggestedQuestionTap copyWith({
    String? template,
    int? uses,
    DateTime? lastUsed,
    Map<String, int>? daily,
  }) => SuggestedQuestionTap(
    language: language,
    scope: scope,
    source: source,
    turn: turn,
    template: template ?? this.template,
    uses: uses ?? this.uses,
    lastUsed: lastUsed ?? this.lastUsed,
    daily: daily ?? this.daily,
  );

  Map<String, dynamic> toJson() => {
    'language': language,
    'scope': scope.name,
    'source': source.name,
    'turn': turn.name,
    if (template != null) 'template': template,
    'uses': uses,
    'lastUsed': savedTime(lastUsed),
    if (daily.isNotEmpty) 'daily': daily,
  };

  factory SuggestedQuestionTap.fromJson(Map<String, dynamic> json) {
    final language = json['language'];
    final template = json['template'];
    final uses = json['uses'];
    final lastUsed = json['lastUsed'];
    final scope = TypedQuestionScope.values
        .where((value) => value.name == json['scope'])
        .firstOrNull;
    final source = SuggestedQuestionSource.values
        .where((value) => value.name == json['source'])
        .firstOrNull;
    final turn = switch (json['turn']) {
      null => SuggestedQuestionTurn.first,
      final Object name =>
        SuggestedQuestionTurn.values
            .where((value) => value.name == name)
            .firstOrNull,
    };
    final parsedLastUsed = lastUsed is String ? tryLoadedTime(lastUsed) : null;
    final daily = _parseDaily(json['daily']);
    final validTemplate = switch (source) {
      SuggestedQuestionSource.fixed =>
        template is String && template.trim().isNotEmpty,
      SuggestedQuestionSource.ai => template == null,
      null => false,
    };
    if (language is! String ||
        language.isEmpty ||
        scope == null ||
        source == null ||
        turn == null ||
        !validTemplate ||
        uses is! int ||
        uses < 1 ||
        parsedLastUsed == null ||
        daily == null) {
      throw const FormatException('Invalid suggested question tap.');
    }
    return SuggestedQuestionTap(
      language: language,
      scope: scope,
      source: source,
      turn: turn,
      template: template as String?,
      uses: uses,
      lastUsed: parsedLastUsed,
      daily: daily,
    );
  }

  /// [daily] as saved, empty when it is missing, or null when it is not
  /// days with a positive count each.
  static Map<String, int>? _parseDaily(Object? value) {
    if (value == null) return const {};
    if (value is! Map) return null;
    final daily = <String, int>{};
    for (final MapEntry(:key, :value) in value.entries) {
      if (key is! String ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key) ||
          value is! int ||
          value < 1) {
        return null;
      }
      daily[key] = value;
    }
    return daily;
  }
}
