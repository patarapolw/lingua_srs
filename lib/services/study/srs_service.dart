/// SM-2 algorithm implementation.
library;

import 'dart:math';

import '../../models/srs_card.dart';

class SrsService {
  /// How soon a card rated Again comes back.
  static const Duration againDelay = Duration(hours: 1);

  /// How soon a card rated Hard comes back. Always shown as 12 h; the card's
  /// real (hidden) Hard interval is kept in [SrsCard.interval].
  static const Duration hardDelay = Duration(hours: 12);

  /// Previews how long until the card is next due for [rating], without changing it.
  static Duration previewInterval(SrsCard card, SrsRating rating) {
    final saved = (
      card.lastReviewed,
      card.lastRating,
      card.repetitions,
      card.interval,
      card.easeFactor,
      card.status,
      card.dueDate,
      card.lapses,
      card.lastMistakeDate,
      card.introducedAt,
      card.againHistory,
    );
    processReview(card, rating);
    final result = card.dueDate.difference(card.lastReviewed ?? DateTime.now());
    card.lastReviewed = saved.$1;
    card.lastRating = saved.$2;
    card.repetitions = saved.$3;
    card.interval = saved.$4;
    card.easeFactor = saved.$5;
    card.status = saved.$6;
    card.dueDate = saved.$7;
    card.lapses = saved.$8;
    card.lastMistakeDate = saved.$9;
    card.introducedAt = saved.$10;
    card.againHistory = saved.$11;
    return result;
  }

  /// Days in a month, as [formatDuration] counts them.
  static const int daysPerMonth = 30;

  /// A short label for [d]: minutes, hours, days, then months with one
  /// decimal below 10 (`1.5mo`, a whole number without `.0`: `2mo`), whole
  /// months from 10, and years past 365 days.
  static String formatDuration(Duration d) {
    if (d.inMinutes < 60) return '${max(1, d.inMinutes)}m';
    if (d.inHours < 24) return '${d.inHours}h';
    final days = d.inDays;
    if (days < daysPerMonth) return '${days}d';
    if (days < 365) return _monthLabel(days);
    return '${(days / 365).toStringAsFixed(1)}y';
  }

  /// [days] in months: one decimal below 10 months, without a trailing
  /// `.0`, and whole months from 10.
  static String _monthLabel(int days) {
    final tenths = (days * 10 / daysPerMonth).round();
    if (tenths >= 100) return '${(tenths / 10).round()}mo';
    final whole = tenths ~/ 10;
    final tenth = tenths % 10;
    return tenth == 0 ? '${whole}mo' : '$whole.${tenth}mo';
  }

  /// Days until the next review if [card] is rated Good now. Past the first
  /// two repetitions it grows by at least a day, otherwise a 1 day card with
  /// an ease below 1.5 rounds back to 1 day on every Good.
  static int goodInterval(SrsCard card) {
    final repetitions = card.repetitions + 1;
    if (repetitions == 1) return 1;
    if (repetitions == 2) return 6;
    final grown = (card.interval * card.easeFactor).round();
    return max(card.interval + 1, grown);
  }

  /// Days until the next review if [card] is rated Easy now. Always longer
  /// than [goodInterval], and at least 2 days. With the ease at or above
  /// [SrsCard.minEaseFactor], Easy grows about 1.3x Good, so their
  /// [formatDuration] labels never match.
  static int easyInterval(SrsCard card) {
    final repetitions = card.repetitions + 1;
    final int raw;
    if (repetitions == 1) {
      raw = 4;
    } else if (repetitions == 2) {
      raw = 10;
    } else {
      raw = (card.interval * card.easeFactor * 1.3).round();
    }
    return max(max(2, goodInterval(card) + 1), raw);
  }

