import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/review_log_report.dart';

/// `tool/review_log_report.dart` reads an exported review log (#339): these
/// tests run it on a small made-up log.
void main() {
  var minute = 0;

  /// A scheduled entry as `ReviewLogEntry.toJson` writes it.
  Entry entry(
    String card,
    String rating, {
    String status = 'review',
    int interval = 6,
    int repetitions = 2,
    double ease = 2.5,
    int lapses = 0,
    int afterInterval = 15,
    bool scheduled = true,
    double? elapsedDays,
    int? thinkMs,
    String? againHistory,
  }) => {
    'at': DateTime.utc(
      2026,
      12,
      1,
    ).add(Duration(minutes: minute++)).toIso8601String(),
    'cardId': card,
    'wordId': 'w-$card',
    'direction': 'targetToNative',
    'language': 'ja',
    'rating': rating,
    'session': 'review',
    'elapsedDays': ?elapsedDays,
    'before': {
      'status': status,
      'interval': interval,
      'repetitions': repetitions,
      'ease': ease,
      'lapses': lapses,
      'againHistory': ?againHistory,
    },
    'after': {'interval': afterInterval, 'ease': ease},
    'thinkMs': ?thinkMs,
    if (!scheduled) 'scheduled': false,
  };

  Entry imported(String card) => {
    'at': '2026-11-01T00:00:00.000Z',
    'cardId': card,
    'session': 'imported',
    'rating': 'good',
    'after': {'interval': 4, 'ease': 2.5},
  };

  test('parses JSON Lines, skipping blank and broken lines', () {
    final log = parseLog([
      jsonEncode(entry('a', 'good')),
      '',
      '{not json',
      jsonEncode(entry('b', 'again')),
    ]);
    expect(log.map((e) => e['cardId']), ['a', 'b']);
  });

  test('tells learned reviews from new, relearning, repeats and imports', () {
    expect(isLearnedReview(entry('a', 'good')), isTrue);
    expect(isLearnedReview(entry('a', 'good', status: 'isNew')), isFalse);
    expect(
      isLearnedReview(entry('a', 'good', status: 'learning', interval: 0)),
      isFalse,
    );
    expect(isLearnedReview(entry('a', 'good', scheduled: false)), isFalse);
    expect(isRepeat(entry('a', 'good', scheduled: false)), isTrue);
    expect(isScheduled(imported('a')), isFalse);
  });

  test('groups recall by interval bucket', () {
    final table = RecallTable([
      entry('a', 'good', interval: 1),
      entry('b', 'again', interval: 1),
      entry('c', 'good', interval: 45),
    ], (e) => intervalBucket((e['before'] as Map)['interval'] as int));
    expect(table.rows['1d'], (2, 1));
    expect(table.recallOf('31-60d'), 1.0);
    expect(intervalBucket(0), '0');
    expect(intervalBucket(400), '>120d');
  });

  test('compares Hard with what Good would give, by ease', () {
    // Good from 10 days: 25 at ease 2.5, 13 at 1.3.
    final ratios = hardAgainstGood([
      entry('a', 'hard', interval: 10, repetitions: 3, afterInterval: 12),
      entry(
        'b',
        'hard',
        interval: 10,
        repetitions: 3,
        ease: 1.3,
        afterInterval: 12,
      ),
      // Too early in the card's life to compare: left out.
      entry('c', 'hard', interval: 1, repetitions: 1, afterInterval: 1),
    ]);
    expect(ratios['ease > 1.5'], [12 / 25]);
    expect(ratios['ease <= 1.5'], [12 / 13]);
  });

  test('recall after a lapse is read at the next learned review, past the '
      'relearning step', () {
    expect(
      recallAfterLapse([
        entry('a', 'again'),
        entry('a', 'again', status: 'learning', interval: 0),
        entry('a', 'good', status: 'learning', interval: 0),
        entry('a', 'good', interval: 1, repetitions: 1),
        entry('b', 'again'),
        entry('b', 'good', status: 'learning', interval: 0),
        entry('b', 'again', interval: 1, repetitions: 1),
      ]),
      (2, 1),
    );
  });

  test('replays the leech rule: every scheduled rating but a new card\'s '
      'first, its Agains until it is learned and the right answers of '
      'relearning, from the total for a card '
      'from before', () {
    final histories = replayAgainHistories([
      entry('new', 'again', status: 'isNew'),
      entry('new', 'again', status: 'learning', interval: 0),
      entry('new', 'good', status: 'learning', interval: 0),
      // Once learned, Again in relearning counts.
      entry('new', 'again', interval: 1, repetitions: 1),
      entry('new', 'again', status: 'learning', interval: 0, lapses: 1),
      // A repeat and an import never count.
      entry('new', 'again', scheduled: false),
      imported('new'),
      entry('old', 'good', lapses: 10),
      entry('few', 'again', lapses: 2),
      entry('hard', 'hard'),
    ]);
    expect(histories['new'], '11');
    expect(histories['old'], '11111113');
    expect(histories['few'], '10000001');
    expect(histories['hard'], '2');
    expect(againsIn(histories['old']!), 7);
    expect(historyFromTotal(0), '');
    expect(historyFromTotal(5), '11000000');
  });

  test('a history makes a leech as in the app (#651)', () {
    expect(isLeechHistory('111'), isTrue);
    expect(isLeechHistory('01110001'), isTrue);
    expect(isLeechHistory('01011000'), isTrue);
    expect(isLeechHistory('01110000'), isFalse);
    expect(isLeechHistory('01112333'), isTrue);
    expect(isLeechHistory('00000011'), isFalse);
    expect(isLeechHistory(''), isFalse);
  });

  test('the history an entry has corrects the replay, and a reset clears '
      'it (#651)', () {
    final histories = replayAgainHistories([
      // Reviewed before the log, then on another device between the two.
      entry('synced', 'good', againHistory: '1100'),
      entry('synced', 'again', againHistory: '110001'),
      entry('reset', 'again'),
      entry('reset', 'good', status: 'isNew'),
      entry('reset', 'good', interval: 1, repetitions: 1),
    ]);
    expect(histories['synced'], '1100011');
    expect(histories['reset'], '3');
  });

  test('names cards from the library, and the report uses the names', () {
    final words = wordsByCard([
      '{"version":1,"sembast":1}',
      jsonEncode({
        'key': 'l/1',
        'store': 'lesson_words',
        'value': {
          'targetWord': '寿司',
          'cardTargetToNative': {'id': 'sushi'},
          'cardNativeToTarget': {'id': 'sushi-back'},
        },
      }),
    ]);
    expect(words, {
      'sushi': '寿司 (word card)',
      'sushi-back': '寿司 (meaning card)',
    });

    final report = buildReport([
      for (var i = 0; i < 4; i++) ...[
        entry('sushi', 'again', thinkMs: 8000),
        entry('sushi', 'good', status: 'learning', interval: 0),
      ],
      entry('sushi', 'good', scheduled: false, elapsedDays: 0.01),
      imported('sushi'),
    ], words: words);
    expect(
      report,
      contains('8 scheduled ratings on 1 days, 1 repeats, 1 imported'),
    );
    expect(report, contains('Leeches by the replayed rule'));
    expect(report, contains('寿司 (word card): Again 4 of last 4'));
    expect(report, contains('Repeats within a session'));
    expect(report, isNot(contains('w-sushi')));
  });
}
