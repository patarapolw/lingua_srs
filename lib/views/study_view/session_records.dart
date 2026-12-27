part of '../study_view.dart';

/// A study-session action that Undo takes back, newest last: a rating
/// ([ReviewHistoryRecord]), [SendToBackRecord], [SuspendRecord] or
/// [ResetRecord]. Wrap up is not one: it is turned on and off on its
/// own ([WrapUpRecord]).
sealed class SessionUndoEntry {}

class ReviewHistoryRecord implements SessionUndoEntry {
  final int queueIndex;
  final SrsCard card;
  final int oldInterval;
  final int oldRepetitions;
  final double oldEaseFactor;
  final DateTime oldDueDate;
  final DateTime? oldLastReviewed;
  final SrsStatus oldStatus;
  final int oldLapses;
  final DateTime? oldLastMistakeDate;
  final SrsRating? oldLastRating;
  SrsRating ratingGiven;
  StudyCardItem? requeuedItem;
  final bool wasInAgainSet;
  final bool wasFirstSessionRating;
  final DateTime? oldMistakesClearedAt;
  final DateTime? oldIntroducedAt;
  final String? oldAgainHistory;

  /// When this rating was counted by [AppProvider.recordCardReview], so that
  /// undo can take the count back. Null when it was not counted (a repeat in
  /// the session, or mistakes practice).
  DateTime? countedAt;

  /// When this repeat in the session was logged by
  /// [AppProvider.recordRepeatReview], so that undo and re-rating can find
  /// its entry in the review log. Null for a first rating, for practice and
  /// while the log is off.
  DateTime? repeatLoggedAt;

  ReviewHistoryRecord({
    required this.queueIndex,
    required this.card,
    required this.oldInterval,
    required this.oldRepetitions,
    required this.oldEaseFactor,
    required this.oldDueDate,
    required this.oldLastReviewed,
    required this.oldStatus,
    required this.oldLapses,
    required this.oldLastMistakeDate,
    required this.oldLastRating,
    required this.ratingGiven,
    this.wasInAgainSet = false,
    this.wasFirstSessionRating = true,
    this.oldMistakesClearedAt,
    this.oldIntroducedAt,
    this.oldAgainHistory,
  });

  /// Must be called BEFORE the review mutates [card].
  factory ReviewHistoryRecord.capture({
    required int queueIndex,
    required SrsCard card,
    required SrsRating rating,
    bool wasInAgainSet = false,
    bool wasFirstSessionRating = true,
  }) => ReviewHistoryRecord(
    queueIndex: queueIndex,
    card: card,
    oldInterval: card.interval,
    oldRepetitions: card.repetitions,
    oldEaseFactor: card.easeFactor,
    oldDueDate: card.dueDate,
    oldLastReviewed: card.lastReviewed,
    oldStatus: card.status,
    oldLapses: card.lapses,
    oldLastMistakeDate: card.lastMistakeDate,
    oldLastRating: card.lastRating,
    ratingGiven: rating,
    wasInAgainSet: wasInAgainSet,
    wasFirstSessionRating: wasFirstSessionRating,
    oldMistakesClearedAt: card.mistakesClearedAt,
    oldIntroducedAt: card.introducedAt,
    oldAgainHistory: card.againHistory,
  );

  void restore() {
    card.interval = oldInterval;
    card.repetitions = oldRepetitions;
    card.easeFactor = oldEaseFactor;
    card.dueDate = oldDueDate;
    card.lastReviewed = oldLastReviewed;
    card.status = oldStatus;
    card.lapses = oldLapses;
    card.lastMistakeDate = oldLastMistakeDate;
    card.lastRating = oldLastRating;
    card.mistakesClearedAt = oldMistakesClearedAt;
    card.introducedAt = oldIntroducedAt;
    card.againHistory = oldAgainHistory;
  }
}

/// The first-pass record that decides each card: of the records flagged as a
/// first session rating, the one at the latest queue position. A card normally
/// has one, but a card reset to New mid-session is rated as a first review
/// again, and must not be counted twice.
Iterable<ReviewHistoryRecord> _decidingFirstPassRecords(
  Iterable<ReviewHistoryRecord> history,
) {
  final latest = <String, ReviewHistoryRecord>{};
  for (final r in history) {
    if (!r.wasFirstSessionRating) continue;
    final current = latest[r.card.id];
    if (current == null || r.queueIndex >= current.queueIndex) {
      latest[r.card.id] = r;
    }
  }
  return latest.values;
}

