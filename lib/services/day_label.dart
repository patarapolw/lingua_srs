/// A day as the app writes it beside something saved: *Today*, *Yesterday* or
/// *12 Oct 2026*. The month is a word, since 10/12/2026 can be read two ways.
library;

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Whether [a] and [b] are on the same day, in local time.
bool isSameDay(DateTime a, DateTime b) => _dayNumber(a) == _dayNumber(b);

/// The day of [time], as seen at [now], both in local time.
String dayLabel(DateTime time, DateTime now) {
  switch (_dayNumber(now) - _dayNumber(time)) {
    case 0:
      return 'Today';
    case 1:
      return 'Yesterday';
  }
  final local = time.toLocal();
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}

/// Counts days in UTC, where each has 24 hours: between local midnights, a day
/// when the clocks change has 23 or 25.
int _dayNumber(DateTime time) {
  final local = time.toLocal();
  return DateTime.utc(
        local.year,
        local.month,
        local.day,
      ).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}
