import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/study/srs_service.dart';
import 'package:lingua_srs/widgets/card_direction_chip.dart';

SrsCard cardWith({
  int interval = 0,
  int repetitions = 0,
  double easeFactor = 2.5,
  SrsStatus status = SrsStatus.review,
}) => SrsCard(
  direction: CardDirection.targetToNative,
  interval: interval,
  repetitions: repetitions,
  easeFactor: easeFactor,
  status: status,
);

/// The interval in days a rating gives, on a copy of [card].
int daysFor(SrsCard card, SrsRating rating) {
  final copy = cardWith(
    interval: card.interval,
    repetitions: card.repetitions,
    easeFactor: card.easeFactor,
    status: card.status,
  );
  SrsService.processReview(copy, rating);
  return copy.interval;
}

void main() {
  group('Good vs Easy', () {
    test('Easy is longer than Good after repeated Hard (interval 0)', () {
      // Hard used to leave interval 0 with repetitions growing, which made
      // Good and Easy both round to the 1 day minimum.
      final card = cardWith(interval: 0, repetitions: 3);

      final good = daysFor(card, SrsRating.good);
      final easy = daysFor(card, SrsRating.easy);

      expect(good, 1);
      expect(easy, greaterThan(good));
      expect(easy, greaterThanOrEqualTo(2));
    });

    test('Easy is longer than Good when both round to 3 days', () {
      // 1 * 2.5 = 2.5 -> 3 and 1 * 2.5 * 1.3 = 3.25 -> 3.
      final card = cardWith(interval: 1, repetitions: 2);

      expect(daysFor(card, SrsRating.good), 3);
      expect(daysFor(card, SrsRating.easy), 4);
    });

    test('Easy is at worst 2 days and beats Good for any history', () {
      for (var repetitions = 0; repetitions < 8; repetitions++) {
        for (final interval in [0, 1, 2, 3, 6, 15, 40, 200]) {
          for (final ease in [1.3, 1.8, 2.5, 3.1]) {
            final card = cardWith(
              interval: interval,
              repetitions: repetitions,
              easeFactor: ease,
            );
            final good = daysFor(card, SrsRating.good);
            final easy = daysFor(card, SrsRating.easy);
            final reason = 'reps $repetitions, interval $interval, ease $ease';

            expect(good, greaterThanOrEqualTo(1), reason: reason);
            expect(easy, greaterThanOrEqualTo(2), reason: reason);
            expect(easy, greaterThan(good), reason: reason);
          }
        }
      }
    });

    test('the due date follows the interval', () {
      final card = cardWith(interval: 0, repetitions: 3);
      SrsService.processReview(card, SrsRating.easy);

      expect(card.dueDate.difference(card.lastReviewed!).inDays, card.interval);
    });

    test('first reviews are unchanged: Good 1 d, Easy 4 d', () {
      final good = SrsCard(direction: CardDirection.targetToNative);
      final easy = SrsCard(direction: CardDirection.targetToNative);

      SrsService.processReview(good, SrsRating.good);
      SrsService.processReview(easy, SrsRating.easy);

      expect(good.interval, 1);
      expect(easy.interval, 4);
    });
  });

  group('Month labels', () {
    String label(int days) => SrsService.formatDuration(Duration(days: days));

    test('show one decimal below 10 months', () {
      expect(label(29), '29d');
      expect(label(33), '1.1mo');
      expect(label(45), '1.5mo');
      expect(label(100), '3.3mo');
      expect(label(296), '9.9mo');
    });

    test('drop a trailing .0', () {
      expect(label(30), '1mo');
      expect(label(60), '2mo');
      expect(label(271), '9mo');
    });

    test('are whole from 10 months', () {
      expect(label(299), '10mo');
      expect(label(300), '10mo');
      expect(label(330), '11mo');
      expect(label(364), '12mo');
      expect(label(365), '1.0y');
    });

    test('Good and Easy never share a label at any ease from the floor', () {
      // Kept to about 50 000 cases so CI stays fast. Easy is about 1.3x
      // Good, so the pair is closest at the floor ease: that one is checked
      // at every interval up to about 55 years. Other eases, up to 5 in 0.1
      // steps, are checked every day up to 400 days (Good past 500 days,
      // through the month labels into years) and then every 7 days to 3000.
      // Repetitions 0 and 1 give fixed intervals, so one case each covers
      // them; from 2 on, the intervals depend only on interval and ease.
      // One card, changed in place: a new card per case would make an id.
      final card = cardWith();
      var checked = 0;
      void check(int repetitions, int interval, double ease) {
        card
          ..repetitions = repetitions
          ..interval = interval
          ..easeFactor = ease;
        final good = SrsService.goodInterval(card);
        final easy = SrsService.easyInterval(card);
        final goodLabel = SrsService.formatDuration(Duration(days: good));
        final easyLabel = SrsService.formatDuration(Duration(days: easy));
        if (goodLabel == easyLabel) {
          fail(
            'reps $repetitions, interval $interval, ease $ease: '
            'Good $good d and Easy $easy d both show $goodLabel',
          );
        }
        checked++;
      }

      check(0, 0, 2.5);
      check(1, 1, 2.5);
      for (var interval = 0; interval <= 20000; interval++) {
        check(2, interval, SrsCard.minEaseFactor);
      }
      for (var e = 14; e <= 50; e++) {
        for (var interval = 0; interval <= 3000; interval++) {
          if (interval > 400 && interval % 7 != 0) continue;
          check(2, interval, e / 10);
        }
      }
      expect(checked, greaterThan(40000));
    });

    test('the buttons show the same labels as formatDuration', () {
      final card = cardWith(interval: 200, repetitions: 5, easeFactor: 1.3);
      String nextIn(SrsRating rating) =>
          SrsService.formatDuration(SrsService.previewInterval(card, rating));

      // 200 * 1.3 = 260 d; 200 * 1.3 * 1.3 = 338 d.
      expect(nextIn(SrsRating.good), '8.7mo');
      expect(nextIn(SrsRating.easy), '11mo');
    });
  });

  group('Ease floor', () {
    test('a review never takes the ease below the floor', () {
      final card = cardWith(interval: 10, repetitions: 4, easeFactor: 1.35);

      SrsService.processReview(card, SrsRating.again);
      expect(card.easeFactor, SrsCard.minEaseFactor);
      SrsService.processReview(card, SrsRating.hard);
      expect(card.easeFactor, SrsCard.minEaseFactor);
    });

    test('a card loaded with a lower ease is raised to the floor', () {
      final json = cardWith(interval: 30, repetitions: 3).toJson()
        ..['easeFactor'] = 0.8;

      expect(SrsCard.fromJson(json).easeFactor, SrsCard.minEaseFactor);
    });

    test('a card loaded at or above the floor keeps its ease', () {
      final json = cardWith(interval: 30, repetitions: 3).toJson()
        ..['easeFactor'] = 2.1;

      expect(SrsCard.fromJson(json).easeFactor, 2.1);
    });
  });

  group('Good growth', () {
    test('Good always leaves a 1 day card, even at the ease floor', () {
      final card = cardWith(interval: 1, repetitions: 5, easeFactor: 1.3);

      final intervals = <int>[];
      for (var i = 0; i < 6; i++) {
        SrsService.processReview(card, SrsRating.good);
        intervals.add(card.interval);
      }

      expect(intervals.first, 2);
      expect(intervals, orderedEquals([...intervals]..sort()));
      expect(intervals.toSet(), hasLength(intervals.length));
      expect(intervals.last, greaterThan(5));
    });

    test('Good is longer than the current interval after 2 repetitions', () {
      for (var repetitions = 2; repetitions < 8; repetitions++) {
        for (final interval in [0, 1, 2, 3, 6, 15, 40, 200]) {
          for (final ease in [1.3, 1.5, 2.5, 3.1]) {
            final card = cardWith(
              interval: interval,
              repetitions: repetitions,
              easeFactor: ease,
            );

            expect(
              daysFor(card, SrsRating.good),
              greaterThan(interval),
              reason: 'reps $repetitions, interval $interval, ease $ease',
            );
          }
        }
      }
    });

    test('mature intervals still follow interval * ease', () {
      final card = cardWith(interval: 20, repetitions: 5, easeFactor: 2.5);

      expect(daysFor(card, SrsRating.good), 50);
    });
  });

  group('Hard', () {
    test('is always shown as 12 h', () {
      for (final interval in [0, 1, 6, 15, 90]) {
        final card = cardWith(interval: interval, repetitions: 3);

        final shown = SrsService.previewInterval(card, SrsRating.hard);

        expect(shown, const Duration(hours: 12), reason: 'interval $interval');
        expect(SrsService.formatDuration(shown), '12h');
      }
    });

    test('also comes back in 12 h on a mature card', () {
      final card = cardWith(interval: 30, repetitions: 5);
      SrsService.processReview(card, SrsRating.hard);

      expect(card.dueDate.difference(card.lastReviewed!), SrsService.hardDelay);
      expect(card.status, SrsStatus.review);
    });

    test('keeps a hidden interval shorter than Good', () {
      for (var repetitions = 0; repetitions < 8; repetitions++) {
        for (final interval in [0, 1, 2, 3, 6, 15, 40, 200]) {
          final card = cardWith(interval: interval, repetitions: repetitions);
          final good = daysFor(card, SrsRating.good);
          final hard = daysFor(card, SrsRating.hard);
          final reason = 'reps $repetitions, interval $interval';

          expect(hard, greaterThanOrEqualTo(1), reason: reason);
          if (good > 1) {
            expect(hard, lessThan(good), reason: reason);
          } else {
            expect(hard, 1, reason: reason);
          }
        }
      }
    });

    test('keeps the interval of a mature card', () {
      final card = cardWith(interval: 6, repetitions: 2);
      SrsService.processReview(card, SrsRating.hard);

      expect(card.interval, 6);
      expect(card.repetitions, 3);
      expect(card.easeFactor, closeTo(2.35, 1e-9));
    });

    test('Hard then Good is never longer than Good alone (#339)', () {
      for (var repetitions = 2; repetitions < 8; repetitions++) {
        for (final interval in [1, 2, 3, 6, 15, 30, 100, 200]) {
          for (final ease in [1.3, 1.4, 1.5, 2.0, 2.5, 3.1]) {
            final card = cardWith(
              interval: interval,
              repetitions: repetitions,
              easeFactor: ease,
            );
            final goodAlone = daysFor(card, SrsRating.good);

            for (var hards = 1; hards <= 3; hards++) {
              SrsService.processReview(card, SrsRating.hard);

              expect(
                daysFor(card, SrsRating.good),
                allOf(greaterThan(interval), lessThanOrEqualTo(goodAlone)),
                reason:
                    'reps $repetitions, interval $interval, ease $ease, '
                    '$hards times Hard',
              );
            }
          }
        }
      }
    });

    test('a new card rated Hard has a hidden interval of 1 day', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(card, SrsRating.hard);

      expect(card.interval, 1);
      expect(card.dueDate.difference(card.lastReviewed!).inHours, 12);
    });

    test('the next Good builds on the hidden interval', () {
      final card = cardWith(interval: 10, repetitions: 4);
      SrsService.processReview(card, SrsRating.hard);
      final hidden = card.interval;
      final ease = card.easeFactor;

      SrsService.processReview(card, SrsRating.good);

      expect(card.interval, (hidden * ease).round());
    });

    test('previewing leaves the card untouched', () {
      final card = cardWith(interval: 10, repetitions: 4);
      final due = card.dueDate;

      SrsService.previewInterval(card, SrsRating.hard);

      expect(card.interval, 10);
      expect(card.repetitions, 4);
      expect(card.easeFactor, 2.5);
      expect(card.dueDate, due);
    });

    test('status label shows 12h, not the hidden interval', () {
      final card = cardWith(interval: 10, repetitions: 4);
      SrsService.processReview(card, SrsRating.hard);

      expect(cardStatusLabel(card), isNot('${card.interval}d'));
      expect(cardStatusLabel(card), matches(RegExp(r'^1[12]h$')));
    });
  });
}
