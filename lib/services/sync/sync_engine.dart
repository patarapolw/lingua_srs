import 'sync_change_tracker.dart';
import 'sync_client.dart';
import 'sync_record_cipher.dart';
import 'sync_records.dart';

/// Where the engine reads the app's records and applies pulled ones.
abstract interface class SyncRecordStore {
  /// The contents of every synced record as the app holds them now, with
  /// this device's activity under [deviceId] (see [SyncSnapshot.build]).
  Map<SyncRecordKey, Map<String, dynamic>> snapshot(String deviceId);

  /// Applies pulled records: new contents, or null for a deleted record.
  /// [deviceId] is this device's, as in [snapshot]. [firstSync] is set on
  /// this device's first pull from the account, when what it already had is
  /// merged with what the account has.
  Future<void> apply(
    String deviceId,
    Map<SyncRecordKey, Map<String, dynamic>?> changes, {
    bool firstSync = false,
  });
}

enum SyncOutcome {
  /// Pulled and pushed everything.
  synced,

  /// The server no longer accepts this sign-in: the password was changed on
  /// another device, or the account was deleted. Nothing was changed.
  signInRejected,

  /// The account was deleted and created again with the same email and
  /// password. Nothing was changed; the person has to choose what to do.
  accountChanged,
}

class SyncResult {
  const SyncResult(
    this.outcome, {
    this.pulled = 0,
    this.pushed = 0,
    this.needsAppUpdate = const [],
    this.unreadable = 0,
  });

  final SyncOutcome outcome;

  /// Records changed on this device by the pull.
  final int pulled;

  /// Records sent to the server, not counting parts and old parts deleted.
  final int pushed;

  /// Records written by a newer version of the app, left as they are here
  /// and not overwritten on the server.
  final List<SyncRecordKey> needsAppUpdate;

  /// Pulled records that could not be decrypted or put together.
  final int unreadable;
}

/// One pulled record, decrypted.
class _Remote {
  const _Remote({
    required this.updatedAt,
    this.data,
    this.schema = SyncRecordCipher.schema,
    this.parts = 0,
  });

  final int updatedAt;

  /// Null when deleted.
  final Map<String, dynamic>? data;
  final int schema;
  final int parts;
}

