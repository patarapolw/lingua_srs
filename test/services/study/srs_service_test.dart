import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/study/srs_service.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('SM-2 scheduling', () {
    test('SRS SM-2 calculations work properly', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      expect(card.status, SrsStatus.isNew);
      expect(card.repetitions, 0);

      // 1. Good review
      SrsService.processReview(card, SrsRating.good);
      expect(card.repetitions, 1);
      expect(card.interval, 1);
      expect(card.status, SrsStatus.review);

      // 2. Good review again
      SrsService.processReview(card, SrsRating.good);
      expect(card.repetitions, 2);
      expect(card.interval, 6);

      // 3. Again (reset with 1-hour minimum repetition)
      SrsService.processReview(card, SrsRating.again);
      expect(card.repetitions, 0);
      expect(card.interval, 0);
      expect(card.status, SrsStatus.learning);
      expect(card.dueDate.difference(DateTime.now()).inMinutes >= 55, isTrue);
      expect(card.dueDate.difference(DateTime.now()).inMinutes <= 65, isTrue);
    });

    test('Resetting SRS progress keeps card visibility and identity', () {
      final card = SrsCard(
        id: 'card-id',
        direction: CardDirection.nativeToTarget,
        isEnabled: false,
        interval: 10,
        repetitions: 4,
        easeFactor: 2.8,
        dueDate: DateTime(2030),
        lastReviewed: DateTime(2025),
        status: SrsStatus.review,
      );

      card.resetProgress();

      expect(card.id, 'card-id');
      expect(card.direction, CardDirection.nativeToTarget);
      expect(card.isEnabled, isFalse);
      expect(card.interval, 0);
      expect(card.repetitions, 0);
      expect(card.easeFactor, 2.5);
      expect(card.status, SrsStatus.isNew);
      expect(card.lastReviewed, isNull);
      expect(
        card.dueDate.isBefore(DateTime.now().add(const Duration(seconds: 1))),
        isTrue,
      );
    });

    test('Tracks mistakes, lapses, and recent mistakes queue', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      expect(card.lapses, 0);
      expect(card.lastMistakeDate, isNull);
      expect(card.hasRecentMistake, isFalse);

      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 1);
      expect(card.lastMistakeDate, isNotNull);
      expect(card.lastRating, SrsRating.again);
      expect(card.hasRecentMistake, isTrue);

      // Reviewing with Good clears active recent mistake state
      SrsService.processReview(card, SrsRating.good);
      expect(card.lastRating, SrsRating.good);
      expect(card.hasRecentMistake, isFalse);
      expect(card.lapses, 1); // retains total lapse count
    });
  });
}
