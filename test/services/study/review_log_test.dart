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

  group('an imported entry (#426)', () {
    ReviewLogEntry imported() => ReviewLogEntry.fromImport(
      at: DateTime.utc(2026, 11, 1, 9),
      cardId: 'pleco-PACE-1_targetToNative',
      wordId: 'pleco-PACE-1',
      direction: CardDirection.targetToNative,
      language: 'zh-cn',
      rating: SrsRating.good,
      after: state(9, ease: 2.7, lapses: 1),
      imported: ImportedHistory(
        source: 'pleco',
        firstReviewed: DateTime.utc(2026, 10, 1, 8),
        grades: const [5, 3, 5, 5],
        interval: 9,
        ease: 2.7,
        lapses: 1,
      ),
    );

    test('is marked, with what Pleco kept and no before', () {
      final json = imported().toJson();
      expect(json.keys, [
        'at',
        'cardId',
        'wordId',
        'direction',
        'language',
        'rating',
        'session',
        'after',
        'imported',
      ]);
      expect(json['session'], 'imported');
      expect(json['imported'], {
        'source': 'pleco',
        'firstReviewed': '2026-10-01T08:00:00.000Z',
        'grades': [5, 3, 5, 5],
        'interval': 9,
        'ease': 2.7,
        'lapses': 1,
      });
      expect(imported().isImported, isTrue);
      expect(imported().elapsedDays, isNull);
      expect(entry(DateTime.utc(2026, 12, 2)).isImported, isFalse);
    });

    test('reads back from JSON as it was saved', () {
      final saved = imported();
      final read = ReviewLogEntry.fromJson(
        jsonDecode(jsonEncode(saved.toJson())) as Map<String, dynamic>,
      );
      expect(read.toJson(), saved.toJson());
      expect(read.before, isNull);
      expect(read.imported!.grades, [5, 3, 5, 5]);
    });

    test('is rejected without its history, or with a before', () {
      final json = imported().toJson();
      expect(
        () => ReviewLogEntry.fromJson({...json}..remove('imported')),
        throwsFormatException,
      );
      expect(
        () => ReviewLogEntry.fromJson({...json, 'before': state(6).toJson()}),
        throwsFormatException,
      );
      expect(
        () => ReviewLogEntry.fromJson({
          ...entry(DateTime.utc(2026, 12, 2)).toJson(),
          'imported': json['imported'],
        }),
        throwsFormatException,
      );
    });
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
