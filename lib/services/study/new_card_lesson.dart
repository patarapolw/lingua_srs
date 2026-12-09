import '../../models/lesson.dart';
import '../../models/saved_time.dart';
import '../../models/srs_card.dart';

/// The lesson whose new cards the user last started in a review opened from
/// that lesson (its own Study, cram or Learn New Words): the review of every
/// lesson of its language starts its new cards there (#225). One is kept per
/// language, saved on the device and synced as a `new_card_lesson` record.
class NewCardLesson {
  const NewCardLesson(this.lessonId, this.at);

  final String lessonId;

  /// When the lesson's new card was started, or for a [guess], when the
  /// card it was guessed from was. Of two devices' records, the later wins.
  final DateTime at;

  Map<String, dynamic> toJson() => {'lessonId': lessonId, 'at': savedTime(at)};

  /// Null when [json] is not one.
  static NewCardLesson? fromJson(Object? json) {
    if (json is! Map) return null;
    final lessonId = json['lessonId'];
    final at = json['at'] is String ? tryLoadedTime(json['at']) : null;
    if (lessonId is! String || lessonId.isEmpty || at == null) return null;
    return NewCardLesson(lessonId, at);
  }

  /// A first guess for each language of [lessons], made once, for libraries
  /// from before these were recorded: of the lessons that still have new
  /// cards, the one whose newest card was started last. A lesson with no new
  /// cards left can't be where new cards go on from, which leaves out most
  /// lessons whose history came from an import, and those new cards spilled
  /// into from the lesson before it: they only start once it has none left.
  /// A language with no such lesson gets none, and starts at the topmost.
  static Map<String, NewCardLesson> guess(Iterable<Lesson> lessons) {
    final guesses = <String, NewCardLesson>{};
    for (final lesson in lessons) {
      DateTime? latest;
      var hasNewCards = false;
      for (final vocab in lesson.vocabularies) {
        for (final card in [
          vocab.cardTargetToNative,
          vocab.cardNativeToTarget,
        ]) {
          if (card.isActive && card.status == SrsStatus.isNew) {
            hasNewCards = true;
          }
          final at = card.introducedAt;
          if (at != null && (latest == null || at.isAfter(latest))) {
            latest = at;
          }
        }
      }
      if (!hasNewCards || latest == null) continue;
      final language = lesson.languageKey;
      final known = guesses[language];
      if (known == null || latest.isAfter(known.at)) {
        guesses[language] = NewCardLesson(lesson.id, latest);
      }
    }
    return guesses;
  }

  @override
  bool operator ==(Object other) =>
      other is NewCardLesson && other.lessonId == lessonId && other.at == at;

  @override
  int get hashCode => Object.hash(lessonId, at);
}
