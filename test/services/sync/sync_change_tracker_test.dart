import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/sync/sync_change_tracker.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';

const _lesson = SyncRecordKey('lesson', 'l1');
const _sentence = SyncRecordKey('sentence', 's1');
const _vocab = SyncRecordKey('vocab', 'v1');
const _card = SyncRecordKey('card', 'c1');

/// The hash version 1 of the sync state kept: the full SHA-256 of the data,
/// as hexadecimal. The data in these tests has its keys in order already, as
/// SyncSnapshot.hash puts them.
String _fullHash(Map<String, dynamic> data) =>
    sha256.convert(utf8.encode(jsonEncode(data))).toString();

/// [tracker] as version 1 saved it: full hashes of [snapshot], and the long
/// field names.
Map<String, dynamic> _asVersion1(
  SyncChangeTracker tracker,
  Map<SyncRecordKey, Map<String, dynamic>> snapshot,
) {
  final json = jsonDecode(jsonEncode(tracker.toJson())) as Map<String, dynamic>;
  final records = json['records'] as Map<String, dynamic>;
  for (final entry in records.entries.toList()) {
    final state = Map<String, dynamic>.from(entry.value as Map);
    final data = snapshot[SyncRecordKey.parse(entry.key)];
    final hash = state.remove('h') as String;
    records[entry.key] = {
      'hash': hash.isEmpty || data == null ? hash : _fullHash(data),
      'updatedAt': state.remove('t'),
      ...state,
    };
  }
  return {...json, 'version': 1};
}