/// Cards marked Good or Easy on their FIRST pass. Second-pass answers don't
/// count, and a card reset and re-rated this session counts once.
int firstPassRightCount(Iterable<ReviewHistoryRecord> history) =>
    _decidingFirstPassRecords(history)
        .where(
          (r) =>
              r.ratingGiven == SrsRating.good ||
              r.ratingGiven == SrsRating.easy,
        )
        .length;

/// What the session has shown so far, for [NewCardPacing]: first passes
/// of seen cards in all, those since the last new card, and new cards in a
/// row since the last review, in the order they were shown. Repeats of a
/// card rated Again count neither way.
({int reviewsShown, int reviewsSinceNewCard, int newCardsInARow})
newCardPacingCounts(Iterable<ReviewHistoryRecord> history) {
  final firstPasses = [
    for (final r in history)
      if (r.wasFirstSessionRating) r,
  ]..sort((a, b) => a.queueIndex.compareTo(b.queueIndex));
  var reviewsShown = 0;
  var reviewsSinceNewCard = 0;
  var newCardsInARow = 0;
  for (final r in firstPasses) {
    if (r.oldStatus == SrsStatus.isNew) {
      reviewsSinceNewCard = 0;
      newCardsInARow++;
    } else {
      reviewsShown++;
      reviewsSinceNewCard++;
      newCardsInARow = 0;
    }
  }
  return (
    reviewsShown: reviewsShown,
    reviewsSinceNewCard: reviewsSinceNewCard,
    newCardsInARow: newCardsInARow,
  );
}

/// Cards marked Again or Hard on their FIRST pass. Second-pass answers don't
/// count, and a card reset and re-rated this session counts once.
int firstPassWrongCount(Iterable<ReviewHistoryRecord> history) =>
    _decidingFirstPassRecords(history)
        .where(
          (r) =>
              r.ratingGiven == SrsRating.again ||
              r.ratingGiven == SrsRating.hard,
        )
        .length;

/// The rating that currently decides each card, keyed by card id: the answer
/// at the latest queue position, so a re-queued repeat overrides the first
/// pass, and re-rating an earlier position never overrides a later one.
Map<String, SrsRating> latestRatings(Iterable<ReviewHistoryRecord> history) {
  final latest = <String, ReviewHistoryRecord>{};
  for (final r in history) {
    final current = latest[r.card.id];
    if (current == null || r.queueIndex >= current.queueIndex) {
      latest[r.card.id] = r;
    }
  }
  return {for (final e in latest.entries) e.key: e.value.ratingGiven};
}

/// Cards whose latest answer is not Again (mistakes practice completion).
int lastAnswerRightCount(Iterable<ReviewHistoryRecord> history) =>
    latestRatings(history).values.where((r) => r != SrsRating.again).length;

/// Cards whose latest answer is Again, i.e. still to be cleared.
int lastAnswerWrongCount(Iterable<ReviewHistoryRecord> history) =>
    latestRatings(history).values.where((r) => r == SrsRating.again).length;

/// Number of different cards in the queue. A card that was re-queued after
/// Again appears twice in the queue but is still one card. Cards in
/// [leftOut] (see [leftOutCardIds]) are not counted.
int distinctCardCount(
  List<StudyCardItem> queue, {
  Set<String> leftOut = const {},
}) => queue
    .map((i) => i.card.id)
    .where((id) => !leftOut.contains(id))
    .toSet()
    .length;

/// 1-based progress through the DISTINCT cards in [queue], up to and
/// including [index]. A re-queued repeat doesn't advance it, and nor do the
/// cards in [leftOut] before [index]; the card at [index] always counts.
int distinctProgress(
  List<StudyCardItem> queue,
  int index, {
  Set<String> leftOut = const {},
}) {
  final seen = <String>{};
  for (var i = 0; i <= index && i < queue.length; i++) {
    final id = queue[i].card.id;
    if (i == index || !leftOut.contains(id)) seen.add(id);
  }
  return seen.length;
}

