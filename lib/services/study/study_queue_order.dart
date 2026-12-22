import 'dart:math';

import 'word_readiness.dart';

/// How many reviews of already-seen cards a day starts with before any new
/// card is mixed in.
const int reviewsBeforeNewCards = 10;

/// Reviews still to come before the first new card, given [reviewsToday]
/// reviews of seen cards already done today.
int newCardLeadIn(int reviewsToday) =>
    max(0, reviewsBeforeNewCards - reviewsToday);

/// Puts [items] in an order that spreads their groups out: each round takes
/// one item from every group, in a random group order, so items of the same
/// group (e.g. part of speech) rarely sit next to each other.
List<T> interleaveByGroup<T>(
  Iterable<T> items,
  String Function(T item) groupOf,
  Random rand,
) {
  final groups = <String, List<T>>{};
  for (final item in items) {
    groups.putIfAbsent(groupOf(item), () => []).add(item);
  }
  final buckets = [
    for (final key in groups.keys.toList()..shuffle(rand))
      groups[key]!..shuffle(rand),
  ];
  final result = <T>[];
  while (buckets.isNotEmpty) {
    buckets.shuffle(rand);
    for (var i = buckets.length - 1; i >= 0; i--) {
      final bucket = buckets[i];
      if (bucket.isNotEmpty) result.add(bucket.removeLast());
      if (bucket.isEmpty) buckets.removeAt(i);
    }
  }
  return result;
}

/// The first [count] of [items], new cards, in the order a review takes
/// them:
///
/// 1. those whose word is in a sentence already seen on a review card
///    ([inSeenSentence]);
/// 2. those with the largest share of their pieces ([piecesOf], such as
///    Chinese characters) in [known];
/// 3. those with a sentence whose other pieces are all known
///    ([sentencePiecesOf], [hasKnownSentence]).
///
/// Cards equal in all three are shuffled and interleaved by group
/// ([interleaveByGroup]). In a language without pieces only the first counts;
/// with nothing seen either, all are equal, so this is [interleaveByGroup]
/// of them all.
List<T> pickNewCards<T>(
  Iterable<T> items, {
  required int count,
  required Set<String> Function(T item) piecesOf,
  required Set<String> known,
  required Iterable<Set<String>> Function(T item) sentencePiecesOf,
  required bool Function(T item) inSeenSentence,
  required String Function(T item) groupOf,
  required Random rand,
}) {
  final byRank = <(int, double, int), List<T>>{};
  for (final item in items) {
    final pieces = known.isEmpty ? const <String>{} : piecesOf(item);
    final rank = (
      inSeenSentence(item) ? 1 : 0,
      knownShare(pieces, known),
      pieces.isNotEmpty &&
              hasKnownSentence(pieces, sentencePiecesOf(item), known)
          ? 1
          : 0,
    );
    byRank.putIfAbsent(rank, () => []).add(item);
  }
  final ranks = byRank.keys.toList()
    ..sort((a, b) {
      final bySeen = b.$1.compareTo(a.$1);
      if (bySeen != 0) return bySeen;
      final byShare = b.$2.compareTo(a.$2);
      return byShare != 0 ? byShare : b.$3.compareTo(a.$3);
    });
  final picked = <T>[];
  for (final rank in ranks) {
    if (picked.length >= count) break;
    picked.addAll(
      interleaveByGroup(
        byRank[rank]!,
        groupOf,
        rand,
      ).take(count - picked.length),
    );
  }
  return picked;
}

/// How many cards a session must have rated before its accuracy moves new
/// cards; before that, new cards keep the even spacing.
const int ratingsBeforeAccuracyCounts = 3;

/// How much a session's first-pass accuracy stretches the gap between new
/// cards: right after [right] Good/Easy and [wrong] Again/Hard answers.
/// At 90% or better the gap halves (new cards come sooner), at 80% it stays,
/// at 60% or worse it doubles; in between it moves in a straight line.
/// Before [ratingsBeforeAccuracyCounts] ratings it is 1.
double accuracyGapFactor(int right, int wrong) {
  final rated = right + wrong;
  if (rated < ratingsBeforeAccuracyCounts) return 1;
  final accuracy = right / rated;
  if (accuracy >= 0.9) return 0.5;
  if (accuracy >= 0.8) return 1 - (accuracy - 0.8) / 0.1 * 0.5;
  if (accuracy > 0.6) return 2 - (accuracy - 0.6) / 0.2;
  return 2;
}

/// Where a session is, for deciding whether its next card is new
/// ([nextCardIsNew]).
class NewCardPacing {
  /// Unseen reviews of seen cards still to come, the next card included.
  final int reviewsLeft;

  /// Unseen new cards still to come, the next card included.
  final int newCardsLeft;

  /// Reviews of seen cards shown so far in the session (first passes only).
  final int reviewsShown;

  /// Reviews shown since the last new card, or since the session started.
  final int reviewsSinceNewCard;

