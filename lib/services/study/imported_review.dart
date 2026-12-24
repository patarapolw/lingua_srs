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
  /// is 1 to 6), when it keeps them; the last one gave [lastRating]. It keeps no time for each one, only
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

  /// This progress for the word with the id [vocabId].
  ImportedReview forWord(String vocabId) => ImportedReview(
    vocabId: vocabId,
    firstReviewed: firstReviewed,
    lastReviewed: lastReviewed,
    dueDate: dueDate,
    interval: interval,
    easeFactor: easeFactor,
    repetitions: repetitions,
    lapses: lapses,
    lastRating: lastRating,
    lastMistake: lastMistake,
    source: source,
    grades: grades,
  );

  /// Puts this progress on [card] unless the card was reviewed in this app
  /// after [lastReviewed]: progress made in the app since is kept, while
  /// reviews made in the other app since the last import are taken.
  ///
  /// A card last reviewed at [lastReviewed] still has what an import of the
  /// same reviews gave it, so it is set up again: a later version that
  /// reads the export better corrects it (#426). Importing the same export
  /// again with the same version changes nothing. Returns whether the card
  /// changed.
  bool applyTo(SrsCard card) {
    final reviewed = card.lastReviewed;
    if (card.status != SrsStatus.isNew &&
        reviewed != null &&
        reviewed.isAfter(lastReviewed)) {
      return false;
    }
    final failed = lastRating == SrsRating.again;
    final status = failed ? SrsStatus.learning : SrsStatus.review;
    final newInterval = failed ? 0 : max(1, interval);
    final newRepetitions = failed ? 0 : repetitions;
    final ease = max(SrsCard.minEaseFactor, easeFactor);
    final newLapses = max(card.lapses, lapses);
    // A mistake date the import itself set, when the last grade was read
    // as wrong, goes when it is read as right.
    final mistake =
        lastMistake ??
        (card.lastMistakeDate == lastReviewed ? null : card.lastMistakeDate);
    if (card.status == status &&
        card.interval == newInterval &&
        card.repetitions == newRepetitions &&
        card.easeFactor == ease &&
        card.lapses == newLapses &&
        card.lastReviewed == lastReviewed &&
        card.lastRating == lastRating &&
        card.dueDate == dueDate &&
        card.introducedAt != null &&
        card.lastMistakeDate == mistake) {
      return false;
    }
    card
      ..status = status
      ..interval = newInterval
      ..repetitions = newRepetitions
      ..easeFactor = ease
      ..lapses = newLapses
      ..lastReviewed = lastReviewed
      ..lastRating = lastRating
      ..dueDate = dueDate
      ..introducedAt ??= firstReviewed
      ..lastMistakeDate = mistake;
    return true;
  }
}