/// The cards left out of the session's count: those reset to New
/// ([ResetRecord]), and those suspended or turned off ([OutOfReviewsRecord])
/// that were not brought back to the end of [queue] by being turned back on.
/// A card already rated in [history] still counts: its answer fills its
/// part of the progress bar. Undo counts the card again.
Set<String> leftOutCardIds(
  Iterable<SessionUndoEntry> undoStack,
  Iterable<ReviewHistoryRecord> history,
  List<StudyCardItem> queue,
) {
  final rated = {for (final r in history) r.card.id};
  final leftOut = <String>{};
  for (final entry in undoStack) {
    final StudyCardItem item;
    switch (entry) {
      case ResetRecord():
        item = entry.item;
      case OutOfReviewsRecord(:final requeued):
        if (requeued != null && queue.any((i) => identical(i, requeued))) {
          continue;
        }
        item = entry.item;
      default:
        continue;
    }
    if (!rated.contains(item.card.id)) leftOut.add(item.card.id);
  }
  return leftOut;
}

/// What the progress bar under the study screen's app bar shows: the cards
/// answered [right] and [wrong] out of [total]. A card fills its part at its
/// first answer. In a review it is judged by that first pass, so a card
/// answered Again is red at once and its repeats change nothing. In mistakes
/// practice ([judgeByLatest]) it is judged by its latest answer, so a red
/// card turns green once answered right. These are the ✓ and ✗ counts.
/// Cards in [leftOutCardIds] are not in [total], so the bar is still full
/// when the session ends after some were suspended, turned off or reset.
({int right, int wrong, int total}) sessionBarCounts({
  required List<StudyCardItem> queue,
  required List<ReviewHistoryRecord> history,
  required Iterable<SessionUndoEntry> undoStack,
  bool judgeByLatest = false,
}) => (
  right: judgeByLatest
      ? lastAnswerRightCount(history)
      : firstPassRightCount(history),
  wrong: judgeByLatest
      ? lastAnswerWrongCount(history)
      : firstPassWrongCount(history),
  total: distinctCardCount(
    queue,
    leftOut: leftOutCardIds(undoStack, history, queue),
  ),
);

/// Marks a practised card answered Again as a recent mistake, so it shows
/// in Recent Mistakes (for 48 hours, as after a review's Again), without
/// changing its schedule. Undo restores the card from its history record.
void markPracticeMistake(SrsCard card) {
  card.lastMistakeDate = DateTime.now();
  card.lastRating = SrsRating.again;
}

/// Changes the rating of an already-answered card.
/// Mutates the card, [queue], [againCardIds] and [record]. Returns whether
/// the card changed and needs saving: a repeat review leaves it alone.
bool reRateRecord({
  required ReviewHistoryRecord record,
  required SrsRating rating,
  required bool practiceOnly,
  bool clearsMistakes = true,
  required List<ReviewHistoryRecord> history,
  required List<StudyCardItem> queue,
  required int answeredCount,
  required Set<String> againCardIds,
  required StudyCardItem Function(StudyCardItem source) makeDuplicate,
}) {
  final card = record.card;
  final wasAgain = record.ratingGiven == SrsRating.again;
  final nowAgain = rating == SrsRating.again;

  // 1. Card state.
  if (practiceOnly) {
    // Practice never touches the schedule. Mistakes practice only clears or
    // restores the mistake; other practice marks or unmarks one on Again.
    if (clearsMistakes) {
      card.mistakesClearedAt = nowAgain
          ? record.oldMistakesClearedAt
          : DateTime.now();
    } else if (nowAgain) {
      markPracticeMistake(card);
    } else {
      card.lastMistakeDate = record.oldLastMistakeDate;
      card.lastRating = record.oldLastRating;
    }
  } else if (record.wasFirstSessionRating) {
    record.restore();
    // processReview directly, not recordCardReview: a re-mark must not add
    // another entry to the 24h review counter.
    SrsService.processReview(card, rating);
  } else {
    // A repeat review no longer changes the card
  }
  final changedCard = practiceOnly || record.wasFirstSessionRating;

  // 2. Queue and Again set. Positions before answeredCount are never shifted,
  //    so queue[record.queueIndex] is still this card.
  if (!wasAgain && nowAgain) {
    againCardIds.add(card.id);
    final remainingAhead = queue.length - answeredCount;
    StudyCardItem? dup;
    if (remainingAhead >= 3) {
      dup = makeDuplicate(queue[record.queueIndex]);
      queue.insert(min(queue.length, answeredCount + 3), dup);
    } else if (remainingAhead > 0 || againCardIds.length > 1) {
      // Same end-of-queue rule as _rateCard: only re-queue at the very end
      // if more than one Again'd card remains.
      dup = makeDuplicate(queue[record.queueIndex]);
      queue.add(dup);
    }
    record.requeuedItem = dup;
  } else if (wasAgain && !nowAgain) {
    againCardIds.remove(card.id);
    final dup = record.requeuedItem;
    if (dup != null) {
      final at = queue.indexOf(dup);
      // Keep the duplicate if it was already shown and answered.
      if (at >= answeredCount) queue.removeAt(at);
      record.requeuedItem = null;
    }
  }

  record.ratingGiven = rating;
  return changedCard;
}