  /// The hidden interval in days that a Hard review gives the card. It is not
  /// shown (Hard always comes back in [hardDelay]) but it is what the next
  /// review grows from. It is the interval the card had, not a longer one: the
  /// next review is only [hardDelay] away, so a Good there would grow the card
  /// a second time for one real wait, past what Good alone gives (#339). It is
  /// shorter than [goodInterval] whenever possible: it can only equal it when
  /// Good is 1 day.
  static int hardInterval(SrsCard card) {
    final good = goodInterval(card);
    if (good <= 1) return 1;
    final raw = max(1, card.interval);
    return min(raw, good - 1);
  }

  /// Whether [card] was rated Again and has not been answered right since:
  /// it is in the 1 h relearning step, waiting for Hard, Good or Easy.
  static bool isRelearning(SrsCard card) =>
      card.status == SrsStatus.learning && card.interval == 0;

  /// Whether [card] has never been answered right: new, or failed on first
  /// sight and every time since. Only forgetting a learned card counts a
  /// lapse, so a relearning card without one has never been learned.
  static bool isUnlearned(SrsCard card) =>
      card.status == SrsStatus.isNew ||
      (isRelearning(card) && card.lapses == 0);

  /// Applies the SM-2 algorithm to update an SRS card based on user rating.
  ///
  /// Again and Hard are rescheduled within 24 h ([againDelay], [hardDelay]).
  /// The interval in days they leave on the card is not shown; while
  /// `ReviewLog.enabled`, the review log keeps it.
  ///
  /// Again on a card that is still relearning ([isRelearning]) brings it back
  /// in [againDelay] as usual, but counts no new lapse and takes no more ease:
  /// those belong to forgetting a learned card, not to failing the relearning
  /// step (#344). The same goes for a card never studied before
  /// ([SrsStatus.isNew]): failing it on first sight is not forgetting it, so
  /// it becomes `learning`, due in [againDelay], with no lapse and its ease
  /// unchanged (#424).
  ///
  /// Every review but a new card's first records its rating in
  /// [SrsCard.againHistory], which the leech list reads (#565). Two kinds are
  /// left out: Again on a card not learned yet ([isUnlearned]), as failing a
  /// word a few times while first learning it is normal, not a sign it needs a
  /// new approach; and any other rating while relearning, which follows every
  /// Again and doesn't show that the card is remembered (#651).
  static void processReview(SrsCard card, SrsRating rating) {
    final now = DateTime.now();
    final wasNew = card.status == SrsStatus.isNew;
    final unlearned = isUnlearned(card);
    final relearning = isRelearning(card);
    final noLapse = relearning || wasNew;
    card.lastReviewed = now;
    card.lastRating = rating;
    if (card.status == SrsStatus.isNew) card.introducedAt = now;

    switch (rating) {
      case SrsRating.again:
        card.repetitions = 0;
        card.interval = 0;
        if (!noLapse) {
          card.easeFactor = max(SrsCard.minEaseFactor, card.easeFactor - 0.2);
          card.lapses += 1;
        }
        card.status = SrsStatus.learning;
        card.dueDate = now.add(againDelay);
        card.lastMistakeDate = now;
        break;

      case SrsRating.hard:
        final hidden = hardInterval(card);
        card.repetitions += 1;
        card.interval = hidden;
        card.easeFactor = max(SrsCard.minEaseFactor, card.easeFactor - 0.15);
        card.status = SrsStatus.review;
        card.dueDate = now.add(hardDelay);
        break;

      case SrsRating.good:
        card.interval = goodInterval(card);
        card.repetitions += 1;
        card.status = SrsStatus.review;
        card.dueDate = now.add(Duration(days: card.interval));
        break;

      case SrsRating.easy:
        card.interval = easyInterval(card);
        card.repetitions += 1;
        card.easeFactor += 0.15;
        card.status = SrsStatus.review;
        card.dueDate = now.add(Duration(days: card.interval));
        break;
    }
    final again = rating == SrsRating.again;
    final counts = again ? !unlearned : !wasNew && !relearning;
    if (counts) {
      card.recordReviewOutcome(rating);
    }
  }
}
