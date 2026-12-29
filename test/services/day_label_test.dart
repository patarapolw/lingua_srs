import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/day_label.dart';

void main() {
  final now = DateTime(2026, 3, 2, 0, 30);

  test('names today and yesterday by calendar day, not by hours', () {
    expect(dayLabel(DateTime(2026, 3, 2, 0, 1), now), 'Today');
    expect(dayLabel(DateTime(2026, 3, 2, 23, 59), now), 'Today');
    expect(dayLabel(DateTime(2026, 3, 1, 23, 59), now), 'Yesterday');
    expect(dayLabel(DateTime(2026, 3, 1), now), 'Yesterday');
  });

  test('writes the month of any other day as a word', () {
    expect(dayLabel(DateTime(2026, 2, 28, 23, 59), now), '28 Feb 2026');
    expect(dayLabel(DateTime(2025, 10, 12), now), '12 Oct 2025');
    // A device whose clock is ahead can sync a message from tomorrow.
    expect(dayLabel(DateTime(2026, 3, 3), now), '3 Mar 2026');
  });

  test('takes a time in UTC by its local day', () {
    final local = DateTime(2026, 3, 1, 23, 59);
    expect(dayLabel(local.toUtc(), now), 'Yesterday');
    expect(isSameDay(local.toUtc(), DateTime(2026, 3, 1)), isTrue);
    expect(isSameDay(local, now), isFalse);
  });

  test('every day of a year is one day after the last', () {
    // Where the clocks change, two of these days have 23 and 25 hours.
    for (var day = 1; day <= 365; day++) {
      final date = DateTime(2026, 1, day);
      expect(
        dayLabel(date, DateTime(2026, 1, day + 1)),
        'Yesterday',
        reason: '$date',
      );
    }
  });
}
