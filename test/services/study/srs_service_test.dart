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
      expect(card.lapses, 0); // failing a new card is no lapse (#424)
      expect(card.lastMistakeDate, isNotNull);
      expect(card.lastRating, SrsRating.again);
      expect(card.hasRecentMistake, isTrue);

      // Reviewing with Good clears active recent mistake state
      SrsService.processReview(card, SrsRating.good);
      expect(card.lastRating, SrsRating.good);
      expect(card.hasRecentMistake, isFalse);
      expect(card.lapses, 0);

      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 1);
      expect(card.hasRecentMistake, isTrue);

      SrsService.processReview(card, SrsRating.good);
      expect(card.hasRecentMistake, isFalse);
      expect(card.lapses, 1); // retains total lapse count
    });
  });
  group('Again while relearning (#344)', () {
    SrsCard reviewCard() => SrsCard(
      direction: CardDirection.nativeToTarget,
      interval: 10,
      repetitions: 3,
      easeFactor: 2.5,
      status: SrsStatus.review,
      lapses: 1,
    );

    void expectDueInAnHour(SrsCard card) {
      final minutes = card.dueDate.difference(DateTime.now()).inMinutes;
      expect(minutes, inInclusiveRange(55, 65));
    }

    test('Again on a review card counts a lapse and costs ease', () {
      final card = reviewCard();
      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 2);
      expect(card.easeFactor, closeTo(2.3, 1e-9));
      expect(card.status, SrsStatus.learning);
      expect(SrsService.isRelearning(card), isTrue);
      expectDueInAnHour(card);
    });

    test('Again again while relearning keeps lapses and ease', () {
      final card = reviewCard();
      SrsService.processReview(card, SrsRating.again);
      final firstMistake = card.lastMistakeDate!;
      card.lastMistakeDate = firstMistake.subtract(const Duration(hours: 2));

      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 2);
      expect(card.easeFactor, closeTo(2.3, 1e-9));
      expect(card.status, SrsStatus.learning);
      expect(card.interval, 0);
      expect(card.repetitions, 0);
      expectDueInAnHour(card);
      expect(card.lastMistakeDate!.isBefore(firstMistake), isFalse);
      expect(card.lastRating, SrsRating.again);
    });

    test('Good while relearning, then Again from review, lapses again', () {
      final card = reviewCard();
      SrsService.processReview(card, SrsRating.again);
      SrsService.processReview(card, SrsRating.good);
      expect(card.status, SrsStatus.review);
      expect(SrsService.isRelearning(card), isFalse);

      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 3);
      expect(card.easeFactor, closeTo(2.1, 1e-9));
    });

    test('previewInterval for Again while relearning is 1 h and changes '
        'nothing', () {
      final card = reviewCard();
      SrsService.processReview(card, SrsRating.again);
      final before = (
        card.lapses,
        card.easeFactor,
        card.dueDate,
        card.lastMistakeDate,
        card.status,
      );

      final preview = SrsService.previewInterval(card, SrsRating.again);
      expect(preview.inMinutes, inInclusiveRange(55, 65));
      expect((
        card.lapses,
        card.easeFactor,
        card.dueDate,
        card.lastMistakeDate,
        card.status,
      ), before);
    });
  });

  group('Again on a new card (#424)', () {
    SrsCard newCard() => SrsCard(direction: CardDirection.nativeToTarget);

    void expectDueInAnHour(SrsCard card) {
      final minutes = card.dueDate.difference(DateTime.now()).inMinutes;
      expect(minutes, inInclusiveRange(55, 65));
    }

    test('becomes learning in 1 h with no lapse and its ease kept', () {
      final card = newCard();
      SrsService.processReview(card, SrsRating.again);
      expect(card.status, SrsStatus.learning);
      expect(SrsService.isRelearning(card), isTrue);
      expect(card.interval, 0);
      expect(card.repetitions, 0);
      expect(card.lapses, 0);
      expect(card.easeFactor, 2.5);
      expect(card.introducedAt, isNotNull);
      expect(card.lastMistakeDate, isNotNull);
      expect(card.lastRating, SrsRating.again);
      expectDueInAnHour(card);

      // Again again in the learning step changes nothing more either.
      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 0);
      expect(card.easeFactor, 2.5);
      expectDueInAnHour(card);
    });

    test('keeps a lapse it already had', () {
      final card = newCard()..lapses = 1;
      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 1);
      expect(card.easeFactor, 2.5);
    });

    test('once learned, Again counts a lapse and costs ease', () {
      final card = newCard();
      SrsService.processReview(card, SrsRating.again);
      SrsService.processReview(card, SrsRating.good);
      expect(card.status, SrsStatus.review);

      SrsService.processReview(card, SrsRating.again);
      expect(card.lapses, 1);
      expect(card.easeFactor, closeTo(2.3, 1e-9));
    });

    test('previewInterval for Again is 1 h and changes nothing', () {
      final card = newCard();
      final before = (
        card.status,
        card.lapses,
        card.easeFactor,
        card.interval,
        card.dueDate,
        card.introducedAt,
      );

      final preview = SrsService.previewInterval(card, SrsRating.again);
      expect(preview.inMinutes, inInclusiveRange(55, 65));
      expect((
        card.status,
        card.lapses,
        card.easeFactor,
        card.interval,
        card.dueDate,
        card.introducedAt,
      ), before);
    });
  });

  group('Recent Agains (#565)', () {
    test('every review but a new card\'s first goes into the history, and '
        'no Again before it is first answered right', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(card, SrsRating.again); // new: left out
      expect(card.againHistory, isNull);
      SrsService.processReview(card, SrsRating.again); // not learned yet
      SrsService.processReview(card, SrsRating.again); // not learned yet
      expect(card.againHistory, isNull);
      SrsService.processReview(card, SrsRating.good); // relearning, right
      expect(card.againHistory, isNull);

      SrsService.processReview(card, SrsRating.good);
      SrsService.processReview(card, SrsRating.hard);
      SrsService.processReview(card, SrsRating.again); // a lapse
      SrsService.processReview(card, SrsRating.again); // relearning, no lapse
      // The right answer that ends relearning is left out (#651).
      SrsService.processReview(card, SrsRating.good);
      SrsService.processReview(card, SrsRating.easy);
      expect(card.againHistory, '00110');
      // Once learned, Agains in relearning count, unlike in the total.
      expect(card.recentAgains, 2);
      expect(card.lapses, 1);
      SrsService.processReview(card, SrsRating.good);
      SrsService.processReview(card, SrsRating.good);
      expect(card.againHistory, '0011000');
    });

    test('a card failed at every 6-day review becomes a leech (#651)', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(card, SrsRating.good); // new: left out
      for (var i = 1; i <= 3; i++) {
        SrsService.processReview(card, SrsRating.good);
        expect(card.interval, 6);
        SrsService.processReview(card, SrsRating.again);
        expect(card.isLeech, i == 3);
        SrsService.processReview(card, SrsRating.good); // relearning
        expect(card.interval, 1);
      }
      expect(card.againHistory, '010101');
    });

    test('a card from before starts its history from its total', () {
      final card = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        interval: 30,
        repetitions: 5,
        lapses: 10,
      );
      SrsService.processReview(card, SrsRating.good);
      expect(card.againHistory, '11111110');
      expect(card.recentAgains, 7);
      expect(card.lapses, 10);
    });

    test('previewing a rating leaves the history as it was', () {
      final card = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        interval: 6,
        repetitions: 2,
        againHistory: '01',
      );
      for (final rating in SrsRating.values) {
        SrsService.previewInterval(card, rating);
        expect(card.againHistory, '01');
      }
      final fresh = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        interval: 6,
        repetitions: 2,
        lapses: 3,
      );
      SrsService.previewInterval(fresh, SrsRating.again);
      expect(fresh.againHistory, isNull);
    });
  });
}
