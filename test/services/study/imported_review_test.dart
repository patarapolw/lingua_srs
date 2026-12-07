import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/study/imported_review.dart';

void main() {
  final last = DateTime(2026, 11, 1, 9);

  ImportedReview review({
    SrsRating rating = SrsRating.good,
    DateTime? lastReviewed,
    double easeFactor = 2.7,
  }) => ImportedReview(
    vocabId: 'pleco-PACE-1',
    firstReviewed: DateTime(2026, 9, 1),
    lastReviewed: lastReviewed ?? last,
    dueDate: (lastReviewed ?? last).add(const Duration(days: 16)),
    interval: 16,
    easeFactor: easeFactor,
    repetitions: 4,
    lapses: 1,
    lastRating: rating,
    lastMistake: rating == SrsRating.again ? lastReviewed ?? last : null,
    source: 'pleco',
  );

  SrsCard card() => SrsCard(
    id: 'card',
    direction: CardDirection.targetToNative,
    dueDate: DateTime(2026, 1, 1),
  );

  test('raises an ease below the floor to it', () {
    final target = card();

    expect(review(easeFactor: 0.8).applyTo(target), isTrue);
    expect(target.easeFactor, SrsCard.minEaseFactor);
  });

  test('puts the progress on a new card', () {
    final target = card();

    expect(review().applyTo(target), isTrue);
    expect(target.status, SrsStatus.review);
    expect(target.interval, 16);
    expect(target.repetitions, 4);
    expect(target.easeFactor, 2.7);
    expect(target.lapses, 1);
    expect(target.lastReviewed, last);
    expect(target.lastRating, SrsRating.good);
    expect(target.dueDate, last.add(const Duration(days: 16)));
    expect(target.introducedAt, DateTime(2026, 9, 1));
  });

  test('a card last answered wrong is learning again', () {
    final target = card();

    review(rating: SrsRating.again).applyTo(target);

    expect(target.status, SrsStatus.learning);
    expect(target.interval, 0);
    expect(target.repetitions, 0);
    expect(target.lastMistakeDate, last);
  });

  test('keeps a card reviewed in the app since', () {
    final target = card();
    review().applyTo(target);
    final later = last.add(const Duration(days: 3));
    target
      ..lastReviewed = later
      ..interval = 40;

    expect(review().applyTo(target), isFalse);
    expect(target.interval, 40);
    expect(target.lastReviewed, later);
  });

  test('the same reviews again change nothing', () {
    final target = card();
    review().applyTo(target);

    expect(review().applyTo(target), isFalse);
  });

  test('corrects a card still as an import of the same reviews left it, '
      'and the mistake date that import set (#426)', () {
    final target = card();
    // Read the wrong way round before #426: the last grade looked wrong.
    review(rating: SrsRating.again).applyTo(target);
    expect(target.lastMistakeDate, last);

    expect(review().applyTo(target), isTrue);

    expect(target.status, SrsStatus.review);
    expect(target.interval, 16);
    expect(target.repetitions, 4);
    expect(target.lastRating, SrsRating.good);
    expect(target.lastMistakeDate, isNull);
  });

  test('keeps a mistake made at another time', () {
    final earlier = last.subtract(const Duration(days: 30));
    final target = card()..lastMistakeDate = earlier;

    review().applyTo(target);

    expect(target.lastMistakeDate, earlier);
  });

  test('takes reviews made in the other app since the last import', () {
    final target = card();
    review().applyTo(target);

    final newer = review(lastReviewed: last.add(const Duration(days: 20)));
    expect(newer.applyTo(target), isTrue);
    expect(target.lastReviewed, last.add(const Duration(days: 20)));
    // Still the day it was first studied.
    expect(target.introducedAt, DateTime(2026, 9, 1));
  });
}