/// A queue entry taken out of a study session, with the position it had.
typedef RemovedQueueItem = ({int index, StudyCardItem item});

/// A card moved to the end of the session queue without being rated.
class SendToBackRecord implements SessionUndoEntry {
  final StudyCardItem item;
  final int fromIndex;
  SendToBackRecord({required this.item, required this.fromIndex});
}

/// A card left out of the rest of the session unrated: [SuspendRecord],
/// [ResetRecord] or [TurnOffRecord]. Like a rated card, it keeps its place at [index], so
/// going back shows it; only its later copies ([removed]) leave the queue.
sealed class SkipRecord implements SessionUndoEntry {
  StudyCardItem get item;
  int get index;
  List<RemovedQueueItem> get removed;
  bool get wasInAgainSet;
}

/// A card skipped because it left reviews: [SuspendRecord] or
/// [TurnOffRecord]. Turned back on in Edit card, it comes back at the end of
/// the session as [requeued], to be answered; Undo takes that copy out.
sealed class OutOfReviewsRecord implements SkipRecord {
  StudyCardItem? get requeued;
  set requeued(StudyCardItem? item);
}

/// A card suspended during the session, and the later copies it lost.
class SuspendRecord implements OutOfReviewsRecord {
  @override
  final StudyCardItem item;
  @override
  final int index;
  @override
  final List<RemovedQueueItem> removed;
  @override
  final bool wasInAgainSet;
  @override
  StudyCardItem? requeued;
  SuspendRecord({
    required this.item,
    required this.index,
    required this.removed,
    required this.wasInAgainSet,
  });
}

/// A card whose direction was turned off in Edit card while it was being
/// answered, which leaves it out of the rest of the session, like a
/// suspend, and the later copies it lost. Undo turns it back on.
class TurnOffRecord implements OutOfReviewsRecord {
  @override
  final StudyCardItem item;
  @override
  final int index;
  @override
  final List<RemovedQueueItem> removed;
  @override
  final bool wasInAgainSet;
  @override
  StudyCardItem? requeued;
  TurnOffRecord({
    required this.item,
    required this.index,
    required this.removed,
    required this.wasInAgainSet,
  });
}

/// A card reset to New during a review, which also leaves it out of the rest
/// of the session, like a suspend: the progress it had before the reset, and
/// the later copies it lost.
class ResetRecord implements SkipRecord {
  @override
  final StudyCardItem item;
  @override
  final int index;
  @override
  final List<RemovedQueueItem> removed;
  @override
  final bool wasInAgainSet;

  /// The card's state before the reset; [ReviewHistoryRecord.restore] puts
  /// it back. Its rating is unused.
  final ReviewHistoryRecord before;
  ResetRecord({
    required this.item,
    required this.index,
    required this.removed,
    required this.wasInAgainSet,
    required this.before,
  });
}

/// The session is wrapped up: the unseen cards it dropped, and the copies
/// of Again cards it added back. Turning wrap up off ([resumeWrappedUpQueue])
/// uses it to bring the dropped cards back.
class WrapUpRecord {
  final int fromIndex;
  final List<RemovedQueueItem> removed;
  final List<StudyCardItem> added;
  WrapUpRecord({
    required this.fromIndex,
    required this.removed,
    this.added = const [],
  });
}

