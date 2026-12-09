import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/study/new_card_lesson.dart';

final _day = DateTime(2026, 11, 5);

/// A word whose first card was started [startedDay] days after [_day], or a
/// new one; [allStarted] starts its other card too.
VocabItem _word(String name, {int? startedDay, bool allStarted = false}) {
  SrsCard card(CardDirection direction, bool started) => SrsCard(
    direction: direction,
    status: started ? SrsStatus.review : SrsStatus.isNew,
    introducedAt: started ? _day.add(Duration(days: startedDay!)) : null,
  );
  return VocabItem(
    targetWord: name,
    translation: name,
    pos: 'noun',
    cardTargetToNative: card(CardDirection.targetToNative, startedDay != null),
    cardNativeToTarget: card(CardDirection.nativeToTarget, allStarted),
  );
}

Lesson _lesson(String language, String title, List<VocabItem> words) =>
    Lesson(targetLanguage: language, title: title, vocabularies: words);

void main() {
  group('NewCardLesson.guess', () {
    test('the lesson with new cards left whose card was started last', () {
      final older = _lesson('ko', 'Older', [_word('a', startedDay: 1)]);
      final newer = _lesson('ko', 'Newer', [_word('b', startedDay: 2)]);

      expect(NewCardLesson.guess([older, newer]), {
        'ko': NewCardLesson(newer.id, _day.add(const Duration(days: 2))),
      });
    });

    test('leaves out a lesson with no new cards left, as an import makes', () {
      final studied = _lesson('ko', 'Studied', [_word('a', startedDay: 1)]);
      final imported = _lesson('ko', 'Imported', [
        _word('b', startedDay: 5, allStarted: true),
      ]);

      expect(
        NewCardLesson.guess([studied, imported])['ko']?.lessonId,
        studied.id,
      );
    });

    test('each language gets its own; one never started gets none', () {
      final korean = _lesson('ko', 'K', [_word('a', startedDay: 1)]);
      final chinese = _lesson('zh-tw', 'Z', [_word('b', startedDay: 2)]);
      final german = _lesson('de', 'D', [_word('c')]);

      final guesses = NewCardLesson.guess([korean, chinese, german]);

      expect(
        guesses.keys,
        unorderedEquals([korean.languageKey, chinese.languageKey]),
      );
      expect(guesses[korean.languageKey]?.lessonId, korean.id);
      expect(guesses[chinese.languageKey]?.lessonId, chinese.id);
    });
  });

  group('NewCardLesson JSON', () {
    test('round-trips', () {
      final lesson = NewCardLesson('l1', DateTime(2026, 11, 5, 9, 30));

      expect(NewCardLesson.fromJson(lesson.toJson()), lesson);
    });

    test('is null when it is not one', () {
      expect(NewCardLesson.fromJson(null), isNull);
      expect(NewCardLesson.fromJson({'lessonId': 'l1'}), isNull);
      expect(
        NewCardLesson.fromJson({'lessonId': '', 'at': '2026-11-05'}),
        isNull,
      );
    });
  });
}
