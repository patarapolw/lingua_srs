import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/study/review_log.dart';

void main() {
  ReviewCardState state(
    int interval, {
    double ease = 2.5,
    int lapses = 0,
    String? againHistory,
  }) => ReviewCardState(
    status: SrsStatus.review,
    interval: interval,
    repetitions: 2,
    ease: ease,
    lapses: lapses,
    due: DateTime.utc(2026, 12, 1),
    againHistory: againHistory,
  );

  ReviewLogEntry entry(
    DateTime at, {
    SrsRating rating = SrsRating.good,
    String? againHistory,
    ReviewHelp? help,
  }) => ReviewLogEntry(
    at: at,
    cardId: 'v-apple_targetToNative',
    wordId: 'v-apple',
    direction: CardDirection.targetToNative,
    language: 'ko',
    rating: rating,
    session: ReviewSessionKind.review,
    lastReviewed: at.subtract(const Duration(days: 7, hours: 12)),
    before: state(6, againHistory: againHistory),
    after: state(15),
    thinkMs: 2400,
    answerMs: 900,
    help: help,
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

  test('keeps the Again history and the help for comparing leech rules '
      '(#651), and entries without them still read', () {
    final saved = entry(
      DateTime.utc(2026, 12, 2, 9),
      againHistory: '0110',
      help: const ReviewHelp(hint: 5, notes: 12, examples: 2),
    ).rerated(SrsRating.again, state(0, againHistory: '01101'));
    final json = jsonDecode(jsonEncode(saved.toJson())) as Map<String, dynamic>;

    expect((json['before'] as Map)['againHistory'], '0110');
    expect((json['after'] as Map)['againHistory'], '01101');
    expect(json['help'], {'hint': 5, 'notes': 12, 'examples': 2});
    expect(ReviewLogEntry.fromJson(json).toJson(), saved.toJson());

    (json['before'] as Map).remove('againHistory');
    json.remove('help');
    final older = ReviewLogEntry.fromJson(json);
    expect(older.before!.againHistory, isNull);
    expect(older.help, isNull);
  });

  test('the help is the sizes of what the card shows, never the text', () {
    final word = VocabItem(targetWord: '사과', translation: 'apple', pos: '')
      ..sentenceIds = ['s1', 's2'];
    word.cardTargetToNative
      ..frontHint = ' fruit '
      ..backNotes = 'red';

    expect(ReviewHelp.of(word, word.cardTargetToNative).toJson(), {
      'hint': 5,
      'notes': 3,
      'examples': 2,
    });
    expect(ReviewHelp.of(word, word.cardNativeToTarget).toJson(), {
      'hint': 0,
      'notes': 0,
      'examples': 2,
    });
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

  group('a repeat in the session (#339)', () {
    ReviewLogEntry repeat() => ReviewLogEntry(
      at: DateTime.utc(2026, 12, 2, 9, 5),
      cardId: 'v-apple_targetToNative',
      wordId: 'v-apple',
      direction: CardDirection.targetToNative,
      language: 'ko',
      rating: SrsRating.good,
      session: ReviewSessionKind.review,
      lastReviewed: DateTime.utc(2026, 12, 2, 9),
      before: state(0),
      after: state(0),
      thinkMs: 1800,
      answerMs: 700,
      scheduled: false,
    );

    test('is marked as not scheduled, last in the export', () {
      final json = repeat().toJson();
      expect(json.keys.last, 'scheduled');
      expect(json['scheduled'], false);
      expect(json['session'], 'review');
      expect(json['elapsedDays'], closeTo(5 / Duration.minutesPerDay, 0.001));
      final line = jsonDecode(ReviewLog.toJsonl([repeat()]).trim());
      expect(line['scheduled'], false);
    });

    test('reads back from JSON as it was saved', () {
      final saved = repeat();
      final read = ReviewLogEntry.fromJson(
        jsonDecode(jsonEncode(saved.toJson())) as Map<String, dynamic>,
      );
      expect(read.scheduled, isFalse);
      expect(read.toJson(), saved.toJson());
    });

    test('keeps its mark when re-rated', () {
      final rerated = repeat().rerated(SrsRating.again, state(0));
      expect(rerated.rating, SrsRating.again);
      expect(rerated.scheduled, isFalse);
    });

    test('a scheduled entry has no field, and one saved before repeats '
        'were logged reads as scheduled', () {
      final saved = entry(DateTime.utc(2026, 12, 2, 9));
      expect(saved.scheduled, isTrue);
      expect(saved.toJson().containsKey('scheduled'), isFalse);
      // An entry as versions before #339's repeats wrote it.
      const older =
          '{"at":"2026-12-02T09:00:00.000Z","cardId":"v-apple_targetToNative",'
          '"wordId":"v-apple","direction":"targetToNative","language":"ko",'
          '"rating":"good","session":"review",'
          '"lastReviewed":"2026-11-24T21:00:00.000Z","elapsedDays":7.5,'
          '"before":{"status":"review","interval":6,"repetitions":2,'
          '"ease":2.5,"lapses":0,"due":"2026-12-01T00:00:00.000Z"},'
          '"after":{"status":"review","interval":15,"repetitions":3,'
          '"ease":2.5,"lapses":0,"due":"2026-12-17T00:00:00.000Z"},'
          '"thinkMs":2400,"answerMs":900}';
      final read = ReviewLogEntry.fromJson(
        jsonDecode(older) as Map<String, dynamic>,
      );
      expect(read.scheduled, isTrue);
      expect(read.after.interval, 15);
      expect(read.toJson().containsKey('scheduled'), isFalse);
    });

    test('is rejected with a mark that is not true or false', () {
      expect(
        () => ReviewLogEntry.fromJson({...repeat().toJson(), 'scheduled': 0}),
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