/// Moves the unanswered card at [index] to the end of [queue], unrated.
/// Returns null when no other card is left after it, so there is nothing to
/// move it behind.
SendToBackRecord? sendCardToBack(List<StudyCardItem> queue, int index) {
  if (index < 0 || index >= queue.length - 1) return null;
  final item = queue.removeAt(index);
  queue.add(item);
  return SendToBackRecord(item: item, fromIndex: index);
}

/// Puts a card sent to the back where it was.
void undoSendCardToBack(List<StudyCardItem> queue, SendToBackRecord record) {
  queue.remove(record.item); // StudyCardItem has no ==, so identity
  queue.insert(min(record.fromIndex, queue.length), record.item);
}

/// Removes every entry from [fromIndex] on for which [test] is true, and
/// returns them in queue order with their positions.
List<RemovedQueueItem> _removeFrom(
  List<StudyCardItem> queue,
  int fromIndex,
  bool Function(StudyCardItem item) test,
) {
  final removed = <RemovedQueueItem>[];
  for (var i = queue.length - 1; i >= max(fromIndex, 0); i--) {
    if (test(queue[i])) removed.add((index: i, item: queue.removeAt(i)));
  }
  return removed.reversed.toList();
}

/// Puts back entries taken out by [removeCardFromSession] or [wrapUpQueue].
void restoreRemovedItems(
  List<StudyCardItem> queue,
  List<RemovedQueueItem> removed,
) {
  for (final r in removed) {
    queue.insert(min(r.index, queue.length), r.item);
  }
}

/// Takes [card] out of the session from [fromIndex] on: the entry on screen
/// and any re-queued Again copy. It no longer counts as a pending Again
/// card. Mutates [queue] and [againCardIds].
List<RemovedQueueItem> removeCardFromSession({
  required SrsCard card,
  required List<StudyCardItem> queue,
  required int fromIndex,
  required Set<String> againCardIds,
}) {
  againCardIds.remove(card.id);
  return _removeFrom(queue, fromIndex, (i) => i.card.id == card.id);
}

/// Leaves the card on screen at [index] in place, as an answered card is,
/// and takes its later copies out of the session ([removeCardFromSession]
/// from `index + 1`). Mutates [queue] and [againCardIds].
List<RemovedQueueItem> skipCardInPlace({
  required List<StudyCardItem> queue,
  required int index,
  required Set<String> againCardIds,
}) => removeCardFromSession(
  card: queue[index].card,
  queue: queue,
  fromIndex: index + 1,
  againCardIds: againCardIds,
);

/// How many unseen due reviews a wrapped-up session still shows.
const wrapUpReviewCount = 5;

/// Wraps up a session. From [fromIndex] (the first unanswered position) on,
/// it keeps the re-queued copies of cards rated Again this session, so the
/// mistakes can still be cleared, and the next [reviewCount] unseen reviews
/// (cards that are not new). It drops the other unseen cards, new cards
/// included. A card in [againCardIds] with no copy left ahead gets one at
/// the end from [makeDuplicate], when given. The [keep] item, the card on
/// screen whose back has been shown (even if flipped back to the front), is
/// never dropped, new or not; it
/// counts toward [reviewCount] when it is a review. Mutates [queue].
List<RemovedQueueItem> wrapUpQueue({
  required List<StudyCardItem> queue,
  required int fromIndex,
  required Set<String> againCardIds,
  int reviewCount = wrapUpReviewCount,
  StudyCardItem? keep,
  StudyCardItem Function(String cardId)? makeDuplicate,
}) {
  final from = max(fromIndex, 0);
  final keptReviews = <String>{};
  if (keep != null && keep.card.status != SrsStatus.isNew) {
    keptReviews.add(keep.card.id);
  }
  for (var i = from; i < queue.length; i++) {
    final card = queue[i].card;
    if (keptReviews.length >= reviewCount) break;
    if (identical(queue[i], keep)) continue;
    if (againCardIds.contains(card.id) || card.status == SrsStatus.isNew) {
      continue;
    }
    keptReviews.add(card.id);
  }
  final removed = _removeFrom(
    queue,
    from,
    (i) =>
        !identical(i, keep) &&
        !againCardIds.contains(i.card.id) &&
        !keptReviews.contains(i.card.id),
  );
  if (makeDuplicate != null) {
    final ahead = {for (final i in queue.skip(from)) i.card.id};
    for (final id in againCardIds) {
      if (!ahead.contains(id)) queue.add(makeDuplicate(id));
    }
  }
  return removed;
}

