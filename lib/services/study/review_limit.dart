/// How the 24-hour review limit frees its places.
///
/// Freed one review at a time, places would come back for as long as a
/// sitting took, during and right after the next day's review at that hour,
/// and the count of cards to study would go up by one again and again
/// (#666). Instead, reviews made within [groupLength] of the first one are a
/// group, and free their places together, 24 hours ([refillAfter]) after the
/// first one.
class ReviewLimit {
  ReviewLimit._();

  /// How long after its first review a group counts toward the limit.
  static const refillAfter = Duration(hours: 24);

  /// Reviews within this span of a group's first one belong to the group. A
  /// place can come back up to this much earlier than [refillAfter] its own
  /// review.
  static const groupLength = Duration(hours: 2);

  /// How long review times are kept: past [refillAfter], since a group is
  /// found from its first review. Groups are counted from the oldest time
  /// kept, so dropping old times could move them, but a review after a pause
  /// of [groupLength] always starts one. A day more than [refillAfter] has
  /// such a pause: a night's sleep.
  static const keepTimes = Duration(hours: 48);

  /// Whether a review made at [time] is still kept at [now] ([keepTimes]).
  static bool keeps(DateTime time, DateTime now) =>
      now.difference(time) < keepTimes;

  /// The first review of the oldest group that has not freed its places at
  /// [now], given all [times] kept, in any order. Every review from it on
  /// counts toward the limit. Null when none does.
  static DateTime? heldSince(Iterable<DateTime> times, DateTime now) {
    DateTime? groupStart;
    for (final time in times.toList()..sort()) {
      if (time.isAfter(now)) break;
      if (groupStart == null || time.difference(groupStart) >= groupLength) {
        groupStart = time;
        if (now.difference(groupStart) < refillAfter) return groupStart;
      }
    }
    return null;
  }
}