/// Pulls and pushes the records of one account, as "Records" in
/// `docs/sync.md` describes. Each [sync] checks that the account is still the
/// one the data key belongs to, notes local changes, pulls, resolves each
/// record (the newer `updatedAt` wins; AI discussions are merged), applies
/// what came in, and pushes what is left.
class SyncEngine {
  SyncEngine({
    required this.client,
    required this.cipher,
    required this.store,
    required this.tracker,
    required this.accountCreatedAt,
    required this.save,
    int Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       _savedRevision = tracker.revision;

  /// A push of at least this many records goes in packs.
  static const packThreshold = 200;

  final SyncClient client;
  final SyncRecordCipher cipher;
  final SyncRecordStore store;
  final SyncChangeTracker tracker;

  /// The `createdAt` of the account the data key was unlocked for.
  final int? accountCreatedAt;

  /// Saves [tracker]. Called through [_save]: once before the push starts
  /// (keeping what the pull brought, and which records the server may now
  /// have) and once after it, and skipped when nothing changed (#371).
  final Future<void> Function() save;
  final int Function() _clock;

  /// [SyncChangeTracker.revision] when [tracker] was last saved, or when
  /// this engine was made from a tracker as saved.
  int _savedRevision;

  Future<void> _save() async {
    final revision = tracker.revision;
    if (revision == _savedRevision) return;
    await save();
    _savedRevision = revision;
  }

  Future<SyncResult> sync() async {
    try {
      final account = await client.getAccount();
      if (accountCreatedAt != null &&
          account.createdAt != null &&
          account.createdAt != accountCreatedAt) {
        return const SyncResult(SyncOutcome.accountChanged);
      }

      await _track(store.snapshot(tracker.deviceId));
      final pulled = await _pull();
      final pushed = await _push();
      return SyncResult(
        SyncOutcome.synced,
        pulled: pulled.changed,
        pushed: pushed,
        needsAppUpdate: pulled.needsAppUpdate,
        unreadable: pulled.unreadable,
      );
    } on SyncException catch (error) {
      if (error.isUnauthorized) {
        return const SyncResult(SyncOutcome.signInRejected);
      }
      rethrow;
    }
  }

  Future<({int changed, List<SyncRecordKey> needsAppUpdate, int unreadable})>
  _pull() async {
    final page = await client.pullAll(since: tracker.cursor);
    final local = store.snapshot(tracker.deviceId);
    final incoming = <SyncRecordKey, _Remote>{};
    final needsAppUpdate = <SyncRecordKey>[];
    var unreadable = 0;

    // A record can arrive more than once, in packs and on its own, and an
    // old pack can come after a newer copy: keep the newest.
    void offer(SyncRecordKey key, _Remote remote) {
      final known = incoming[key];
      if (known == null || remote.updatedAt >= known.updatedAt) {
        incoming[key] = remote;
      }
    }

    final deletions = <SyncRecord>[];
    for (final record in page.records) {
      if (record.deleted) {
        deletions.add(record);
        continue;
      }
      final SyncPayload payload;
      try {
        payload = await cipher.decode(record);
      } on FormatException {
        unreadable++;
        continue;
      }
      switch (payload) {
        case SyncPart():
          tracker.holdPart(payload.head, payload.index, payload.bytes);
        case SyncSplitHead():
          final SyncContents joined;
          try {
            joined = cipher.join(payload, tracker.heldParts(payload.key));
          } on FormatException {
            tracker.releaseParts(payload.key);
            unreadable++;
            continue;
          }
          tracker.releaseParts(payload.key);
          offer(
            payload.key,
            _Remote(
              updatedAt: record.updatedAt,
              data: joined.data,
              schema: joined.schema,
              parts: payload.parts,
            ),
          );
        case SyncPack():
          // Entries can be deletions too; those carry their key, so they
          // need no matching, and the newest copy wins as for any other.
          for (final entry in payload.entries) {
            offer(
              entry.key,
              _Remote(
                updatedAt: entry.updatedAt,
                data: entry.data,
                schema: entry.schema,
              ),
            );
          }
        case SyncContents() when payload.key.kind == SyncKinds.pack:
          // A pack from a newer app; one from this version is a SyncPack.
          if (payload.schema > SyncRecordCipher.packSchema) {
            needsAppUpdate.add(payload.key);
          } else {
            unreadable++;
          }
        case SyncContents():
          offer(
            payload.key,
            _Remote(
              updatedAt: record.updatedAt,
              data: payload.data,
              schema: payload.schema,
            ),
          );
      }
    }
    // Deletions pushed on their own carry no contents, only the server id.
    // Records that came in packs are recognized too, so one deleted after it
    // was packed stays deleted on a device that joins later.
    if (deletions.isNotEmpty) {
      final ids = await _knownIds({...local.keys, ...incoming.keys});
      for (final record in deletions) {
        final key = ids[record.id];
        if (key != null) offer(key, _Remote(updatedAt: record.updatedAt));
      }
    }

    final changes = <SyncRecordKey, Map<String, dynamic>?>{};
    final merged = <SyncRecordKey, int>{};
    for (final entry in incoming.entries) {
      final key = entry.key;
      final remote = entry.value;
      tracker.markOnServer(key);
      final state = tracker.records[key];

      // This device's own push coming back, or a version it already has.
      if (state != null &&
          !state.pending &&
          !state.blocked &&
          state.updatedAt == remote.updatedAt) {
        continue;
      }
      // An older copy, from a pack written before this device's version.
      if (state != null &&
          !state.pending &&
          !state.blocked &&
          remote.updatedAt < state.updatedAt) {
        continue;
      }
      if (remote.schema > SyncRecordCipher.schema) {
        tracker.block(key, remote.updatedAt);
        needsAppUpdate.add(key);
        continue;
      }
      if (state != null && state.pending && !state.blocked) {
        final mine = local[key];
        if (remote.data == null &&
            mine != null &&
            SyncKinds.editsBeatDeletion.contains(key.kind)) {
          // Keep this device's edit, stamped after the deletion so it wins
          // on the server and comes back on the device that deleted it.
          final now = _clock();
          tracker.recordLocal(
            key,
            hash: state.hash,
            updatedAt: now > remote.updatedAt ? now : remote.updatedAt + 1,
          );
          continue;
        }
        if (key.kind == SyncKinds.discussion &&
            remote.data != null &&
            mine != null) {
          changes[key] = mergeDiscussions(mine, remote.data!);
          merged[key] = [
            _clock(),
            remote.updatedAt + 1,
            state.updatedAt + 1,
          ].reduce((a, b) => a > b ? a : b);
          continue;
        }
        // This device's change is newer, so it is pushed and wins there too.
        if (state.updatedAt > remote.updatedAt) continue;
      }
      if (remote.data == null && (state == null || state.deleted)) {
        tracker.acceptRemote(
          key,
          hash: '',
          updatedAt: remote.updatedAt,
          deleted: true,
        );
        continue;
      }
      changes[key] = remote.data;
    }

    if (changes.isNotEmpty) {
      await store.apply(
        tracker.deviceId,
        changes,
        firstSync: !tracker.hasPulled,
      );
    }
    final after = store.snapshot(tracker.deviceId);
    for (final key in changes.keys) {
      final data = after[key];
      final hash = data == null ? '' : SyncSnapshot.hash(data);
      final mergedAt = merged[key];
      if (mergedAt != null) {
        tracker.recordLocal(key, hash: hash, updatedAt: mergedAt);
        continue;
      }
      final remote = incoming[key]!;
      tracker.acceptRemote(
        key,
        hash: hash,
        updatedAt: remote.updatedAt,
        deleted: data == null,
        parts: remote.parts,
      );
      // The store kept something of its own, such as a card reviewed more
      // recently here, or a lesson merged with one of the same name: push
      // that back as a newer version.
      final pulledData = changes[key];
      if (data != null &&
          pulledData != null &&
          hash != SyncSnapshot.hash(pulledData)) {
        final now = _clock();
        tracker.recordLocal(
          key,
          hash: hash,
          updatedAt: now > remote.updatedAt ? now : remote.updatedAt + 1,
        );
      }
    }
    tracker.cursor = page.cursor;
    tracker.hasPulled = true;
    // Saved with the push's first save, which comes next: a push that fails
    // before it only means the same changes are pulled again.
    return (
      changed: changes.length,
      needsAppUpdate: needsAppUpdate,
      unreadable: unreadable,
    );
  }

  Future<int> _push() async {
    final snapshot = store.snapshot(tracker.deviceId);
    // Applying pulled records can change others, such as vocab added with a
    // lesson; those are pushed too.
    await _track(snapshot);

    final records = <SyncRecord>[];
    // Each record's entries end at [end] in [records]: parts, then the head,
    // then tombstones for parts it no longer needs; or the pack holding it.
    final sent = <({SyncRecordKey key, int updatedAt, int parts, int end})>[];
    final pending = [
      for (final key in tracker.pending)
        if (!tracker.records[key]!.blocked) key,
    ];

    // A large push, such as a first sync, a big import or deleting a large
    // lesson, goes in packs, so it costs a few server records instead of one
    // per record and stays within the daily write limit. Deletions go in
    // packs too. A record that was split stays on its own, whether changed
    // or deleted, so its parts are replaced by its own newer copy or by
    // tombstones.
    final packed = <SyncRecordKey>{};
    final packable = [
      for (final key in pending)
        if (tracker.records[key]!.parts == 0 &&
            (tracker.records[key]!.deleted || snapshot[key] != null))
          key,
    ];
    if (packable.length >= packThreshold) {
      final now = _clock();
      final result = await cipher.pack('${tracker.deviceId}/$now', [
        for (final key in packable)
          if (tracker.records[key]!.deleted)
            SyncPackEntry.deleted(
              key,
              updatedAt: tracker.records[key]!.updatedAt,
            )
          else
            SyncPackEntry(
              key,
              updatedAt: tracker.records[key]!.updatedAt,
              data: snapshot[key]!,
            ),
      ], updatedAt: now);
      for (final pack in result.packs) {
        records.add(pack.record);
        for (final entry in pack.entries) {
          packed.add(entry.key);
          sent.add((
            key: entry.key,
            updatedAt: entry.updatedAt,
            parts: 0,
            end: records.length,
          ));
        }
      }
    }

    for (final key in pending) {
      if (packed.contains(key)) continue;
      final state = tracker.records[key]!;
      var parts = 0;
      if (state.deleted) {
        records.add(await cipher.tombstone(key, updatedAt: state.updatedAt));
      } else {
        final data = snapshot[key];
        if (data == null) continue;
        final encoded = await cipher.encode(
          key,
          data,
          updatedAt: state.updatedAt,
        );
        parts = encoded.length > 1 ? encoded.length - 1 : 0;
        records.addAll(encoded);
      }
      for (var index = parts + 1; index <= state.parts; index++) {
        records.add(
          await cipher.tombstone(
            partKey(key, index),
            updatedAt: state.updatedAt,
          ),
        );
      }
      sent.add((
        key: key,
        updatedAt: state.updatedAt,
        parts: parts,
        end: records.length,
      ));
    }

    // Marks each record pushed once all its entries are on the server, and
    // saves that even when a later batch fails, so a push the daily write
    // limit stops partway goes on from there next time instead of sending
    // (and counting) the same records again.
    var marked = 0;
    void markUpTo(int count) {
      while (marked < sent.length && sent[marked].end <= count) {
        final record = sent[marked++];
        tracker.markPushed(record.key, record.updatedAt, parts: record.parts);
      }
    }

    // A batch can reach the server without its reply reaching this device,
    // so a record counts as on the server, and its later deletion is sent,
    // from the moment its push starts.
    for (final record in sent) {
      tracker.markOnServer(record.key);
    }
    // Also keeps what the pull brought.
    await _save();

    try {
      if (records.isNotEmpty) await client.push(records, onBatch: markUpTo);
      markUpTo(records.length);
    } finally {
      await _save();
    }
    return sent.length;
  }

  /// Notes local changes. Before this device's first pull, records are
  /// stamped with when they last really changed (see
  /// [SyncSnapshot.knownChangeTime]), so what the account already has wins
  /// unless this device's copy is known to be newer.
  ///
  /// Read in slices ([SyncChangeTracker.trackInSlices]), so a large library
  /// does not hold back frames (#371).
  Future<void> _track(Map<SyncRecordKey, Map<String, dynamic>> snapshot) =>
      tracker.trackInSlices(
        snapshot,
        now: _clock(),
        stampNew: SyncSnapshot.knownChangeTime,
      );

  /// Server ids of every record this device knows, to recognize pulled
  /// deletions, which carry no contents.
  Future<Map<String, SyncRecordKey>> _knownIds(
    Iterable<SyncRecordKey> local,
  ) async {
    final keys = {...tracker.records.keys, ...local};
    return {for (final key in keys) await cipher.recordId(key): key};
  }

  /// The local key of part [index] of [key].
  static SyncRecordKey partKey(SyncRecordKey key, int index) => SyncRecordKey(
    key.kind,
    '${key.localId}${SyncRecordCipher.partSeparator}$index',
  );

  /// Both sides' messages of one AI discussion, each once, by time. Messages
  /// without a time keep their place before the timed ones.
  static Map<String, dynamic> mergeDiscussions(
    Map<String, dynamic> mine,
    Map<String, dynamic> theirs,
  ) {
    final seen = <String>{};
    final messages = <({int order, Map<String, dynamic> message})>[];
    for (final side in [mine, theirs]) {
      final list = side['messages'];
      if (list is! List) continue;
      for (final message in list) {
        if (message is! Map) continue;
        final json = Map<String, dynamic>.from(message);
        if (seen.add(SyncSnapshot.hash(json))) {
          messages.add((order: messages.length, message: json));
        }
      }
    }
    int time(Map<String, dynamic> message) {
      final createdAt = message['createdAt'];
      final parsed = createdAt is String ? DateTime.tryParse(createdAt) : null;
      return parsed?.millisecondsSinceEpoch ?? -1;
    }

    messages.sort((a, b) {
      final byTime = time(a.message).compareTo(time(b.message));
      return byTime != 0 ? byTime : a.order.compareTo(b.order);
    });
    return {
      ...mine,
      'messages': [for (final entry in messages) entry.message],
    };
  }
}
