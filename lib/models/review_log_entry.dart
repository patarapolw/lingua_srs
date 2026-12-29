import 'saved_time.dart';
import 'srs_card.dart';
import 'vocab_item.dart';

/// The kind of study session a review was made in. Only sessions whose
/// ratings change a card's schedule are logged: a review session, *Cram and
/// Update Schedules*, and the new cards of *Learn New Words*. Their repeats
/// of a card within the session are logged too, marked as not scheduled
/// ([ReviewLogEntry.scheduled]).
///
/// [imported] is no session: it marks the one entry a card gets for the
/// reviews made in another app before it was imported, such as Pleco's
/// (#426), with what that app kept of them ([ReviewLogEntry.imported]).
enum ReviewSessionKind { review, cram, learnNew, imported }

/// A card's reviews in another app, as an [ReviewSessionKind.imported]
/// entry of the review log keeps them (#426): what the app gives, as it
/// gives it. Pleco keeps the grades but no time for each, only the first
/// and the last, so they can't go into an FSRS fit as they are; they tell
/// how often the card was failed and where its schedule starts from.
class ImportedHistory {
  const ImportedHistory({
    required this.source,
    required this.firstReviewed,
    required this.grades,
    required this.interval,
    required this.ease,
    required this.lapses,
  });

  /// The app the reviews were made in, such as `pleco`.
  final String source;

  /// When the card was first reviewed there. The entry's `at` is when it
  /// was last reviewed there.
  final DateTime firstReviewed;

  /// The grades given, oldest first, on [source]'s own scale: Pleco's is 1
  /// to 6, where 6 is easy, 5 right, 4 right but hard, and 1 to 3 wrong.
  /// Empty when the app keeps none.
  final List<int> grades;

  /// The interval in days the app had the card on.
  final int interval;

  /// The app's ease, as an SM-2 ease factor (Pleco's `difficulty` 100 is
  /// 2.5).
  final double ease;

  /// How many times the app counted the card wrong (Pleco's `incorrect`).
  final int lapses;

  Map<String, dynamic> toJson() => {
    'source': source,
    'firstReviewed': savedTime(firstReviewed),
    'grades': grades,
    'interval': interval,
    'ease': double.parse(ease.toStringAsFixed(2)),
    'lapses': lapses,
  };

  factory ImportedHistory.fromJson(Map<String, dynamic> json) {
    final source = json['source'];
    final firstReviewed = json['firstReviewed'] is String
        ? tryLoadedTime(json['firstReviewed'])
        : null;
    final grades = json['grades'];
    final interval = json['interval'];
    final ease = json['ease'];
    final lapses = json['lapses'];
    if (source is! String ||
        firstReviewed == null ||
        grades is! List ||
        grades.any((grade) => grade is! int) ||
        interval is! int ||
        ease is! num ||
        lapses is! int) {
      throw const FormatException('Invalid imported history in the log.');
    }
    return ImportedHistory(
      source: source,
      firstReviewed: firstReviewed,
      grades: List<int>.unmodifiable(grades),
      interval: interval,
      ease: ease.toDouble(),
      lapses: lapses,
    );
  }
}

/// What a card's schedule was at one moment: before or after a review.
class ReviewCardState {
  const ReviewCardState({
    required this.status,
    required this.interval,
    required this.repetitions,
    required this.ease,
    required this.lapses,
    required this.due,
    this.againHistory,
  });

  ReviewCardState.of(SrsCard card)
    : status = card.status,
      interval = card.interval,
      repetitions = card.repetitions,
      ease = card.easeFactor,
      lapses = card.lapses,
      due = card.dueDate,
      againHistory = card.againHistory;

  final SrsStatus status;

  /// In days. After Again it is 0; after Hard it is the hidden interval the
  /// next review grows from, while the card comes back in 12 h ([due]).
  final int interval;
  final int repetitions;
  final double ease;
  final int lapses;
  final DateTime due;

  /// The card's [SrsCard.againHistory], to compare leech rules (#651): it
  /// holds reviews the log doesn't have, from before the log or made on
  /// another device. Null when the card kept none, so its history came from
  /// [lapses], and in entries from before this was logged.
  final String? againHistory;

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'interval': interval,
    'repetitions': repetitions,
    // Ease moves in steps of 0.05, so two decimals keep it exact without
    // the float noise of repeated steps (2.0999999999999996).
    'ease': double.parse(ease.toStringAsFixed(2)),
    'lapses': lapses,
    'due': savedTime(due),
    'againHistory': ?againHistory,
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
    final againHistory = json['againHistory'];
    if (status == null ||
        interval is! int ||
        repetitions is! int ||
        ease is! num ||
        lapses is! int ||
        due == null ||
        (againHistory != null && againHistory is! String)) {
      throw const FormatException('Invalid card state in the review log.');
    }
    return ReviewCardState(
      status: status,
      interval: interval,
      repetitions: repetitions,
      ease: ease.toDouble(),
      lapses: lapses,
      due: due,
      againHistory: againHistory as String?,
    );
  }
}

/// How much help a card gave when it was rated, as sizes and never the text.
/// A change between two reviews shows that the word was worked on in between,
/// so a leech that got a new hint can be told from one learned by reviews
/// alone (#651).
class ReviewHelp {
  const ReviewHelp({
    required this.hint,
    required this.notes,
    required this.examples,
  });

