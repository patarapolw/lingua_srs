/// Reports on an exported review log (`lingua_srs_review_log.jsonl`, see
/// docs/features/backup.md, *Review log*), to measure the scheduler before
/// deciding between a modified SM-2 and FSRS (#339): retention by interval,
/// language, direction and ease, what Hard does against Good, recall after a
/// lapse, the ease floor, the daily load, the repeats within a session, and
/// the cards the leech rule lists.
///
/// Run from the repository root, with plain Dart:
/// `dart tool/review_log_report.dart <review_log.jsonl> [library.db]`. The
/// optional library (the app's `library/library.db`) only puts words in
/// place of word ids in the leech list. The report prints counts and shares,
/// and on the leech list each card's word (with the library) or word id, with
/// its recent Agains; never the log, meanings or sentences. Exports and
/// libraries are personal study data: keep them outside the checkout, so they
/// can't be committed.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// One parsed entry of the log: the JSON object `ReviewLogEntry.toJson`
/// writes.
typedef Entry = Map<String, dynamic>;

/// The lowest ease, as `SrsCard.minEaseFactor`.
const easeFloor = 1.3;

/// The leech rule, as `SrsCard.recentWindow`, `SrsCard.leechAgains`,
/// `SrsCard.leechRecovery` and the total that made a leech before (#565). Kept
/// in step by hand: this script runs without Flutter, so it can't import the
/// app.
const recentWindow = 8;
const leechAgains = 3;
const leechRecovery = 4;
const oldLeechLapses = 8;

/// The entries of a JSON Lines export, skipping blank and unreadable lines.
List<Entry> parseLog(Iterable<String> lines) => [
  for (final line in lines)
    if (line.trim().isNotEmpty)
      if (_tryDecode(line) case final Entry entry) entry,
];

Object? _tryDecode(String line) {
  try {
    return jsonDecode(line);
  } on FormatException {
    return null;
  }
}

/// Pleco's reviews brought in by an import: one entry per card, no before.
bool isImported(Entry e) => e['session'] == 'imported';

/// A repeat of a card in its session, which changed no schedule (#574).
bool isRepeat(Entry e) => e['scheduled'] == false;

/// A rating that changed the schedule in the app.
bool isScheduled(Entry e) => !isImported(e) && !isRepeat(e);

Map<String, dynamic> _before(Entry e) =>
    (e['before'] as Map).cast<String, dynamic>();

/// Of a scheduled entry: the card was new before it.
bool wasNew(Entry e) => _before(e)['status'] == 'isNew';

/// Of a scheduled entry: the card was in the 1 h relearning step after Again.
bool wasRelearning(Entry e) =>
    _before(e)['status'] == 'learning' && _before(e)['interval'] == 0;

/// A scheduled review of a learned card: neither new nor relearning. Only
/// these can lapse, so retention is measured on them.
bool isLearnedReview(Entry e) =>
    isScheduled(e) && !wasNew(e) && !wasRelearning(e);

/// Recalled: any rating but Again.
bool recalled(Entry e) => e['rating'] != 'again';

/// The interval buckets the report groups by, in days, with their labels.
const _buckets = <(int, String)>[
  (0, '0'),
  (1, '1d'),
  (3, '2-3d'),
  (7, '4-7d'),
  (14, '8-14d'),
  (30, '15-30d'),
  (60, '31-60d'),
  (120, '61-120d'),
  (1 << 30, '>120d'),
];

String intervalBucket(int days) => _buckets.firstWhere((b) => days <= b.$1).$2;

/// Reviews and recall share for each key [keyOf] gives, in the order the
/// keys first appear unless [order] is given.
class RecallTable {
  RecallTable(Iterable<Entry> entries, String Function(Entry) keyOf) {
    for (final e in entries) {
      final row = rows.putIfAbsent(keyOf(e), () => (0, 0));
      rows[keyOf(e)] = (row.$1 + 1, row.$2 + (recalled(e) ? 1 : 0));
    }
  }

