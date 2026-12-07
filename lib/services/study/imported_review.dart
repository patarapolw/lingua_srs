import 'dart:math';

import '../../models/srs_card.dart';

/// Study progress a word brings from another app, such as Pleco
/// (`PlecoFlashcards`), to put on its word's target-to-native card when the
/// word is imported ([applyTo]).
class ImportedReview {
  /// The id of the word whose card this is (`VocabItem.id`).
  final String vocabId;

  final DateTime firstReviewed;
  final DateTime lastReviewed;

  /// When the card is next due, from [lastReviewed].
  final DateTime dueDate;

  /// The interval in days the next review grows from.
  final int interval;

  /// The SM-2 ease factor.
  final double easeFactor;

  /// Correct answers in a row since the last mistake.
  final int repetitions;

  /// How many times the card was answered wrong.
  final int lapses;

  /// The rating of the last review.
  final SrsRating lastRating;

  /// When the card was last answered wrong, if known.
  final DateTime? lastMistake;

  /// The app the progress comes from, such as `pleco`, as the review log
  /// names it (`ImportedHistory.source`).
  final String source;

  /// The grades given in [source], oldest first, on its own scale (Pleco's
  /// is 1 to 6), when it keeps them. It keeps no time for each one, only
  /// [firstReviewed] and [lastReviewed].
  final List<int> grades;

  const ImportedReview({
    required this.vocabId,
    required this.firstReviewed,
    required this.lastReviewed,
    required this.dueDate,
    required this.interval,
    required this.easeFactor,
    required this.repetitions,
    required this.lapses,
    required this.lastRating,
    this.lastMistake,
    required this.source,
    this.grades = const [],
  });

  /// Puts this progress on [card] when it is newer than what the card has:
  /// the card is new, or was last reviewed before [lastReviewed]. So
  /// importing the same export again changes nothing, and progress made in
  /// the app since is kept, while reviews made in the other app since the
  /// last import are taken. Returns whether the card changed.
  bool applyTo(SrsCard card) {
    final reviewed = card.lastReviewed;
    if (card.status != SrsStatus.isNew &&
        reviewed != null &&
        !reviewed.isBefore(lastReviewed)) {
      return false;
    }
    final failed = lastRating == SrsRating.again;
    card
      ..status = failed ? SrsStatus.learning : SrsStatus.review
      ..interval = failed ? 0 : max(1, interval)
      ..repetitions = failed ? 0 : repetitions
      ..easeFactor = max(SrsCard.minEaseFactor, easeFactor)
      ..lapses = max(card.lapses, lapses)
      ..lastReviewed = lastReviewed
      ..lastRating = lastRating
      ..dueDate = dueDate
      ..introducedAt ??= firstReviewed;
    if (lastMistake != null) card.lastMistakeDate = lastMistake;
    return true;
  }
}
