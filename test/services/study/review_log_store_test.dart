import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/services/study/review_log_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late File file;
  late SharedPreferences prefs;

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('lingua_srs_review_log_');
    file = File('${directory.path}/${ReviewLogStore.fileName}');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() => directory.deleteSync(recursive: true));

  ReviewCardState state(int interval) => ReviewCardState(
    status: SrsStatus.review,
    interval: interval,
    repetitions: 2,
    ease: 2.5,
    lapses: 0,
    due: DateTime.utc(2026, 12, 1),
  );

  ReviewLogEntry entry(int minute, {SrsRating rating = SrsRating.good}) =>
      ReviewLogEntry(
        at: DateTime.utc(2026, 12, 2, 9, minute),
        cardId: 'card-$minute',
        wordId: 'word-$minute',
        direction: CardDirection.targetToNative,
        language: 'ko',
        rating: rating,
        session: ReviewSessionKind.review,
        lastReviewed: DateTime.utc(2026, 11, 25, 9),
        before: state(6),
        after: state(15),
        thinkMs: 2400,
        answerMs: 900,
      );

  String line(ReviewLogEntry entry) => '${jsonEncode(entry.toJson())}\n';

  List<Map<String, dynamic>> jsonOf(List<ReviewLogEntry> entries) => [
    for (final entry in entries) entry.toJson(),
  ];

  test('a rating adds one line and leaves the rest of the file as it '
      'was', () async {
    final store = ReviewLogStore.inFile(prefs, file);
    final log = [entry(1), entry(2)];
    await store.write(log);
    final before = file.readAsStringSync();

    log.add(entry(3));
    await store.append(log.last, log);

    final after = file.readAsStringSync();
    expect(after, '$before${line(entry(3))}');
    expect(const LineSplitter().convert(after), hasLength(3));
    expect(prefs.containsKey(ReviewLogStore.prefsKey), isFalse);
    expect(jsonOf(await store.read()), jsonOf(log));
  });

  test('a first rating creates the file', () async {
    final store = ReviewLogStore.inFile(prefs, file);
    await store.append(entry(1), [entry(1)]);
    expect(file.readAsStringSync(), line(entry(1)));
  });

  test('undo and re-rating change only their entry', () async {
    final store = ReviewLogStore.inFile(prefs, file);
    final log = [entry(1), entry(2), entry(3)];
    for (var i = 0; i < log.length; i++) {
      await store.append(log[i], log.sublist(0, i + 1));
    }
    final lines = const LineSplitter().convert(file.readAsStringSync());

    // Re-rating the last review.
    log[2] = log[2].rerated(SrsRating.hard, state(9));
    await store.write(log);
    var now = const LineSplitter().convert(file.readAsStringSync());
    expect(now.sublist(0, 2), lines.sublist(0, 2));
    expect(now[2], isNot(lines[2]));
    expect(now[2], line(log[2]).trim());

    // Undoing it.
    log.removeAt(2);
    await store.write(log);
    now = const LineSplitter().convert(file.readAsStringSync());
    expect(now, lines.sublist(0, 2));
    expect(File('${file.path}.tmp').existsSync(), isFalse);
  });

  test('a log in the preference moves to the file once', () async {
    final old = [entry(1), entry(2)];
    await prefs.setString(ReviewLogStore.prefsKey, jsonEncode(jsonOf(old)));
    final store = ReviewLogStore.inFile(prefs, file);

    expect(jsonOf(await store.read()), jsonOf(old));
    expect(prefs.containsKey(ReviewLogStore.prefsKey), isFalse);
    expect(file.readAsStringSync(), old.map(line).join());

    // Read again, and with a rating added: nothing lost or doubled.
    expect(jsonOf(await store.read()), jsonOf(old));
    final log = [...old, entry(3)];
    await store.append(log.last, log);
    expect(jsonOf(await store.read()), jsonOf(log));
  });

  test('a rating before the log was read moves the preference '
      'first', () async {
    await prefs.setString(
      ReviewLogStore.prefsKey,
      jsonEncode(jsonOf([entry(1)])),
    );
    final store = ReviewLogStore.inFile(prefs, file);

    await store.append(entry(2), [entry(2)]);

    expect(file.readAsStringSync(), '${line(entry(1))}${line(entry(2))}');
    expect(prefs.containsKey(ReviewLogStore.prefsKey), isFalse);
  });

  test('a preference left beside the file is removed, not added '
      'again', () async {
    final store = ReviewLogStore.inFile(prefs, file);
    await store.write([entry(1)]);
    await prefs.setString(
      ReviewLogStore.prefsKey,
      jsonEncode(jsonOf([entry(1)])),
    );

    expect(jsonOf(await store.read()), jsonOf([entry(1)]));
    expect(prefs.containsKey(ReviewLogStore.prefsKey), isFalse);
  });

  test('a line cut short is dropped, and the next rating starts a line of '
      'its own', () async {
    file.writeAsStringSync('${line(entry(1))}{"at":"2026-12-02T09');
    final store = ReviewLogStore.inFile(prefs, file);

    expect(jsonOf(await store.read()), jsonOf([entry(1)]));
    await store.append(entry(2), [entry(1), entry(2)]);

    expect(file.readAsStringSync(), '${line(entry(1))}${line(entry(2))}');
  });

  test('the export is the file as it is', () async {
    final store = ReviewLogStore.inFile(prefs, file);
    // Recorded out of time order: the export keeps the file's order.
    final log = [entry(2), entry(1)];
    await store.write(log);

    expect(await store.readJsonl(), file.readAsStringSync());
    expect(await store.readJsonl(), log.map(line).join());
  });

  test('clear removes the file and the preference', () async {
    final store = ReviewLogStore.inFile(prefs, file);
    await store.write([entry(1)]);
    await prefs.setString(ReviewLogStore.prefsKey, '[]');

    await store.clear();

    expect(file.existsSync(), isFalse);
    expect(prefs.containsKey(ReviewLogStore.prefsKey), isFalse);
    expect(await store.read(), isEmpty);
    expect(await store.readJsonl(), isEmpty);
  });

  test('on the web the log stays in the preference', () async {
    final store = ReviewLogStore.inPreferences(prefs);
    final log = [entry(1), entry(2)];
    await store.append(log.first, log.sublist(0, 1));
    await store.append(log.last, log);

    expect(jsonDecode(prefs.getString(ReviewLogStore.prefsKey)!), jsonOf(log));
    expect(jsonOf(await store.read()), jsonOf(log));
    expect(await store.readJsonl(), log.map(line).join());
    expect(file.existsSync(), isFalse);
  });
}