  /// Per key: (reviews, recalled).
  final rows = <String, (int, int)>{};

  double recallOf(String key) => rows[key]!.$2 / rows[key]!.$1;

  String format(String title, {List<String>? order}) {
    final keys = order?.where(rows.containsKey) ?? (rows.keys.toList()..sort());
    return [
      title,
      for (final key in keys)
        '  ${key.padLeft(24)}  n=${rows[key]!.$1.toString().padLeft(5)}  '
            'recall ${_percent(recallOf(key))}',
    ].join('\n');
  }
}

String _percent(double share) => '${(share * 100).toStringAsFixed(1)}%';

/// The days Good would have given [before], as `SrsService.goodInterval`.
int goodIntervalOf(Map<String, dynamic> before) {
  final repetitions = (before['repetitions'] as int) + 1;
  if (repetitions == 1) return 1;
  if (repetitions == 2) return 6;
  final interval = before['interval'] as int;
  final grown = (interval * (before['ease'] as num)).round();
  return max(interval + 1, grown);
}

/// For Hard on learned cards with two repetitions or more, the ratio of its
/// hidden interval to the one Good would have given, split at ease 1.5. Hard
/// keeps the interval, so at the floor, where Good is `interval × 1.3`, the
/// ratio nears 0.77. Until the end of December 2026 Hard was `interval × 1.2`,
/// so in older entries it nears 0.92 there (#339).
/// Per group: the ratios.
Map<String, List<double>> hardAgainstGood(Iterable<Entry> entries) {
  final groups = <String, List<double>>{};
  for (final e in entries) {
    if (!isLearnedReview(e) || e['rating'] != 'hard') continue;
    final before = _before(e);
    if ((before['repetitions'] as int) < 2) continue;
    final hard = (e['after'] as Map)['interval'] as int;
    final key = (before['ease'] as num) <= 1.5 ? 'ease <= 1.5' : 'ease > 1.5';
    (groups[key] ??= []).add(hard / goodIntervalOf(before));
  }
  return groups;
}

/// Recall at each card's first learned review after a lapse.
(int, int) recallAfterLapse(Iterable<Entry> entries) {
  final lapsed = <String>{};
  var reviews = 0, right = 0;
  for (final e in entries.where(isScheduled)) {
    final card = e['cardId'] as String;
    if (isLearnedReview(e) && lapsed.remove(card)) {
      reviews++;
      if (recalled(e)) right++;
    }
    if (isLearnedReview(e) && !recalled(e)) lapsed.add(card);
  }
  return (reviews, right);
}

/// Each card's recent-Again history replayed from the log, oldest first, as
/// `SrsCard.againHistory` would hold it (#565): every scheduled rating but a
/// new card's first, its Agains until it is learned, and the relearning
/// step's Hard, Good and Easy (#651),
/// starting, for a card with lapses before its first entry, from its total
/// as the app does.
///
/// An entry that has the card's own history (#651) corrects the replay when
/// the two differ: the card was also reviewed before the log, or on another
/// device. A card that is new again was reset, which clears its history.
Map<String, String> replayAgainHistories(Iterable<Entry> entries) {
  final histories = <String, String>{};
  for (final e in entries.where(isScheduled)) {
    final card = e['cardId'] as String;
    final fromTotal = historyFromTotal(_before(e)['lapses'] as int);
    final replayed = wasNew(e) ? fromTotal : histories[card] ?? fromTotal;
    final logged = _before(e)['againHistory'] as String?;
    // The replay can go further back than the app keeps, once recentWindow
    // here is raised to try a longer one.
    final history = logged == null || replayed.endsWith(logged)
        ? replayed
        : logged;
    // Not learned yet: relearning without a lapse, as
    // `SrsService.isUnlearned`.
    final unlearned = wasRelearning(e) && _before(e)['lapses'] == 0;
    if (wasNew(e) || (recalled(e) ? wasRelearning(e) : unlearned)) {
      histories[card] = history;
      continue;
    }
    final rating = ['again', 'hard', 'good', 'easy'].indexOf(e['rating']) + 1;
    final next = '$history$rating';
    histories[card] = next.length > recentWindow
        ? next.substring(next.length - recentWindow)
        : next;
  }
  return histories;
}