  /// The help [vocab] gives on [card].
  ReviewHelp.of(VocabItem vocab, SrsCard card)
    : hint = vocab.frontHintFor(card.direction).trim().length,
      notes = vocab.notes.trim().length + card.backNotes.trim().length,
      examples = vocab.sentenceIds.length;

  /// The length of the hint on the card's front.
  final int hint;

  /// The length of the word's notes and the card's own together.
  final int notes;

  /// How many example sentences the word has.
  final int examples;

  Map<String, dynamic> toJson() => {
    'hint': hint,
    'notes': notes,
    'examples': examples,
  };

  factory ReviewHelp.fromJson(Map<String, dynamic> json) {
    final hint = json['hint'];
    final notes = json['notes'];
    final examples = json['examples'];
    if (hint is! int || notes is! int || examples is! int) {
      throw const FormatException('Invalid help in the review log.');
    }
    return ReviewHelp(hint: hint, notes: notes, examples: examples);
  }
}

/// One rating that changed a card's schedule, kept in the review log (#339)
/// to measure how well the scheduler works: retention by interval, how ease
/// moves, and what FSRS would have done with the same reviews.
///
/// A card's repeats within a session, after Again, change no schedule but are
/// logged too, with [scheduled] false: FSRS-6 and FSRS-7 learn short-term
/// memory from same-day reviews, while an SM-2 analysis leaves them out.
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
    this.help,
    this.imported,
    this.scheduled = true,
  });

  /// The entry for a card's reviews in another app before it was imported
  /// (#426): [imported] keeps what the app gives. The entry is dated with
  /// the last of those reviews and rated with its grade. It has no
  /// [lastReviewed] and no [before], as that app keeps no time for each
  /// review, and [after] is the state the import gives a new card, which a
  /// replay starts from.
  ReviewLogEntry.fromImport({
    required this.at,
    required this.cardId,
    required this.wordId,
    required this.direction,
    required this.language,
    required this.rating,
    required this.after,
    required ImportedHistory this.imported,
  }) : session = ReviewSessionKind.imported,
       lastReviewed = null,
       before = null,
       thinkMs = null,
       answerMs = null,
       help = null,
       scheduled = true;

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

  /// When the card was reviewed before this, or null for its first review
  /// and for an [imported] entry.
  final DateTime? lastReviewed;

  /// The card's state before the rating; null only for an [imported] entry.
  final ReviewCardState? before;
  final ReviewCardState after;

  /// Milliseconds from showing the card to showing its answer, and from
  /// showing the answer to rating it. Null when not measured. A slow Good is
  /// the closest thing to a Hard, which is rarely pressed.
  final int? thinkMs;
  final int? answerMs;

  /// The hint, notes and examples the card had. Null for an [imported]
  /// entry, and in entries from before this was logged.
  final ReviewHelp? help;

  /// What another app kept of the card's reviews, for the entry marked
  /// [ReviewSessionKind.imported]; null for every other entry.
  final ImportedHistory? imported;

  /// Whether the rating changed the card's schedule. False for a repeat of a
  /// card in the session it was already rated in, as after Again: the card
  /// keeps the schedule its first rating gave, so [before] and [after] are
  /// both that schedule, and [lastReviewed] is the card's previous rating,
  /// the first or an earlier repeat. Written to JSON only when false, so
  /// entries from before repeats were logged read as scheduled, which they
  /// all were.
  final bool scheduled;

  /// Whether this entry stands for reviews made in another app ([imported])
  /// rather than a rating in this one. Undo and re-rating leave it alone.
  bool get isImported => session == ReviewSessionKind.imported;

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
        help: help,
        imported: imported,
        scheduled: scheduled,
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
    if (before != null) 'before': before!.toJson(),
    'after': after.toJson(),
    if (thinkMs != null) 'thinkMs': thinkMs,
    if (answerMs != null) 'answerMs': answerMs,
    if (help != null) 'help': help!.toJson(),
    if (imported != null) 'imported': imported!.toJson(),
    if (!scheduled) 'scheduled': false,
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
    final help = json['help'];
    final imported = json['imported'];
    final scheduled = json['scheduled'];
    final isImported = session == ReviewSessionKind.imported;
    if (at == null ||
        cardId is! String ||
        cardId.isEmpty ||
        (wordId != null && wordId is! String) ||
        (language != null && language is! String) ||
        direction == null ||
        rating == null ||
        session == null ||
        (lastReviewedText != null && lastReviewed == null) ||
        (isImported ? before != null : before is! Map) ||
        (isImported ? imported is! Map : imported != null) ||
        after is! Map ||
        (thinkMs != null && thinkMs is! int) ||
        (answerMs != null && answerMs is! int) ||
        (help != null && help is! Map) ||
        (scheduled != null && scheduled is! bool) ||
        (isImported && scheduled == false)) {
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
      before: before is Map
          ? ReviewCardState.fromJson(Map<String, dynamic>.from(before))
          : null,
      after: ReviewCardState.fromJson(Map<String, dynamic>.from(after)),
      thinkMs: thinkMs as int?,
      answerMs: answerMs as int?,
      help: help is Map
          ? ReviewHelp.fromJson(Map<String, dynamic>.from(help))
          : null,
      imported: imported is Map
          ? ImportedHistory.fromJson(Map<String, dynamic>.from(imported))
          : null,
      scheduled: scheduled as bool? ?? true,
    );
  }
}