/// Turns off the wrap up in [record]: takes out the Again copies it added
/// that are not answered yet, and brings back the cards it dropped, in their
/// order. Nothing goes before [answeredCount], so cards answered since the
/// wrap up keep their places; with nothing answered since, [queue] is back
/// as it was. Mutates [queue].
void resumeWrappedUpQueue(
  List<StudyCardItem> queue,
  WrapUpRecord record, {
  required int answeredCount,
}) {
  for (final item in record.added) {
    final at = queue.indexOf(item); // StudyCardItem has no ==, so identity
    if (at >= answeredCount) queue.removeAt(at);
  }
  var previous = -1;
  for (final r in record.removed) {
    final at = min(
      max(max(r.index, previous + 1), answeredCount),
      queue.length,
    );
    queue.insert(at, r.item);
    previous = at;
  }
}

/// Re-picks the sentence of every card in [queue] from [fromIndex] on that
/// shows [vocab], when its sentence was deselected from the vocab (or the vocab
/// had none and now has some). Earlier cards are left as they were answered.
/// Returns whether any card changed.
bool refreshStaleSentences({
  required AppProvider provider,
  required List<StudyCardItem> queue,
  required int fromIndex,
  required VocabItem vocab,
}) {
  var changed = false;
  for (var i = max(fromIndex, 0); i < queue.length; i++) {
    final item = queue[i];
    if (!identical(item.vocab, vocab)) continue;
    final before = item.sentence;
    final after = provider.refreshSentenceForVocab(vocab, before);
    if (!identical(before, after)) {
      item.sentence = after;
      changed = true;
    }
  }
  return changed;
}

/// The cram sessions offered when a session ends or, for every lesson, when
/// the daily limits are used up. Cramming every lesson offers practice only
/// and updating schedules, never Learn New Words, which needs a lesson.
/// Cramming one lesson ([lessonCram]) offers Learn New Words, while
/// [canLearnNew] (the lesson has new cards), and practice only.
List<CramMode> cramChoicesAfterSession({
  required bool lessonCram,
  bool canLearnNew = false,
}) => lessonCram
    ? [if (canLearnNew) CramMode.learnNew, CramMode.practice]
    : const [CramMode.practice, CramMode.reschedule];

String cramButtonLabel(CramMode mode) => switch (mode) {
  CramMode.practice => 'Cram (Practice Only)',
  CramMode.reschedule => 'Cram and Update Schedules',
  CramMode.learnNew => 'Learn New Words',
};

IconData cramModeIcon(CramMode mode) => switch (mode) {
  CramMode.practice => Icons.refresh,
  CramMode.reschedule => Icons.event_repeat,
  CramMode.learnNew => Icons.school_outlined,
};

String cramModeTitle(CramMode mode) => switch (mode) {
  CramMode.practice => 'Cram: practice only',
  CramMode.reschedule => 'Cram: updates schedules',
  CramMode.learnNew => 'Learn new words',
};

/// The chip on a card whose rating doesn't change its schedule: one only
/// practised ([practice]: practice-only cram, the seen cards of Learn New
/// Words, Recent Mistakes), or a repeat of a card already rated this
/// session, back after Again.
({String label, String tooltip}) unscheduledCardChip({
  required bool practice,
}) => practice
    ? (
        label: 'PRACTICE',
        tooltip:
            "Practice only: this answer doesn't change the card's "
            'schedule.',
      )
    : (
        label: 'REPEAT',
        tooltip:
            'Already rated in this session: this answer only decides '
            "whether it comes back again. It doesn't change the schedule.",
      );

/// [cards] in the order a preview goes through them: shuffled and spread
/// across parts of speech, as new cards are in a study session.
List<StudyCardItem> previewQueue(List<StudyCardItem> cards, Random rand) =>
    interleaveByGroup(cards, AppProvider.posKeyOf, rand);