/// `SrsCard`'s history for a card that has none, from its total lapses.
String historyFromTotal(int lapses) {
  if (lapses <= 0) return '';
  final kept = min(
    lapses,
    lapses >= oldLeechLapses ? recentWindow : leechAgains - 1,
  );
  return '1' * kept + '0' * (recentWindow - kept);
}

int againsIn(String history) => '1'.allMatches(history).length;

/// Whether [history] makes a card a leech, as `SrsCard.isLeech`.
bool isLeechHistory(String history) =>
    againsIn(history) >= leechAgains &&
    history.split('1').last.replaceAll('2', '').length < leechRecovery;

/// Card id → (word, direction) from the app's library database, when one
/// is given. Its lines are JSON records; lesson words name their cards.
Map<String, String> wordsByCard(Iterable<String> libraryLines) {
  final words = <String, String>{};
  for (final line in libraryLines) {
    final record = _tryDecode(line);
    if (record is! Map || record['store'] != 'lesson_words') continue;
    final value = record['value'];
    if (value is! Map) continue;
    for (final (key, side) in [
      ('cardTargetToNative', 'word card'),
      ('cardNativeToTarget', 'meaning card'),
    ]) {
      final card = value[key];
      if (card is Map && card['id'] is String) {
        words[card['id'] as String] = '${value['targetWord']} ($side)';
      }
    }
  }
  return words;
}

double _median(List<num> values) {
  if (values.isEmpty) return double.nan;
  final sorted = [...values]..sort();
  return sorted[sorted.length ~/ 2].toDouble();
}

