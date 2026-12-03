import 'saved_time.dart';
import 'srs_card.dart';

/// The kind of study session a review was made in. Only sessions whose
/// ratings change a card's schedule are logged: a review session, *Cram and
/// Update Schedules*, and the new cards of *Learn New Words*.
enum ReviewSessionKind { review, cram, learnNew }

/// What a card's schedule was at one moment: before or after a review.
class ReviewCardState {
  const ReviewCardState({
    required this.status,
    required this.interval,
    required this.repetitions,
    required this.ease,
    required this.lapses,
    required this.due,
  });

  ReviewCardState.of(SrsCard card)
    : status = card.status,
      interval = card.interval,
      repetitions = card.repetitions,
      ease = card.easeFactor,
      lapses = card.lapses,
      due = card.dueDate;

  final SrsStatus status;

  /// In days. After Again it is 0; after Hard it is the hidden interval the
  /// next review grows from, while the card comes back in 12 h ([due]).
  final int interval;
  final int repetitions;
  final double ease;
  final int lapses;
  final DateTime due;

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'interval': interval,
    'repetitions': repetitions,
    // Ease moves in steps of 0.05, so two decimals keep it exact without
    // the float noise of repeated steps (2.0999999999999996).
    'ease': double.parse(ease.toStringAsFixed(2)),
    'lapses': lapses,
    'due': savedTime(due),
  };

  factory ReviewCardState.fromJson(Map<String, dynamic> json) {
    final status = SrsStatus.values
        .where((value) => value.name == json['status'])
        .firstOrNull;
    final interval = json['interval'];
    final repetitions = json['repetitions'];
    final ease = json['ease'];
    final lapses = json['lapses'];
    final due = json['due'] is String ? tryLoadedTime(json['due']) : null;
    if (status == null ||
        interval is! int ||
        repetitions is! int ||
        ease is! num ||
        lapses is! int ||
        due == null) {
      throw const FormatException('Invalid card state in the review log.');
    }
    return ReviewCardState(
      status: status,
      interval: interval,
      repetitions: repetitions,
      ease: ease.toDouble(),
      lapses: lapses,
      due: due,
    );
  }
}

/// One rating that changed a card's schedule, kept in the review log (#339)
/// to measure how well the scheduler works: retention by interval, how ease
/// moves, and what FSRS would have done with the same reviews.
///
/// Recorded only while `ReviewLog.enabled`, on the device, and kept in
/// backups; not synced. See `ReviewLog`.
class ReviewLogEntry {
  const ReviewLogEntry({
    required this.at,
    required this.cardId,
    required this.wordId,
    required this.direction,
    required this.language,
    required this.rating,
    required this.session,
    required this.lastReviewed,
    required this.before,
    required this.after,
    this.thinkMs,
    this.answerMs,
  });

  /// When the rating was given. It is also the entry's id: undo and re-rating
  /// find the entry by it.
  final DateTime at;
  final String cardId;
  final String? wordId;
  final CardDirection direction;

  /// The lesson's language key (`ko`, `zh-cn`), or null when the card was in
  /// no lesson.
  final String? language;
  final SrsRating rating;
  final ReviewSessionKind session;

  /// When the card was reviewed before this, or null for its first review.
  final DateTime? lastReviewed;
  final ReviewCardState before;
  final ReviewCardState after;

  /// Milliseconds from showing the card to showing its answer, and from
  /// showing the answer to rating it. Null when not measured. A slow Good is
  /// the closest thing to a Hard, which is rarely pressed.
  final int? thinkMs;
  final int? answerMs;

  /// Days between the last review and this one, the time the card actually
  /// had, against [before]'s interval, the time it was scheduled for. Null
  /// for a card's first review.
  double? get elapsedDays => lastReviewed == null
      ? null
      : at.difference(lastReviewed!).inMinutes / Duration.minutesPerDay;

  ReviewLogEntry rerated(SrsRating rating, ReviewCardState after) =>
      ReviewLogEntry(
        at: at,
        cardId: cardId,
        wordId: wordId,
        direction: direction,
        language: language,
        rating: rating,
        session: session,
        lastReviewed: lastReviewed,
        before: before,
        after: after,
        thinkMs: thinkMs,
        answerMs: answerMs,
      );

  /// One line of the export as well: [elapsedDays] is written out so a
  /// script reading it does not have to work it out.
  Map<String, dynamic> toJson() => {
    'at': savedTime(at),
    'cardId': cardId,
    if (wordId != null) 'wordId': wordId,
    'direction': direction.name,
    if (language != null) 'language': language,
    'rating': rating.name,
    'session': session.name,
    if (lastReviewed != null) 'lastReviewed': savedTime(lastReviewed!),
    if (elapsedDays != null)
      'elapsedDays': double.parse(elapsedDays!.toStringAsFixed(3)),
    'before': before.toJson(),
    'after': after.toJson(),
    if (thinkMs != null) 'thinkMs': thinkMs,
    if (answerMs != null) 'answerMs': answerMs,
  };

  factory ReviewLogEntry.fromJson(Map<String, dynamic> json) {
    T? named<T extends Enum>(List<T> values, Object? name) =>
        values.where((value) => value.name == name).firstOrNull;
    final at = json['at'] is String ? tryLoadedTime(json['at']) : null;
    final cardId = json['cardId'];
    final wordId = json['wordId'];
    final language = json['language'];
    final direction = named(CardDirection.values, json['direction']);
    final rating = named(SrsRating.values, json['rating']);
    final session = named(ReviewSessionKind.values, json['session']);
    final lastReviewedText = json['lastReviewed'];
    final lastReviewed = lastReviewedText is String
        ? tryLoadedTime(lastReviewedText)
        : null;
    final before = json['before'];
    final after = json['after'];
    final thinkMs = json['thinkMs'];
    final answerMs = json['answerMs'];
    if (at == null ||
        cardId is! String ||
        cardId.isEmpty ||
        (wordId != null && wordId is! String) ||
        (language != null && language is! String) ||
        direction == null ||
        rating == null ||
        session == null ||
        (lastReviewedText != null && lastReviewed == null) ||
        before is! Map ||
        after is! Map ||
        (thinkMs != null && thinkMs is! int) ||
        (answerMs != null && answerMs is! int)) {
      throw const FormatException('Invalid review log entry.');
    }
    return ReviewLogEntry(
      at: at,
      cardId: cardId,
      wordId: wordId as String?,
      direction: direction,
      language: language as String?,
      rating: rating,
      session: session,
      lastReviewed: lastReviewed,
      before: ReviewCardState.fromJson(Map<String, dynamic>.from(before)),
      after: ReviewCardState.fromJson(Map<String, dynamic>.from(after)),
      thinkMs: thinkMs as int?,
      answerMs: answerMs as int?,
    );
  }
}