  /// New cards shown in a row since the last review.
  final int newCardsInARow;

  /// Reviews the session starts with before any new card: what is left of
  /// the day's lead-in ([newCardLeadIn]). A session always starts with at
  /// least one review, when it has one.
  final int leadIn;

  /// First-pass Good/Easy and Again/Hard answers so far in the session.
  final int rightCount;
  final int wrongCount;

  const NewCardPacing({
    required this.reviewsLeft,
    required this.newCardsLeft,
    this.reviewsShown = 0,
    this.reviewsSinceNewCard = 0,
    this.newCardsInARow = 0,
    this.leadIn = 0,
    this.rightCount = 0,
    this.wrongCount = 0,
  });
}

/// Reviews to show between new cards: the reviews there were when the last
/// new card was shown (or the session started) shared evenly between the
/// new cards left, with a share after the last one too, stretched by the
/// session's accuracy ([accuracyGapFactor]). Below 1, more than one new
/// card goes between reviews.
double newCardGap(NewCardPacing p) =>
    (p.reviewsLeft + p.reviewsSinceNewCard) /
    (p.newCardsLeft + 1) *
    accuracyGapFactor(p.rightCount, p.wrongCount);

/// Whether the next card of a session should be a new card rather than a
/// review. A session starts with a review, then finishes the day's
/// lead-in; after it new cards come every [newCardGap] reviews, so they are
/// spread through what is left of the queue, sooner while answers are
/// right, later while they are wrong.
bool nextCardIsNew(NewCardPacing p) {
  if (p.newCardsLeft <= 0) return false;
  if (p.reviewsLeft <= 0) return true;
  if (p.reviewsShown < max(1, p.leadIn)) return false;
  final gap = newCardGap(p);
  if (p.reviewsSinceNewCard == 0) {
    // The last card was new: only more of them in a row while the gap is
    // under one review.
    return gap < 1 && p.newCardsInARow < (1 / gap).round();
  }
  return p.reviewsSinceNewCard >= max(1, gap.round());
}

/// Mixes [newCards] into [reviews] as a session with no answers yet would
/// show them ([nextCardIsNew]): a review first, then the rest of the
/// [leadIn], then the new cards, in their order, spread through the
/// remaining reviews. With no reviews, the new cards are all there is.
List<T> mixNewCardsIntoReviews<T>({
  required List<T> reviews,
  required List<T> newCards,
  required int leadIn,
}) {
  final result = <T>[];
  var r = 0;
  var n = 0;
  var reviewsSinceNewCard = 0;
  var newCardsInARow = 0;
  while (r < reviews.length || n < newCards.length) {
    final isNew = nextCardIsNew(
      NewCardPacing(
        reviewsLeft: reviews.length - r,
        newCardsLeft: newCards.length - n,
        reviewsShown: r,
        reviewsSinceNewCard: reviewsSinceNewCard,
        newCardsInARow: newCardsInARow,
        leadIn: leadIn,
      ),
    );
    if (isNew) {
      result.add(newCards[n++]);
      reviewsSinceNewCard = 0;
      newCardsInARow++;
    } else {
      result.add(reviews[r++]);
      reviewsSinceNewCard++;
      newCardsInARow = 0;
    }
  }
  return result;
}

/// Brings the card [index] of a running session in line with
/// [nextCardIsNew] for [pacing]: when [isNew] of it is not what [pacing]
/// asks for, the first card after it that [isFresh] (not shown yet in the
/// session) and is of the kind asked for is moved to [index]. Cards that are
/// not fresh, such as Again copies, keep their places, and so does the card
/// at [index] when it is not fresh. Returns whether [queue] changed.
bool paceNextCard<T>(
  List<T> queue,
  int index,
  NewCardPacing pacing, {
  required bool Function(T item) isFresh,
  required bool Function(T item) isNew,
}) {
  if (index < 0 || index >= queue.length || !isFresh(queue[index])) {
    return false;
  }
  final wantNew = nextCardIsNew(pacing);
  if (isNew(queue[index]) == wantNew) return false;
  for (var j = index + 1; j < queue.length; j++) {
    final item = queue[j];
    if (isFresh(item) && isNew(item) == wantNew) {
      queue.insert(index, queue.removeAt(j));
      return true;
    }
  }
  return false;
}

/// Rotates [ordered] lessons to start at the one the user last started new
/// cards of directly ([isLastStudied]), in a review opened from that lesson,
/// so new cards continue where the user left off, then go on down the order
/// and wrap around to the top. Lessons whose new cards were started some
/// other way (an import's history, the review of every lesson, another
/// device) don't move the start (#225). With no such lesson, or when it is
/// gone, the order is unchanged and the topmost comes first.
List<T> lessonsFromLastStudied<T>(
  List<T> ordered,
  bool Function(T lesson) isLastStudied,
) {
  final start = ordered.indexWhere(isLastStudied);
  if (start <= 0) return List.of(ordered);
  return [...ordered.skip(start), ...ordered.take(start)];
}