/// The whole report, as printed.
String buildReport(List<Entry> log, {Map<String, String> words = const {}}) {
  final scheduled = log.where(isScheduled).toList();
  final learned = scheduled.where(isLearnedReview).toList();
  final repeats = log.where(isRepeat).toList();
  final out = StringBuffer();
  void section(String text) => out
    ..writeln(text)
    ..writeln();

  final days = {
    for (final e in scheduled) (e['at'] as String).substring(0, 10),
  };
  final ratings = <String, int>{};
  for (final e in scheduled) {
    ratings.update(e['rating'] as String, (n) => n + 1, ifAbsent: () => 1);
  }
  section(
    [
      'Review log: ${scheduled.length} scheduled ratings on ${days.length} '
          'days, ${repeats.length} repeats, '
          '${log.where(isImported).length} imported',
      '  cards ${{for (final e in scheduled) e['cardId']}.length}; '
          'learned reviews ${learned.length}',
      '  ratings ${[
        for (final r in ['again', 'hard', 'good', 'easy']) '$r ${_percent((ratings[r] ?? 0) / max(1, scheduled.length))}',
      ].join(', ')}',
    ].join('\n'),
  );

  section(
    RecallTable(
      learned,
      (e) => intervalBucket(_before(e)['interval'] as int),
    ).format(
      'Recall on learned cards, by scheduled interval',
      order: [for (final b in _buckets) b.$2],
    ),
  );
  section(
    RecallTable(
      learned,
      (e) => '${e['language']} ${e['direction']}',
    ).format('By language and direction'),
  );
  section(
    RecallTable(
      learned,
      (e) => ((_before(e)['ease'] as num) * 10)
          .floor()
          .toString()
          .replaceAllMapped(RegExp(r'(\d)$'), (m) => '.${m[1]}'),
    ).format('By ease'),
  );
  section(
    RecallTable(learned, (e) {
      final interval = _before(e)['interval'] as int;
      final elapsed = e['elapsedDays'] as num?;
      if (interval <= 0 || elapsed == null) return 'n/a';
      final ratio = elapsed / interval;
      return ratio < 0.9
          ? '< 0.9'
          : ratio < 1.5
          ? '0.9-1.5'
          : ratio < 3
          ? '1.5-3'
          : '>= 3';
    }).format(
      'By elapsed / scheduled days',
      order: ['< 0.9', '0.9-1.5', '1.5-3', '>= 3', 'n/a'],
    ),
  );
  section(
    RecallTable(learned, (e) {
      final lapses = _before(e)['lapses'] as int;
      return lapses >= 8 ? '8+' : '$lapses';
    }).format(
      'By total lapses before the review',
      order: [for (var i = 0; i < 8; i++) '$i', '8+'],
    ),
  );

  final hard = hardAgainstGood(log);
  final (afterLapse, rightAfterLapse) = recallAfterLapse(log);
  section(
    [
      'Hard and Good',
      for (final r in ['again', 'hard', 'good', 'easy'])
        '  median time to the answer, $r: '
            '${_median([for (final e in scheduled)
              if (e['rating'] == r && e['thinkMs'] is int) e['thinkMs'] as int]).toStringAsFixed(0)} ms',
      for (final MapEntry(:key, :value) in hard.entries)
        '  Hard at $key: ${value.length} ratings, its interval a median '
            '${_median(value).toStringAsFixed(2)} of what Good would give',
      '  recall at the first learned review after a lapse: '
          '${afterLapse == 0 ? 'n/a' : _percent(rightAfterLapse / afterLapse)} '
          '(n=$afterLapse)',
    ].join('\n'),
  );

  final lastEase = <String, num>{};
  for (final e in log.where((e) => !isImported(e))) {
    lastEase[e['cardId'] as String] = (e['after'] as Map)['ease'] as num;
  }
  final atFloor = lastEase.values.where((ease) => ease <= easeFloor).length;
  final perDay = <String, int>{};
  for (final e in scheduled) {
    perDay.update(
      (e['at'] as String).substring(0, 10),
      (n) => n + 1,
      ifAbsent: () => 1,
    );
  }
  final loads = perDay.values.toList()..sort();
  section(
    [
      'Ease and load',
      '  cards at the ease floor ($easeFloor) after their last rating: '
          '$atFloor of ${lastEase.length}',
      if (loads.isNotEmpty)
        '  scheduled ratings per day (UTC): min ${loads.first}, median '
            '${_median(loads).toStringAsFixed(0)}, max ${loads.last}',
    ].join('\n'),
  );

  if (repeats.isNotEmpty) {
    final minutes = [
      for (final e in repeats)
        if (e['elapsedDays'] case final num days) days * 24 * 60,
    ];
    section(
      [
        'Repeats within a session',
        '  ${repeats.length} repeats, recall '
            '${_percent(repeats.where(recalled).length / repeats.length)}, '
            'median ${_median(minutes).toStringAsFixed(0)} min after the '
            'previous rating',
      ].join('\n'),
    );
  }

  final histories = replayAgainHistories(log);
  final leeches =
      histories.entries.where((e) => isLeechHistory(e.value)).toList()
        ..sort((a, b) => againsIn(b.value).compareTo(againsIn(a.value)));
  section(
    [
      'Leeches by the replayed rule (Again in $leechAgains of the last '
          '$recentWindow, not right $leechRecovery times since; '
          'from the log, without Pleco grades): '
          '${leeches.length}',
      for (final e in leeches)
        '  ${words[e.key] ?? e.key}: Again ${againsIn(e.value)} of last '
            '${e.value.length} (${e.value})',
    ].join('\n'),
  );
  return out.toString().trimRight();
}

void main(List<String> args) {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Usage: dart tool/review_log_report.dart <review_log.jsonl> '
      '[library.db]',
    );
    exit(64);
  }
  final log = parseLog(File(args[0]).readAsLinesSync());
  final words = args.length == 2
      ? wordsByCard(File(args[1]).readAsLinesSync())
      : const <String, String>{};
  stdout.writeln(buildReport(log, words: words));
}
