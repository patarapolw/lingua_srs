import 'saved_time.dart';

/// How often review cards showed one sentence with their answer, and when
/// they last did (#584). New words found in such sentences come first
/// among new cards, and have lessons of their own in *Regroup words*.
///
/// Kept per language (`Lesson.languageKey` of the card's lesson) and sentence
/// id, and synced as one `seen_sentence` record each.
class SeenSentence {
  const SeenSentence({required this.lastShown, required this.count});

  final DateTime lastShown;

  /// How many cards showed it, a repeat of a card after Again included.
  final int count;

  /// This record with one more showing at [now].
  SeenSentence shownAt(DateTime now) =>
      SeenSentence(lastShown: now, count: count + 1);

  /// This record and [other], of a sentence merged into this one's.
  SeenSentence joinedWith(SeenSentence other) => SeenSentence(
    lastShown: other.lastShown.isAfter(lastShown) ? other.lastShown : lastShown,
    count: count + other.count,
  );

  /// This record and [other], another device's of the same sentence: the
  /// later time and the larger count. Not the sum, since each device's count
  /// goes on from what it pulled; cards shown on both between two syncs are
  /// counted on one of them.
  SeenSentence syncedWith(SeenSentence other) => SeenSentence(
    lastShown: other.lastShown.isAfter(lastShown) ? other.lastShown : lastShown,
    count: other.count > count ? other.count : count,
  );

  Map<String, dynamic> toJson() => {
    'lastShown': savedTime(lastShown),
    'count': count,
  };

  /// Null when [json] is not one.
  static SeenSentence? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = json['lastShown'];
    final lastShown = at is String ? tryLoadedTime(at) : null;
    final count = json['count'];
    if (lastShown == null || count is! int || count < 1) return null;
    return SeenSentence(lastShown: lastShown, count: count);
  }

  @override
  bool operator ==(Object other) =>
      other is SeenSentence &&
      other.lastShown == lastShown &&
      other.count == count;

  @override
  int get hashCode => Object.hash(lastShown, count);
}
