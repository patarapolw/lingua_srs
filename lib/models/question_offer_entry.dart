import 'saved_time.dart';
import 'typed_question.dart';

/// What kind of question a chip offered in an AI chat.
enum OfferedChipKind {
  /// One the learner typed before in a chat like this one.
  typed,

  /// One of the app's fixed questions.
  fixed,

  /// One the AI suggested after the last answer.
  ai,
}

/// One chip an AI chat showed, in the question-offer log (#340).
class OfferedChip {
  const OfferedChip.typed()
    : kind = OfferedChipKind.typed,
      template = null,
      recent = null,
      text = null;

  /// A fixed question: its [template], with the word or lesson title as the
  /// scope's placeholder, and [recent], its count of taps on this turn in
  /// the last days, as the order was worked out from
  /// (`SuggestedQuestionTaps.recentCount`).
  const OfferedChip.fixed({
    required String this.template,
    required int this.recent,
  }) : kind = OfferedChipKind.fixed,
       text = null;

  /// A question the AI suggested, with its [text]: the chat keeps the
  /// answers but not the suggestions shown under them.
  const OfferedChip.ai(String this.text)
    : kind = OfferedChipKind.ai,
      template = null,
      recent = null;

  final OfferedChipKind kind;

  /// The fixed question with the placeholder; null for any other kind.
  final String? template;

  /// How many times the fixed question was tapped on this turn in the last
  /// `SuggestedQuestionTap.recentDays` days; null for any other kind.
  final int? recent;

  /// The AI's question; null for any other kind.
  final String? text;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    if (template != null) 'template': template,
    if (recent != null) 'recent': recent,
    if (text != null) 'text': text,
  };

  factory OfferedChip.fromJson(Map<String, dynamic> json) {
    final template = json['template'];
    final recent = json['recent'];
    final text = json['text'];
    switch (json['kind']) {
      case 'typed' when template == null && recent == null && text == null:
        return const OfferedChip.typed();
      case 'fixed'
          when template is String &&
              recent is int &&
              recent >= 0 &&
              text == null:
        return OfferedChip.fixed(template: template, recent: recent);
      case 'ai' when text is String && template == null && recent == null:
        return OfferedChip.ai(text);
    }
    throw const FormatException('Invalid offered chip.');
  }
}

/// How a turn of an AI chat that offered questions ended.
enum QuestionOfferOutcome {
  /// A chip was tapped and its question sent as it was.
  chip,

  /// A question picked from the list *More…* opens was sent as it was.
  sheet,

  /// A question picked from a chip or the list was changed before it was
  /// sent.
  edited,

  /// The learner sent a question of their own, or one asked before in the
  /// chat (*Ask again*), with the chips showing.
  typed,

  /// The chat was closed with nothing sent.
  closed,
}

/// One turn of an AI chat that offered questions, in the question-offer log
/// (#340): what was shown, in what order, and what the learner did with it,
/// so that a later look at the order of the questions can tell a habit from
/// the pull of the first chip.
///
/// Written when a question is sent or the chat is closed with nothing sent.
/// Recorded only while `QuestionLog.enabled`, on the device, and kept in
/// backups; not synced. See `QuestionLog`.
class QuestionOfferEntry {
  const QuestionOfferEntry({
    required this.at,
    required this.discussionId,
    required this.turn,
    required this.language,
    required this.scope,
    required this.shown,
    required this.outcome,
    this.wordId,
    this.lessonId,
    this.panelOpened,
    this.moreOffered = false,
    this.moreOpened = 0,
    this.chip,
    this.morePicked,
  });

  /// When the turn ended.
  final DateTime at;

  final String discussionId;

  /// How many questions the chat had before this turn's: 0 for a new chat's
  /// first questions. It joins the entry to the chat's messages, which keep
  /// the question and the answer.
  final int turn;