/// The line under a card gone back to: its rating, or how it was left out of
/// the session ([skip]).
String pastCardStatus({SrsRating? rating, SkipRecord? skip}) => switch (skip) {
  SuspendRecord() => 'Suspended',
  ResetRecord() => 'Reset to New',
  TurnOffRecord() => 'Turned off',
  null => rating == null ? '' : 'Currently ${rating.name.toUpperCase()}',
};

/// The queue position the card [entry] acted on: a rated card, or one
/// suspended or skipped. Null for send to back, which leaves no card behind.
int? undoEntryIndex(SessionUndoEntry entry) => switch (entry) {
  ReviewHistoryRecord() => entry.queueIndex,
  SkipRecord() => entry.index,
  SendToBackRecord() => null,
};

/// The chip on every card of a preview.
const previewCardChip = (
  label: 'PREVIEW',
  tooltip: "Preview only: the card stays new and isn't added to your reviews.",
);

/// How a cram session treats ratings.
enum CramMode {
  /// Ratings never change a card's schedule; new cards stay new. From one
  /// lesson, its new cards come first.
  practice,

  /// Every lesson's seen cards, rated as a normal review would, due or not.
  reschedule,

  /// A batch of one lesson's new cards, started and scheduled even past the
  /// daily new-card limit (they still count toward it), mixed with a few of
  /// its seen cards practised without changing their schedules.
  learnNew,
}

/// The answers to the question asked when back is pressed in a started
/// review.
enum LeaveReviewChoice { stay, wrapUp, leave }

/// The kind of a left study session, as Undo on the lesson list names it.
String leftReviewKind({
  required bool recentMistakesOnly,
  required bool preview,
  required CramMode? cramMode,
}) {
  if (recentMistakesOnly) return 'Recent Mistakes';
  if (preview) return 'preview';
  return switch (cramMode) {
    CramMode.practice || CramMode.reschedule => 'cram',
    CramMode.learnNew => 'Learn New Words',
    null => 'review',
  };
}

/// A study session as it was when its review was left, for
/// [StudyView.reopen]. It takes over the left view's lists, which nothing
/// else uses once that view is gone.
class LeftStudySession implements LeftReview {
  @override
  final DateTime leftAt;
  final String? lessonId;
  final bool recentMistakesOnly;
  final List<StudyCardItem>? previewCards;
  final String? previewLabel;
  final CramMode? cramMode;
  final List<StudyCardItem> queue;
  final int currentIndex;
  final int answeredCount;
  final bool isAnswerRevealed;
  final StudyCardItem? revealedItem;
  final List<ReviewHistoryRecord> history;
  final List<SessionUndoEntry> undoStack;
  final Set<String> againCardIds;
  final Set<String> learnNewCardIds;
  final WrapUpRecord? wrapUpRecord;
  final Set<String> sessionRatedCardIds;
  final int newCardLeadIn;

  LeftStudySession({
    required this.leftAt,
    required this.lessonId,
    required this.recentMistakesOnly,
    required this.previewCards,
    required this.previewLabel,
    required this.cramMode,
    required this.queue,
    required this.currentIndex,
    required this.answeredCount,
    required this.isAnswerRevealed,
    required this.revealedItem,
    required this.history,
    required this.undoStack,
    required this.againCardIds,
    required this.learnNewCardIds,
    required this.wrapUpRecord,
    required this.sessionRatedCardIds,
    this.newCardLeadIn = 0,
  });

  @override
  String get language => queue.first.lesson.languageKey;

  @override
  String get kind => leftReviewKind(
    recentMistakesOnly: recentMistakesOnly,
    preview: previewCards != null,
    cramMode: cramMode,
  );

  @override
  Iterable<SrsCard> get cards sync* {
    for (final item in queue) {
      yield item.card;
    }
    for (final record in history) {
      yield record.card;
    }
    for (final entry in undoStack) {
      switch (entry) {
        case ReviewHistoryRecord(:final card):
          yield card;
        case SendToBackRecord(:final item):
          yield item.card;
        case SkipRecord(:final item, :final removed):
          yield item.card;
          for (final r in removed) {
            yield r.item.card;
          }
      }
    }
    for (final r in wrapUpRecord?.removed ?? const <RemovedQueueItem>[]) {
      yield r.item.card;
    }
  }
}
