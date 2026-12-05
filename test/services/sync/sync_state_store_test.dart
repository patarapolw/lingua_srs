import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/sync/sync_change_tracker.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';
import 'package:lingua_srs/services/sync/sync_state_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lesson = SyncRecordKey('lesson', 'l1');
const _sentence = SyncRecordKey('sentence', 's1');
const _card = SyncRecordKey('card', 'c1');

/// A tracker with a pushed record, a pending one, a deletion and held parts.
SyncChangeTracker _tracker() {
  final tracker = SyncChangeTracker(deviceId: 'device')
    ..cursor = 42
    ..hasPulled = true;
  tracker.track({
    _lesson: {'title': 'A'},
    _sentence: {'text': 'B'},
    _card: {'reps': 1},
  }, now: 1000);
  tracker.markPushed(_lesson, 1000, parts: 3);
  tracker.markPushed(_sentence, 1000);
  tracker.track({
    _lesson: {'title': 'A'},
    _card: {'reps': 2},
  }, now: 2000);
  tracker.holdPart(const SyncRecordKey('lesson', 'split'), 1, [7, 8, 9]);
  return tracker;
}

void _expectSameAsTracker(SyncChangeTracker? loaded) {
  expect(loaded, isNotNull);
  final expected = _tracker();
  expect(loaded!.deviceId, 'device');
  expect(loaded.cursor, 42);
  expect(loaded.hasPulled, isTrue);
  expect(loaded.pending, unorderedEquals([_sentence, _card]));
  expect(loaded.records[_lesson]!.parts, 3);
  expect(loaded.records[_lesson]!.pending, isFalse);
  expect(loaded.records[_sentence]!.deleted, isTrue);
  expect(loaded.records[_sentence]!.hash, isEmpty);
  for (final key in [_lesson, _sentence, _card]) {
    expect(loaded.records[key]!.hash, expected.records[key]!.hash);
    expect(loaded.records[key]!.updatedAt, expected.records[key]!.updatedAt);
  }
  expect(loaded.heldParts(const SyncRecordKey('lesson', 'split')), {
    1: [7, 8, 9],
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late File file;

  setUp(() {
    directory = Directory.systemTemp.createTempSync(
      'lingua_srs_sync_state_store_test_',
    );
    file = File(
      '${directory.path}${Platform.pathSeparator}${SyncStateStore.fileName}',
    );
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  Future<SyncStateStore> store() async =>
      SyncStateStore.inFile(await SharedPreferences.getInstance(), file);

  test('saves to its file and loads back the same', () async {
    SharedPreferences.setMockInitialValues({});

    await (await store()).write(_tracker());

    expect(file.existsSync(), isTrue);
    expect(File('${file.path}.tmp').existsSync(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SyncStateStore.prefsKey), isNull);
    _expectSameAsTracker(await (await store()).read());
  });

  test('a later save replaces the file', () async {
    SharedPreferences.setMockInitialValues({});
    final tracker = _tracker();
    await (await store()).write(tracker);

    tracker.cursor = 50;
    tracker.reset();
    await (await store()).write(tracker);

    final loaded = (await (await store()).read())!;
    expect(loaded.cursor, 0);
    expect(loaded.records, isEmpty);
    expect(loaded.deviceId, 'device');
  });

  test('saves made at once land in order', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await Future.wait([
      for (var cursor = 1; cursor <= 5; cursor++)
        s.write(SyncChangeTracker(deviceId: 'device', cursor: cursor)),
    ]);

    expect((await s.read())!.cursor, 5);
  });

  test('moves a state in the preference to the file', () async {
    SharedPreferences.setMockInitialValues({
      SyncStateStore.prefsKey: jsonEncode(_tracker().toJson()),
    });

    _expectSameAsTracker(await (await store()).read());

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(SyncStateStore.prefsKey), isFalse);
    expect(file.existsSync(), isTrue);
    // Read again, it comes from the file.
    _expectSameAsTracker(await (await store()).read());
  });

  test('moves a version 1 state with full hashes, shortened', () async {
    final tracker = SyncChangeTracker(deviceId: 'device');
    final data = <String, dynamic>{'title': 'A'};
    tracker.track({_lesson: data}, now: 1000);
    final v1 = tracker.toJson()
      ..['version'] = 1
      ..['records'] = {
        _lesson.storageKey: {
          'hash': sha256.convert(utf8.encode(jsonEncode(data))).toString(),
          'updatedAt': 1000,
          'pending': true,
        },
      };
    SharedPreferences.setMockInitialValues({
      SyncStateStore.prefsKey: jsonEncode(v1),
    });

    final loaded = (await (await store()).read())!;

    expect(loaded.records[_lesson]!.hash, SyncSnapshot.hash(data));
    expect(loaded.track({_lesson: data}, now: 2000), isEmpty);
    expect((jsonDecode(file.readAsStringSync()) as Map)['version'], 2);
  });

  test('with neither file nor preference, there is no state', () async {
    SharedPreferences.setMockInitialValues({});

    expect(await (await store()).read(), isNull);
    expect(file.existsSync(), isFalse);
  });

  test('an unreadable file throws, so the caller starts again', () async {
    SharedPreferences.setMockInitialValues({});
    file.writeAsStringSync('{"version": 2, "devi');

    await expectLater((await store()).read(), throwsA(anything));

    // Saving again replaces it.
    await (await store()).write(_tracker());
    _expectSameAsTracker(await (await store()).read());
  });

  test('an unreadable preference throws and is removed', () async {
    SharedPreferences.setMockInitialValues({
      SyncStateStore.prefsKey: 'not json',
    });

    await expectLater((await store()).read(), throwsFormatException);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(SyncStateStore.prefsKey), isFalse);
    expect(await (await store()).read(), isNull);
  });

  test('a preference left beside the file is removed', () async {
    SharedPreferences.setMockInitialValues({
      SyncStateStore.prefsKey: jsonEncode(
        SyncChangeTracker(deviceId: 'left-over').toJson(),
      ),
    });
    await (await store()).write(_tracker());

    _expectSameAsTracker(await (await store()).read());

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(SyncStateStore.prefsKey), isFalse);
  });

  test('on the web, it is kept in the preference', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final web = SyncStateStore.inPreferences(prefs);

    await web.write(_tracker());

    expect(prefs.getString(SyncStateStore.prefsKey), isNotNull);
    expect(file.existsSync(), isFalse);
    _expectSameAsTracker(await web.read());
  });
}