  /// The language being learned, as `AiQuestionSuggestions.learnerKey`
  /// gives it.
  final String language;
  final TypedQuestionScope scope;

  /// The word a word chat is about; null for a lesson chat or a word that is
  /// not known.
  final String? wordId;

  /// The lesson a lesson chat is about; null for a word chat.
  final String? lessonId;

  /// The chips, in the order shown when the question was picked, or when the
  /// turn ended if none was.
  final List<OfferedChip> shown;

  /// Whether the follow-up panel was open at any time during the turn:
  /// chips in a closed panel weren't seen. Null for a new chat's first
  /// questions, which have no panel.
  final bool? panelOpened;

  /// Whether a *More…* chip was offered after the chips.
  final bool moreOffered;

  /// How many times the list *More…* opens was opened.
  final int moreOpened;

  /// The position in [shown] of the chip last picked, counting from 0; null
  /// when none was, or a question was picked from the list after it.
  final int? chip;

  /// The position in the list *More…* opens of the question last picked
  /// there, counting from 0; null when none was, or a chip was picked after
  /// it.
  final int? morePicked;

  final QuestionOfferOutcome outcome;

  Map<String, dynamic> toJson() => {
    'at': savedTime(at),
    'discussionId': discussionId,
    'turn': turn,
    'language': language,
    'scope': scope.name,
    if (wordId != null) 'wordId': wordId,
    if (lessonId != null) 'lessonId': lessonId,
    'shown': [for (final chip in shown) chip.toJson()],
    if (panelOpened != null) 'panelOpened': panelOpened,
    'more': {
      'offered': moreOffered,
      'opened': moreOpened,
      if (morePicked != null) 'picked': morePicked,
    },
    'outcome': outcome.name,
    if (chip != null) 'chip': chip,
  };

  factory QuestionOfferEntry.fromJson(Map<String, dynamic> json) {
    T? named<T extends Enum>(List<T> values, Object? name) =>
        values.where((value) => value.name == name).firstOrNull;
    final at = json['at'] is String ? tryLoadedTime(json['at']) : null;
    final discussionId = json['discussionId'];
    final turn = json['turn'];
    final language = json['language'];
    final scope = named(TypedQuestionScope.values, json['scope']);
    final wordId = json['wordId'];
    final lessonId = json['lessonId'];
    final shown = json['shown'];
    final panelOpened = json['panelOpened'];
    final more = json['more'];
    final outcome = named(QuestionOfferOutcome.values, json['outcome']);
    final chip = json['chip'];
    final offered = more is Map ? more['offered'] : null;
    final opened = more is Map ? more['opened'] : null;
    final picked = more is Map ? more['picked'] : null;
    if (at == null ||
        discussionId is! String ||
        discussionId.isEmpty ||
        turn is! int ||
        turn < 0 ||
        language is! String ||
        scope == null ||
        (wordId != null && wordId is! String) ||
        (lessonId != null && lessonId is! String) ||
        shown is! List ||
        (panelOpened != null && panelOpened is! bool) ||
        offered is! bool ||
        opened is! int ||
        opened < 0 ||
        (picked != null && (picked is! int || picked < 0)) ||
        outcome == null ||
        (chip != null && (chip is! int || chip < 0 || chip >= shown.length))) {
      throw const FormatException('Invalid question offer entry.');
    }
    return QuestionOfferEntry(
      at: at,
      discussionId: discussionId,
      turn: turn,
      language: language,
      scope: scope,
      wordId: wordId as String?,
      lessonId: lessonId as String?,
      shown: [
        for (final item in shown)
          item is Map
              ? OfferedChip.fromJson(Map<String, dynamic>.from(item))
              : throw const FormatException('Invalid offered chip.'),
      ],
      panelOpened: panelOpened as bool?,
      moreOffered: offered,
      moreOpened: opened,
      morePicked: picked as int?,
      outcome: outcome,
      chip: chip as int?,
    );
  }
}