void main() {
  group('SyncChangeTracker.trackInSlices (#371)', () {
    Map<SyncRecordKey, Map<String, dynamic>> snapshot(int count) => {
      for (var i = 0; i < count; i++)
        SyncRecordKey('sentence', 's$i'): {'text': 'S$i'},
    };

    test('notes the same changes as track', () async {
      final before = snapshot(50);
      final after = {
        ...snapshot(40),
        const SyncRecordKey('sentence', 's0'): {'text': 'edited'},
        _lesson: {'title': 'A'},
      };
      final sync = SyncChangeTracker(deviceId: 'device')
        ..track(before, now: 1000);
      final sliced = SyncChangeTracker.fromJson(
        jsonDecode(jsonEncode(sync.toJson())) as Map<String, dynamic>,
      );
      for (final tracker in [sync, sliced]) {
        for (final key in tracker.pending) {
          tracker.markPushed(key, tracker.records[key]!.updatedAt);
        }
      }

      final expected = sync.track(after, now: 2000);
      final changed = await sliced.trackInSlices(
        after,
        now: 2000,
        slice: Duration.zero,
      );

      expect(changed, expected);
      expect(changed, hasLength(12));
      expect(jsonEncode(sliced.toJson()), jsonEncode(sync.toJson()));
    });

    test('lets the event loop run between slices', () async {
      final tracker = SyncChangeTracker(deviceId: 'device');
      var ran = false;
      Timer.run(() => ran = true);

      await tracker.trackInSlices(
        snapshot(20),
        now: 1000,
        slice: Duration.zero,
      );

      expect(ran, true);
    });

    test('does not wait while within one slice', () async {
      final tracker = SyncChangeTracker(deviceId: 'device');
      var ran = false;
      Timer.run(() => ran = true);

      final changed = tracker.trackInSlices(
        snapshot(20),
        now: 1000,
        slice: const Duration(hours: 1),
      );
      // Only microtasks have run: the whole track was one slice.
      await Future<void>.microtask(() {});
      await changed;

      expect(ran, false);
      expect(await changed, hasLength(20));
    });
  });

  group('SyncChangeTracker.track', () {
    test('sees every record as new the first time', () {
      final tracker = SyncChangeTracker(deviceId: 'device');

      final changed = tracker.track({
        _lesson: {'title': 'A'},
        _sentence: {'text': 'B'},
      }, now: 1000);

      expect(changed, unorderedEquals([_lesson, _sentence]));
      expect(tracker.pending, unorderedEquals([_lesson, _sentence]));
      expect(tracker.records[_lesson]!.updatedAt, 1000);
    });

    test('ignores records that did not change', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A', 'unit': 'U'},
      }, now: 1000);

      final changed = tracker.track({
        _lesson: {'unit': 'U', 'title': 'A'},
      }, now: 2000);

      expect(changed, isEmpty);
      expect(tracker.records[_lesson]!.updatedAt, 1000);
    });

    test('stamps a changed record with the time it was noticed', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 1000);
      tracker.markPushed(_lesson, 1000);

      final changed = tracker.track({
        _lesson: {'title': 'B'},
      }, now: 2000);

      expect(changed, [_lesson]);
      expect(tracker.records[_lesson]!.updatedAt, 2000);
      expect(tracker.pending, [_lesson]);
    });

    test('keeps a removed record as deleted, so the deletion syncs', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A'},
        _sentence: {'text': 'B'},
      }, now: 1000);
      tracker.markPushed(_sentence, 1000);

      final changed = tracker.track({
        _lesson: {'title': 'A'},
      }, now: 2000);

      final state = tracker.records[_sentence]!;
      expect(changed, [_sentence]);
      expect(state.deleted, isTrue);
      expect(state.pending, isTrue);
      expect(state.updatedAt, 2000);
      expect(
        tracker.track({
          _lesson: {'title': 'A'},
        }, now: 3000),
        isEmpty,
      );
    });

    test('brings a deleted record back when it reappears', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _sentence: {'text': 'B'},
      }, now: 1000);
      tracker.markPushed(_sentence, 1000);
      tracker.track({}, now: 2000);

      final changed = tracker.track({
        _sentence: {'text': 'B'},
      }, now: 3000);

      expect(changed, [_sentence]);
      expect(tracker.records[_sentence]!.deleted, isFalse);
      expect(tracker.records[_sentence]!.updatedAt, 3000);
    });

    test('forgets a removed record the server never had', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _sentence: {'text': 'B'},
      }, now: 1000);
      expect(tracker.records[_sentence]!.localOnly, isTrue);

      final changed = tracker.track({}, now: 2000);

      expect(changed, isEmpty);
      expect(tracker.records.containsKey(_sentence), isFalse);
      expect(tracker.pending, isEmpty);
    });

    test('a record stays local-only through edits until it is sent', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _sentence: {'text': 'B'},
      }, now: 1000);
      tracker.track({
        _sentence: {'text': 'C'},
      }, now: 2000);
      expect(tracker.records[_sentence]!.localOnly, isTrue);

      tracker.markOnServer(_sentence);
      tracker.track({
        _sentence: {'text': 'D'},
      }, now: 3000);
      expect(tracker.records[_sentence]!.localOnly, isFalse);

      tracker.track({}, now: 4000);
      expect(tracker.records[_sentence]!.deleted, isTrue);
      expect(tracker.records[_sentence]!.pending, isTrue);
    });

    test('a pulled or pushed record is not local-only', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 1000);
      tracker.markPushed(_lesson, 1000);
      tracker.acceptRemote(_sentence, hash: 'h', updatedAt: 1000);

      expect(tracker.records[_lesson]!.localOnly, isFalse);
      expect(tracker.records[_sentence]!.localOnly, isFalse);
    });

    test('never deletes vocab and card records', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _vocab: {'notes': ''},
        _card: {'interval': 1},
      }, now: 1000);

      final changed = tracker.track({}, now: 2000);

      expect(changed, isEmpty);
      expect(tracker.records[_vocab]!.deleted, isFalse);
      expect(tracker.records[_card]!.deleted, isFalse);
    });

    test('keeps a change newer than the last one when the clock goes back', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 5000);

      tracker.track({
        _lesson: {'title': 'B'},
      }, now: 1000);

      expect(tracker.records[_lesson]!.updatedAt, 5001);
    });
  });

  group('SyncChangeTracker.revision (#371)', () {
    test('starts at 0, made or read', () {
      final tracker = SyncChangeTracker()
        ..track({
          _lesson: {'title': 'A'},
        }, now: 1);
      expect(SyncChangeTracker().revision, 0);
      expect(SyncChangeTracker.fromJson(tracker.toJson()).revision, 0);
    });

    test('goes up with a change, not with the same snapshot again', () {
      final tracker = SyncChangeTracker();
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 1);
      final afterTrack = tracker.revision;
      expect(afterTrack, greaterThan(0));

      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 2);
      expect(tracker.revision, afterTrack);

      tracker.track({
        _lesson: {'title': 'B'},
      }, now: 3);
      expect(tracker.revision, greaterThan(afterTrack));
    });

    test('goes up with pushes, pulls and the cursor, not with no-ops', () {
      final tracker = SyncChangeTracker()
        ..track({
          _lesson: {'title': 'A'},
        }, now: 1);
      var revision = tracker.revision;
      void expectChange(void Function() change, {required bool changes}) {
        change();
        expect(tracker.revision, changes ? greaterThan(revision) : revision);
        revision = tracker.revision;
      }

      // Pushed at another time: not this version, so nothing changes.
      expectChange(() => tracker.markPushed(_lesson, 99), changes: false);
      expectChange(() => tracker.markPushed(_lesson, 1), changes: true);
      expectChange(() => tracker.markOnServer(_lesson), changes: false);
      expectChange(() => tracker.cursor = 5, changes: true);
      expectChange(() => tracker.cursor = 5, changes: false);
      expectChange(() => tracker.hasPulled = true, changes: true);
      expectChange(() => tracker.hasPulled = true, changes: false);
      expectChange(
        () => tracker.acceptRemote(_vocab, hash: 'h', updatedAt: 2),
        changes: true,
      );
      expectChange(() => tracker.releaseParts(_card), changes: false);
      expectChange(() => tracker.holdPart(_card, 1, [1]), changes: true);
      expectChange(() => tracker.releaseParts(_card), changes: true);
      expectChange(tracker.reset, changes: true);
    });
  });

  group('SyncChangeTracker pushing', () {
    test('lists pending records oldest change first', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _sentence: {'text': 'B'},
      }, now: 2000);
      tracker.track({
        _sentence: {'text': 'B'},
        _lesson: {'title': 'A'},
      }, now: 3000);

      expect(tracker.pending, [_sentence, _lesson]);
    });

    test('markPushed clears only the version that was pushed', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 1000);
      tracker.track({
        _lesson: {'title': 'B'},
      }, now: 2000);

      tracker.markPushed(_lesson, 1000);
      expect(tracker.pending, [_lesson]);

      tracker.markPushed(_lesson, 2000);
      expect(tracker.pending, isEmpty);
    });
  });

  group('SyncChangeTracker storage', () {
    test('round-trips through JSON', () {
      final tracker = SyncChangeTracker(deviceId: 'device')..cursor = 42;
      tracker.track({
        _lesson: {'title': 'A'},
        const SyncRecordKey('discussion', 'lesson:a/b'): {'messages': []},
      }, now: 1000);
      tracker.markPushed(_lesson, 1000);
      tracker.track({
        const SyncRecordKey('discussion', 'lesson:a/b'): {'messages': []},
      }, now: 2000);

      final restored = SyncChangeTracker.fromJson(tracker.toJson());

      expect(restored.deviceId, 'device');
      expect(restored.cursor, 42);
      expect(restored.pending, tracker.pending);
      expect(restored.records[_lesson]!.deleted, isTrue);
      expect(restored.records[_lesson]!.localOnly, isFalse);
      expect(
        restored
            .records[const SyncRecordKey('discussion', 'lesson:a/b')]!
            .localOnly,
        isTrue,
      );
      expect(
        restored.track({
          const SyncRecordKey('discussion', 'lesson:a/b'): {'messages': []},
        }, now: 3000),
        isEmpty,
      );
    });

    test('rejects state from another version or with missing fields', () {
      final json = SyncChangeTracker(deviceId: 'device').toJson();

      for (final bad in [
        {...json, 'version': 3},
        {...json, 'deviceId': ''},
        {...json, 'cursor': '0'},
        {...json, 'records': []},
      ]) {
        expect(
          () => SyncChangeTracker.fromJson(bad),
          throwsFormatException,
          reason: '$bad',
        );
      }
    });

    test('makes a random device id', () {
      expect(SyncChangeTracker().deviceId, isNot(SyncChangeTracker().deviceId));
    });

    test('reset forgets records and the cursor but keeps the device id', () {
      final tracker = SyncChangeTracker(deviceId: 'device')..cursor = 9;
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 1000);

      tracker.reset();

      expect(tracker.deviceId, 'device');
      expect(tracker.cursor, 0);
      expect(tracker.records, isEmpty);
    });
  });

  group('SyncChangeTracker and the server', () {
    test('a pulled version is not pending and not seen as a change', () {
      final tracker = SyncChangeTracker(deviceId: 'device');

      tracker.acceptRemote(
        _lesson,
        hash: SyncSnapshot.hash({'title': 'A'}),
        updatedAt: 500,
        parts: 3,
      );

      expect(tracker.pending, isEmpty);
      expect(tracker.records[_lesson]!.parts, 3);
      expect(
        tracker.track({
          _lesson: {'title': 'A'},
        }, now: 1000),
        isEmpty,
      );
    });

    test('a local change keeps the part count and the block', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track({
        _lesson: {'title': 'A'},
      }, now: 1000);
      tracker.markPushed(_lesson, 1000, parts: 4);
      tracker.block(_lesson, 2000);

      tracker.track({
        _lesson: {'title': 'B'},
      }, now: 3000);

      final state = tracker.records[_lesson]!;
      expect(state.parts, 4);
      expect(state.blocked, isTrue);
    });

    test('recordLocal makes a version to push at the given time', () {
      final tracker = SyncChangeTracker(deviceId: 'device');

      tracker.recordLocal(_lesson, hash: 'h', updatedAt: 777);

      expect(tracker.pending, [_lesson]);
      expect(tracker.records[_lesson]!.updatedAt, 777);
    });

    test('held parts and blocks survive saving', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.holdPart(_lesson, 2, [1, 2, 3]);
      tracker.block(_sentence, 10);

      final restored = SyncChangeTracker.fromJson(
        jsonDecode(jsonEncode(tracker.toJson())) as Map<String, dynamic>,
      );

      expect(restored.heldParts(_lesson), {
        2: [1, 2, 3],
      });
      expect(restored.records[_sentence]!.blocked, isTrue);
      restored.releaseParts(_lesson);
      expect(restored.heldParts(_lesson), isEmpty);
    });
  });

  group('SyncChangeTracker before the first pull', () {
    int stampNew(SyncRecordKey key, Map<String, dynamic> data) =>
        data['changedAt'] as int? ?? 0;

    test('stamps new records with when they really changed', () {
      final tracker = SyncChangeTracker(deviceId: 'device');

      tracker.track(
        {
          _lesson: {'title': 'A'},
          _card: {'changedAt': 700},
        },
        now: 5000,
        stampNew: stampNew,
      );

      expect(tracker.records[_lesson]!.updatedAt, 0);
      expect(tracker.records[_card]!.updatedAt, 700);
      expect(tracker.pending, unorderedEquals([_lesson, _card]));
    });

    test('stamps later edits, and anything after the first pull, with now', () {
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track(
        {
          _lesson: {'title': 'A'},
        },
        now: 5000,
        stampNew: stampNew,
      );

      tracker.track(
        {
          _lesson: {'title': 'B'},
        },
        now: 6000,
        stampNew: stampNew,
      );
      expect(tracker.records[_lesson]!.updatedAt, 6000);

      tracker.hasPulled = true;
      tracker.track(
        {
          _lesson: {'title': 'B'},
          _sentence: {'text': 'new'},
        },
        now: 7000,
        stampNew: stampNew,
      );
      expect(tracker.records[_sentence]!.updatedAt, 7000);
    });

    test('is remembered, and forgotten by reset', () {
      final tracker = SyncChangeTracker(deviceId: 'device')..hasPulled = true;

      final restored = SyncChangeTracker.fromJson(
        jsonDecode(jsonEncode(tracker.toJson())) as Map<String, dynamic>,
      );
      expect(restored.hasPulled, isTrue);

      restored.reset();
      expect(restored.hasPulled, isFalse);
    });

    test('state saved before it was kept counts a cursor as having pulled', () {
      final json = SyncChangeTracker(deviceId: 'device').toJson()
        ..['cursor'] = 5;

      expect(SyncChangeTracker.fromJson(json).hasPulled, isTrue);
    });
  });

  group('SyncChangeTracker version 1, with full hashes', () {
    test('loads with short hashes, and nothing looks changed', () {
      final snapshot = {
        _lesson: <String, dynamic>{'title': 'A'},
        _card: <String, dynamic>{'due': '2026-12-01', 'reps': 3},
      };
      final tracker = SyncChangeTracker(deviceId: 'device')..cursor = 9;
      tracker.track({
        ...snapshot,
        _sentence: {'text': 'gone'},
      }, now: 1000);
      tracker.markPushed(_lesson, 1000, parts: 2);
      tracker.markPushed(_sentence, 1000);
      tracker.track(snapshot, now: 2000);
      tracker.holdPart(_vocab, 1, [1, 2, 3]);
      final v1 = _asVersion1(tracker, snapshot);
      final v1Records = v1['records'] as Map<String, dynamic>;
      expect((v1Records['lesson/l1'] as Map)['hash'], hasLength(64));

      final loaded = SyncChangeTracker.fromJson(
        jsonDecode(jsonEncode(v1)) as Map<String, dynamic>,
      );

      expect(loaded.deviceId, 'device');
      expect(loaded.cursor, 9);
      expect(loaded.records[_lesson]!.hash, hasLength(22));
      expect(
        loaded.records[_lesson]!.hash,
        SyncSnapshot.hash(snapshot[_lesson]!),
      );
      expect(loaded.records[_lesson]!.parts, 2);
      expect(loaded.records[_lesson]!.pending, isFalse);
      // A deletion keeps its empty hash.
      expect(loaded.records[_sentence]!.deleted, isTrue);
      expect(loaded.records[_sentence]!.hash, isEmpty);
      expect(loaded.pending, tracker.pending);
      expect(loaded.heldParts(_vocab), {
        1: [1, 2, 3],
      });

      expect(loaded.track(snapshot, now: 3000), isEmpty);
      expect(loaded.pending, unorderedEquals([_card, _sentence]));

      // Saved again, it is version 2 and reads back the same.
      final saved = loaded.toJson();
      expect(saved['version'], 2);
      final again = SyncChangeTracker.fromJson(
        jsonDecode(jsonEncode(saved)) as Map<String, dynamic>,
      );
      expect(again.records[_lesson]!.hash, loaded.records[_lesson]!.hash);
      expect(again.track(snapshot, now: 4000), isEmpty);
    });

    test('a hash that is not a full SHA-256 is kept as it is', () {
      final v1 = {
        'version': 1,
        'deviceId': 'device',
        'cursor': 0,
        'records': {
          'lesson/l1': {'hash': 'h', 'updatedAt': 5},
        },
      };

      final loaded = SyncChangeTracker.fromJson(v1);

      expect(loaded.records[_lesson]!.hash, 'h');
      expect(loaded.records[_lesson]!.updatedAt, 5);
    });

    test('version 2 is at least 30% smaller with a few thousand records', () {
      final snapshot = <SyncRecordKey, Map<String, dynamic>>{
        for (var i = 0; i < 3000; i++)
          // About 44 characters of key, as on a real device.
          SyncRecordKey(
            'card',
            'v${i.toString().padLeft(6, '0')}-1764900000000-0123456789abcdef',
          ): {
            'due': '2026-12-${(i % 28 + 1).toString().padLeft(2, '0')}',
            'reps': i % 7,
          },
      };
      final tracker = SyncChangeTracker(deviceId: 'device');
      tracker.track(snapshot, now: 1764900000000);
      final keys = snapshot.keys.toList();
      // Most records have been pushed.
      for (var i = 0; i < keys.length; i++) {
        if (i % 10 != 0) tracker.markPushed(keys[i], 1764900000000);
      }

      final before = jsonEncode(_asVersion1(tracker, snapshot)).length;
      final after = jsonEncode(tracker.toJson()).length;

      expect(after, lessThanOrEqualTo(before * 0.7), reason: '$after/$before');
    });
  });
}
