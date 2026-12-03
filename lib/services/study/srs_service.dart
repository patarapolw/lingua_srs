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
    return result;
  }

  /// Days in a month, as [formatDuration] counts them.
  static const int daysPerMonth = 30;

  /// The shortest gap between Good and Easy once Easy is a month or more:
  /// 0.1 month, so the two never show the same month label
  /// ([formatGoodEasy]).
  static const int monthGapDays = daysPerMonth ~/ 10;

  /// A short label for [d]: minutes, hours, days, then months with one
  /// decimal below 10 (`1.5mo`, a whole number without `.0`: `2mo`), whole
  /// months from 10, and years past 365 days.
  static String formatDuration(Duration d) {
    if (d.inMinutes < 60) return '${max(1, d.inMinutes)}m';
    if (d.inHours < 24) return '${d.inHours}h';
    final days = d.inDays;
    if (days < daysPerMonth) return '${days}d';
    if (days < 365) return _monthLabel(days, decimalFrom10: false);
    return '${(days / 365).toStringAsFixed(1)}y';
  }

  /// [days] in months with one decimal, without a trailing `.0`. Past
  /// 10 months the decimal is kept only when [decimalFrom10].
  static String _monthLabel(int days, {required bool decimalFrom10}) {
    final tenths = (days * 10 / daysPerMonth).round();
    if (tenths >= 100 && !decimalFrom10) return '${(tenths / 10).round()}mo';
    final whole = tenths ~/ 10;
    final tenth = tenths % 10;
    return tenth == 0 ? '${whole}mo' : '$whole.${tenth}mo';
  }

  /// The labels for the Good and Easy buttons, given how long each would
  /// wait. They are [formatDuration] unless that shows both the same (from
  /// 10 months, where months are whole, or in years): then both are given
  /// in months with one decimal, which [easyInterval]'s [monthGapDays]
  /// keeps apart.
  static ({String good, String easy}) formatGoodEasy(
    Duration good,
    Duration easy,
  ) {
    final goodLabel = formatDuration(good);
    final easyLabel = formatDuration(easy);
    if (goodLabel != easyLabel || good.inDays < daysPerMonth) {
      return (good: goodLabel, easy: easyLabel);
    }
    return (
      good: _monthLabel(good.inDays, decimalFrom10: true),
      easy: _monthLabel(easy.inDays, decimalFrom10: true),
    );
  }

  /// The label on [rating]'s button for [card]: how long until it is next
  /// due, as [formatDuration] gives it, with Good and Easy kept apart by
  /// [formatGoodEasy].
  static String nextInLabel(SrsCard card, SrsRating rating) {
    if (rating != SrsRating.good && rating != SrsRating.easy) {
      return formatDuration(previewInterval(card, rating));
    }
    final labels = formatGoodEasy(
      previewInterval(card, SrsRating.good),
      previewInterval(card, SrsRating.easy),
    );
    return rating == SrsRating.good ? labels.good : labels.easy;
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
  /// than [goodInterval], and at least 2 days. Once Easy would reach a month,
  /// it is at least [monthGapDays] past Good, so their month labels differ.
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
    final good = goodInterval(card);
    final gap = good + 1 >= daysPerMonth ? monthGapDays : 1;
    return max(max(2, good + gap), raw);
  }

  /// The hidden interval in days that a Hard review gives the card. It is not
  /// shown (Hard always comes back in [hardDelay]) but it is what the next
  /// review grows from. It is shorter than [goodInterval] whenever possible:
  /// it can only equal it when Good is 1 day.
  static int hardInterval(SrsCard card) {
    final good = goodInterval(card);
    if (good <= 1) return 1;
    final raw = max(1, (card.interval * 1.2).round());
    return min(raw, good - 1);
  }

  /// Whether [card] was rated Again and has not been answered right since:
  /// it is in the 1 h relearning step, waiting for Hard, Good or Easy.
  static bool isRelearning(SrsCard card) =>
      card.status == SrsStatus.learning && card.interval == 0;

  /// Applies the SM-2 algorithm to update an SRS card based on user rating.
  ///
  /// Again and Hard are rescheduled within 24 h ([againDelay], [hardDelay]).
  /// The interval in days they leave on the card is not shown; while
  /// `ReviewLog.enabled`, the review log keeps it.
  ///
  /// Again on a card that is still relearning ([isRelearning]) brings it back
  /// in [againDelay] as usual, but counts no new lapse and takes no more ease:
  /// those belong to forgetting a learned card, not to failing the relearning
  /// step (#344).
  static void processReview(SrsCard card, SrsRating rating) {
    final now = DateTime.now();
    final relearning = isRelearning(card);
    card.lastReviewed = now;
    card.lastRating = rating;
    if (card.status == SrsStatus.isNew) card.introducedAt = now;

    switch (rating) {
      case SrsRating.again:
        card.repetitions = 0;
        card.interval = 0;
        if (!relearning) {
          card.easeFactor = max(1.3, card.easeFactor - 0.2);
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
        card.easeFactor = max(1.3, card.easeFactor - 0.15);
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
  }
}
