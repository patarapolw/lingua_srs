import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/study/review_limit.dart';

void main() {
  final start = DateTime(2026, 1, 1, 8);
  DateTime at(double hours) =>
      start.add(Duration(minutes: (hours * 60).round()));

  /// [count] reviews a minute apart.
  List<DateTime> sitting(double hours, int count) => [
    for (var i = 0; i < count; i++) at(hours + i / 60),
  ];

  /// Reviews that count toward the limit at [hours], of the [times] the app
  /// still keeps then.
  int held(List<DateTime> times, double hours) {
    final now = at(hours);
    final kept = times.where(
      (time) => !time.isAfter(now) && ReviewLimit.keeps(time, now),
    );
    final since = ReviewLimit.heldSince(kept, now);
    return since == null
        ? 0
        : kept.where((time) => !time.isBefore(since)).length;
  }

  group('ReviewLimit', () {
    test('nothing counts with no reviews', () {
      expect(ReviewLimit.heldSince(const [], start), isNull);
    });

    test('a sitting frees its places together, 24 hours after it began', () {
      final times = sitting(0, 40);
      expect(held(times, 1), 40);
      expect(held(times, 23.98), 40);
      expect(held(times, 24), 0);
    });

    test('each sitting of a day comes back at its own hour', () {
      final times = [...sitting(0, 40), ...sitting(11, 60)];
      expect(held(times, 23.98), 100);
      expect(held(times, 24), 60);
      expect(held(times, 34.98), 60);
      expect(held(times, 35), 0);
    });

    test('a review 2 hours after the first one starts a new group', () {
      final times = [at(0), at(1.9), at(2), at(3)];
      expect(held(times, 24), 2);
      expect(held(times, 26), 0);
    });

    test('dropping old times does not move the groups', () {
      // Sittings that run on past 2 hours, every day for a week, with a
      // night between them.
      final times = [
        for (var day = 0; day < 7; day++)
          for (var hour = 0.0; hour < 14; hour += 0.25) at(day * 24 + hour),
      ];
      final day = 6 * 24.0;
      // The day before's reviews come back 8 at a time, every 2 hours.
      final counts = [
        for (var hour = -0.05; hour < 14; hour += 0.05)
          held([
            for (final time in times)
              if (time.isBefore(at(day))) time,
          ], day + hour),
      ];
      final steps = {
        for (var i = 1; i < counts.length; i++) counts[i - 1] - counts[i],
      };
      expect(steps, {0, 8});
      expect(counts.first, 56);
      expect(counts.last, 0);
    });
  });
}
