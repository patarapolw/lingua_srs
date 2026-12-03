import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/study/review_log.dart';

void main() {
  ReviewCardState state(int interval, {double ease = 2.5, int lapses = 0}) =>
      ReviewCardState(
        status: SrsStatus.review,
        interval: interval,
        repetitions: 2,
        ease: ease,
        lapses: lapses,
        due: DateTime.utc(2026, 12, 1),
      );

  ReviewLogEntry entry(DateTime at, {SrsRating rating = SrsRating.good}) =>
      ReviewLogEntry(
        at: at,
        cardId: 'v-apple_targetToNative',
        wordId: 'v-apple',
        direction: CardDirection.targetToNative,
        language: 'ko',
        rating: rating,
        session: ReviewSessionKind.review,
        lastReviewed: at.subtract(const Duration(days: 7, hours: 12)),
        before: state(6),
        after: state(15),
        thinkMs: 2400,
        answerMs: 900,
      );

  test('exports one JSON object per line, oldest first, with the documented '
      'fields', () {
    final later = entry(DateTime.utc(2026, 12, 2, 9));
    final earlier = entry(
      DateTime.utc(2026, 12, 1, 9),
      rating: SrsRating.again,
    );

    final text = ReviewLog.toJsonl([later, earlier]);

    final lines = const LineSplitter().convert(text);
    expect(text, endsWith('\n'));
    expect(lines, hasLength(2));
    final first = jsonDecode(lines.first) as Map<String, dynamic>;
    expect(first.keys, [
      'at',
      'cardId',
      'wordId',
      'direction',
      'language',
      'rating',
      'session',
      'lastReviewed',
      'elapsedDays',
      'before',
      'after',
      'thinkMs',
      'answerMs',
    ]);
    expect(first['rating'], 'again');
    expect(first['elapsedDays'], 7.5);
    expect((first['before'] as Map).keys, [
      'status',
      'interval',
      'repetitions',
      'ease',
      'lapses',
      'due',
    ]);
    expect(jsonDecode(lines.last)['rating'], 'good');
  });

  test('an entry reads back from JSON as it was saved', () {
    final saved = entry(DateTime.utc(2026, 12, 2, 9));
    expect(
      ReviewLogEntry.fromJson(
        jsonDecode(jsonEncode(saved.toJson())) as Map<String, dynamic>,
      ).toJson(),
      saved.toJson(),
    );
  });

  test('writes ease without float noise', () {
    final noisy = ReviewCardState(
      status: SrsStatus.review,
      interval: 6,
      repetitions: 2,
      ease: 2.5 - 0.2 - 0.2,
      lapses: 2,
      due: DateTime.utc(2026, 12, 1),
    );
    expect(noisy.ease, isNot(2.1));
    expect(noisy.toJson()['ease'], 2.1);
  });

  test('rejects an entry it cannot read', () {
    final json = entry(DateTime.utc(2026, 12, 2, 9)).toJson()..remove('before');
    expect(() => ReviewLogEntry.fromJson(json), throwsFormatException);
  });

  group('isEnabled', () {
    test('records in every debug build', () {
      expect(ReviewLog.isEnabled(debug: true, buildFlag: false), isTrue);
      expect(ReviewLog.isEnabled(debug: true, buildFlag: true), isTrue);
    });

    test('records in profile and release builds only with the flag', () {
      expect(ReviewLog.isEnabled(debug: false, buildFlag: false), isFalse);
      expect(ReviewLog.isEnabled(debug: false, buildFlag: true), isTrue);
    });

    test('is off unless REVIEW_LOG is defined', () {
      // `flutter test` runs without --dart-define, like a public release.
      expect(ReviewLog.buildFlag, isFalse);
    });
  });
}
