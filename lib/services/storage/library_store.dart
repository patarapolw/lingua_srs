import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the biggest parts of the library are kept: lessons, the shared part
/// of each word, the sentence library and AI chats. Each used to be one
/// preference holding all of it as JSON; on Android every save sent the
/// whole value over the platform channel, and Android rewrote the whole
/// preferences file, which had grown to about 97 MB, so each save took
/// about a second (#386).
///
/// Off the web, they are kept in a sembast database (`library/library.db`
/// in the app's support folder), as many small records: a record per
/// lesson, per word of a lesson, per shared word, per sentence and per AI
/// chat. AI chats moved there later (#477): they were 1.9 MB of a 2.5 MB
/// preferences file, which Android rewrote on every preference write, so
/// even the small writes made after each rating took about half a second.
/// A save still hands over the whole value, as the preference took it, but
/// only the records that changed are written, in one transaction. A review
/// hands over even less: only the records of the words it changed
/// ([patchWords], #484), as encoding and decoding the whole library took
/// about a second. sembast appends each
/// change to its file, which a crash mid-write cannot leave half done, and
/// rewrites the file when old lines pile up. The database is opened, read,
/// encoded, compared and written in a background isolate of its own
/// (_LibraryWorker), never on the UI isolate, and it does one thing at a
/// time, so saves land in order and a read sees every save before it.
///
/// The web, which has no files, keeps the preferences (the browser's
/// IndexedDB, see IndexedDbPreferencesStore), which write only what
/// changed already.
class LibraryStore {
  LibraryStore._(this._prefs, this._directory);

  /// The lessons, their vocabulary and cards.
  static const lessonsKey = 'lingua_srs_lessons';

  /// The shared part of each word, by its id, saved with the lessons.
  static const sharedVocabKey = 'lingua_srs_shared_vocab';

  /// The sentence library.
  static const sentencesKey = 'lingua_srs_sentences';

  /// The AI chats: each chat's messages, by the chat's id (#477).
  static const aiDiscussionsKey = 'lingua_srs_ai_discussions';

  /// Every key the store keeps, which used to be preferences of these names.
  /// Backups still carry them under these names (BackupService).
  static const keys = [
    lessonsKey,
    sharedVocabKey,
    sentencesKey,
    aiDiscussionsKey,
  ];

  /// The folder in the app's support folder that holds the database. Android
  /// backs it up (`android/app/src/main/res/xml/data_extraction_rules.xml`).
  static const folderName = 'library';

  /// The database's file name in [folderName].
  static const databaseName = 'library.db';

  /// The files an earlier build of #386 kept each key in, before the
  /// database. Read once if the database has nothing for the key yet.
  static const _legacyFileNames = {
    lessonsKey: 'lessons.json',
    sharedVocabKey: 'shared_vocab.json',
    sentencesKey: 'sentences.json',
  };

  final SharedPreferences _prefs;
  final Directory? _directory;

  static Future<LibraryStore> open(SharedPreferences prefs) async {
    if (kIsWeb) return LibraryStore._(prefs, null);
    final directory = await getApplicationSupportDirectory();
    return LibraryStore._(
      prefs,
      Directory('${directory.path}${Platform.pathSeparator}$folderName'),
    );
  }

  /// A store that keeps everything in [prefs] alone, as on the web, for
  /// tests (`StorageService.libraryInPreferencesForTesting`).
  static LibraryStore inPreferences(SharedPreferences prefs) =>
      LibraryStore._(prefs, null);

  /// A store that keeps its database in [directory], for tests.
  @visibleForTesting
  static LibraryStore inDirectory(
    SharedPreferences prefs,
    Directory directory,
  ) => LibraryStore._(prefs, directory);

  /// Closes the database once what was asked of it is done, so a test can
  /// remove its folder. The next use opens it again.
  @visibleForTesting
  static Future<void> closeForTesting() => _LibraryWorker.close();

  /// Whether this store keeps the library in its database, written in a
  /// background isolate, rather than in preferences (the web, and widget
  /// tests).
  bool get inDatabase => _directory != null;

  Future<_LibraryWorker>? _worker() {
    final path = databasePath;
    return path == null ? null : _LibraryWorker.forPath(path);
  }

  /// The decoded JSON saved under [key], or null when there is none.
  /// Throws a [FormatException] when it cannot be decoded.
  ///
  /// The first time, a value still in the preference is moved to the
  /// database: written there, then removed from the preference. One that
  /// cannot be decoded is kept in the preference, as it is the user's data,
  /// and nothing is written, so the next start tries again. A preference
  /// left beside the database's value is left over from before, and
  /// removed.
  Future<Object?> read(String key) async {
    final worker = _worker();
    if (worker == null) return _decode(_prefs.getString(key));
    final (present, value) = await (await worker).read(key);
    if (present) {
      if (_prefs.containsKey(key)) await _prefs.remove(key);
      return value;
    }
    final legacy = _legacyFile(key);
    if (legacy != null && await legacy.exists()) {
      final raw = await legacy.readAsString();
      final decoded = _decode(raw);
      await write(key, decoded);
      await legacy.delete();
      if (_prefs.containsKey(key)) await _prefs.remove(key);
      return decoded;
    }
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    final decoded = _decode(raw);
    if (decoded == null) {
      await _prefs.remove(key);
      return null;
    }
    await write(key, decoded);
    await _prefs.remove(key);
    return decoded;
  }

  /// The JSON text saved under [key], for a backup, without moving it or
  /// checking it; null when there is none. A value still in its preference
  /// is given as it is stored.
  Future<String?> readRaw(String key) async {
    final worker = _worker();
    if (worker == null) return _prefs.getString(key);
    final raw = await (await worker).readRaw(key);
    if (raw != null) return raw;
    final legacy = _legacyFile(key);
    if (legacy != null && await legacy.exists()) return legacy.readAsString();
    return _prefs.getString(key);
  }

  /// Saves [json], a value made of maps, lists, strings, numbers, booleans
  /// and nulls, under [key].
  Future<void> write(String key, Object? json) async {
    final worker = _worker();
    if (worker == null) {
      await _prefs.setString(key, jsonEncode(json));
      return;
    }
    await (await worker).write(key, json);
  }

  /// The keys [lessonsKey]'s records of lessons with these [ids] have, in
  /// this order: each id, with `#2`, `#3`… after one that comes again, or
  /// `#` and its place for a lesson without one. [patchWords] needs them.
  static List<String> lessonRecordKeys(List<String?> ids) {
    final keys = <String>[];
    _forEachKeyed(ids, (id) => id, (key, _, _) => keys.add(key));
    return keys;
  }

  /// The key of the record of the word at [index] of the lesson whose
  /// record key ([lessonRecordKeys]) is [lessonKey].
  static String lessonWordKey(String lessonKey, int index) =>
      '$lessonKey/$index';

  /// The database's file, or null when this store keeps the library in
  /// preferences. A save remembers it to tell apart a database it saved to
  /// from another one opened since (tests use a folder each).
  String? get databasePath => _directory == null
      ? null
      : '${_directory.path}${Platform.pathSeparator}$databaseName';

  /// Writes only these records of [lessonsKey] and [sharedVocabKey], in one
  /// transaction, for a change to a few words such as a review (#484):
  /// [sharedVocab], by word id, and [lessonWords], by [lessonWordKey].
  ///
  /// Each record must be there already, and each lesson word must have the
  /// same `id` as the word replacing it: a patch replaces words a full save
  /// wrote, never adds one or lands on another word. When one is not, or
  /// the library is in preferences (the web, widget tests), nothing is
  /// written and this returns false, and the caller saves everything.
  Future<bool> patchWords({
    required Map<String, Object?> sharedVocab,
    required Map<String, Object?> lessonWords,
  }) async {
    final worker = _worker();
    if (worker == null) return false;
    return (await worker).patchWords(sharedVocab, lessonWords);
  }

  /// Saves [raw], JSON text, under [key], for a restore or a migration.
  /// Throws a [FormatException] when it is not JSON.
  Future<void> writeRaw(String key, String raw) async {
    final worker = _worker();
    if (worker == null) {
      await _prefs.setString(key, raw);
      return;
    }
    await (await worker).writeRaw(key, raw);
  }

  /// Removes what is saved under [key], in the database and the preference.
  Future<void> remove(String key) async {
    final worker = _worker();
    if (worker != null) {
      await (await worker).remove(key);
      await _legacyFile(key)?.delete().then((_) {}, onError: (_) {});
    }
    if (_prefs.containsKey(key)) await _prefs.remove(key);
  }

  File? _legacyFile(String key) {
    final directory = _directory;
    final name = _legacyFileNames[key];
    if (directory == null || name == null) return null;
    return File('${directory.path}${Platform.pathSeparator}$name');
  }

  static Object? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return jsonDecode(raw);
  }
}

/// The background isolate that owns the library database, and the UI
/// isolate's handle on it. The app has one database, so one worker runs at
/// a time; asking for another path closes the one before (tests use a
/// folder each).
class _LibraryWorker {
  _LibraryWorker._(this.path, this._commands, this._isolate);

  final String path;
  final SendPort _commands;
  final Isolate _isolate;

  static Future<_LibraryWorker>? _current;

  static Future<_LibraryWorker> forPath(String path) async {
    final current = _current;
    if (current != null) {
      final worker = await current;
      if (worker.path == path) return worker;
      // Another caller may have switched while this one waited.
      if (!identical(_current, current)) return forPath(path);
    }
    final starting = _startAfterClosing(current, path);
    _current = starting;
    return starting;
  }

  static Future<_LibraryWorker> _startAfterClosing(
    Future<_LibraryWorker>? previous,
    String path,
  ) async {
    if (previous != null) await (await previous)._close();
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(_LibraryDatabase.main, [
      ready.sendPort,
      path,
    ], debugName: 'library');
    final reply = await ready.first as List<Object?>;
    if (reply[0] != 'ok') {
      _current = null;
      throw FileSystemException('Could not open the library: ${reply[1]}');
    }
    return _LibraryWorker._(path, reply[1] as SendPort, isolate);
  }

  static Future<void> close() async {
    final current = _current;
    _current = null;
    if (current != null) await (await current)._close();
  }

  Future<void> _close() async {
    try {
      await _ask('close', '', null);
    } catch (_) {
      // Its folder may be gone already; the isolate goes all the same.
    }
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }

  Future<(bool, Object?)> read(String key) async {
    final reply = await _ask('read', key, null) as List<Object?>;
    return (reply[0] as bool, reply[1]);
  }

  Future<String?> readRaw(String key) async =>
      await _ask('readRaw', key, null) as String?;

  Future<void> write(String key, Object? json) => _ask('write', key, json);

  Future<void> writeRaw(String key, String raw) => _ask('writeRaw', key, raw);

  Future<bool> patchWords(
    Map<String, Object?> sharedVocab,
    Map<String, Object?> lessonWords,
  ) async => await _ask('patchWords', '', [sharedVocab, lessonWords]) as bool;

  Future<void> remove(String key) => _ask('remove', key, null);

  Future<Object?> _ask(String command, String key, Object? payload) async {
    final port = ReceivePort();
    _commands.send([port.sendPort, command, key, payload]);
    final reply = await port.first as List<Object?>;
    port.close();
    return switch (reply) {
      ['ok', final result] => result,
      ['format', final String message] => throw FormatException(message),
      [_, final message] => throw FileSystemException('$message', path),
      _ => throw StateError('Unexpected reply from the library: $reply'),
    };
  }
}

/// The database, in the worker isolate. Records:
/// - `lessons`: a record per lesson, keyed by its id, holding its order
///   (`i`), its fields without `vocabularies` (`v`) and how many words it
///   has (`n`).
/// - `lesson_words`: a record per word of a lesson, keyed by the lesson's
///   key, `/` and the word's place in the lesson.
/// - `shared_vocab`: a record per word id.
/// - `sentences`: a record per sentence, keyed by its id, holding its order
///   (`i`) and the sentence (`v`).
/// - `ai_discussions`: a record per AI chat, keyed by its id, holding its
///   list of messages. Like shared vocab, the chats load in the order of
///   their ids, not the order they were saved in: every list of them in
///   the app sorts them itself.
/// - `present`: a record per key ([LibraryStore.keys]) that has a value,
///   so an empty library tells apart from none saved yet.
///
/// Records of a list are keyed by their element's `id`, with `#2`, `#3`
/// and so on after the first for an id that comes again, so saving the
/// same list with one element changed, added or removed writes only that
/// one, besides the order of the ones after it.
class _LibraryDatabase {
  _LibraryDatabase(this._db);

  final Database _db;

  static final _lessons = stringMapStoreFactory.store('lessons');
  static final _lessonWords = stringMapStoreFactory.store('lesson_words');
  static final _sharedVocab = StoreRef<String, Object?>('shared_vocab');
  static final _sentences = stringMapStoreFactory.store('sentences');
  static final _aiDiscussions = StoreRef<String, Object?>('ai_discussions');
  static final _present = StoreRef<String, bool>('present');

  static Future<void> main(List<Object?> args) async {
    final ready = args[0] as SendPort;
    final Database db;
    try {
      db = await databaseFactoryIo.openDatabase(args[1] as String);
    } catch (error) {
      ready.send(['error', '$error']);
      return;
    }
    final database = _LibraryDatabase(db);
    final commands = ReceivePort();
    ready.send(['ok', commands.sendPort]);
    // One command at a time, in the order they came.
    await for (final message in commands) {
      final [reply as SendPort, command as String, key as String, payload] =
          message as List<Object?>;
      try {
        if (command == 'close') {
          await db.close();
          reply.send(['ok', null]);
          commands.close();
          return;
        }
        reply.send(['ok', await database._run(command, key, payload)]);
      } on FormatException catch (error) {
        reply.send(['format', error.message]);
      } catch (error) {
        reply.send(['error', '$error']);
      }
    }
  }

  Future<Object?> _run(String command, String key, Object? payload) async {
    switch (command) {
      case 'read':
        if (await _present.record(key).get(_db) != true) return [false, null];
        return [true, await _read(key)];
      case 'readRaw':
        if (await _present.record(key).get(_db) != true) return null;
        return jsonEncode(await _read(key));
      case 'write':
        await _write(key, payload);
      case 'writeRaw':
        await _write(key, jsonDecode(payload as String));
      case 'patchWords':
        final [sharedVocab, lessonWords] = payload as List<Object?>;
        return _patchWords(_map(sharedVocab), _map(lessonWords));
      case 'remove':
        await _db.transaction((txn) async {
          for (final store in _storesOf(key)) {
            await store.delete(txn);
          }
          await _present.record(key).delete(txn);
        });
      default:
        throw ArgumentError.value(command, 'command');
    }
    return null;
  }

  static List<StoreRef<String, Object?>> _storesOf(String key) => switch (key) {
    LibraryStore.lessonsKey => [_lessons, _lessonWords],
    LibraryStore.sharedVocabKey => [_sharedVocab],
    LibraryStore.sentencesKey => [_sentences],
    LibraryStore.aiDiscussionsKey => [_aiDiscussions],
    _ => throw ArgumentError.value(key, 'key'),
  };

  Future<Object?> _read(String key) async {
    switch (key) {
      case LibraryStore.lessonsKey:
        final words = <String, Map<int, Object?>>{};
        for (final word in await _lessonWords.find(_db)) {
          final slash = word.key.lastIndexOf('/');
          words.putIfAbsent(
            word.key.substring(0, slash),
            () => {},
          )[int.parse(word.key.substring(slash + 1))] = word.value;
        }
        return [
          for (final lesson in _inOrder(await _lessons.find(_db)))
            {
              ...(_plain(lesson.value['v']) as Map<String, Object?>),
              'vocabularies': [
                for (var i = 0; i < (lesson.value['n'] as int); i++)
                  _plain(words[lesson.key]?[i]),
              ],
            },
        ];
      case LibraryStore.sharedVocabKey:
        return {
          for (final record in await _sharedVocab.find(_db))
            record.key: _plain(record.value),
        };
      case LibraryStore.sentencesKey:
        return [
          for (final sentence in _inOrder(await _sentences.find(_db)))
            _plain(sentence.value['v']),
        ];
      case LibraryStore.aiDiscussionsKey:
        return {
          for (final record in await _aiDiscussions.find(_db))
            record.key: _plain(record.value),
        };
    }
    throw ArgumentError.value(key, 'key');
  }

  static List<RecordSnapshot<String, Map<String, Object?>>> _inOrder(
    List<RecordSnapshot<String, Map<String, Object?>>> records,
  ) =>
      records.toList()
        ..sort((a, b) => (a.value['i'] as int).compareTo(b.value['i'] as int));

  Future<void> _write(String key, Object? json) async {
    final records = <StoreRef<String, Object?>, Map<String, Object?>>{};
    switch (key) {
      case LibraryStore.lessonsKey:
        final lessons = <String, Object?>{};
        final words = <String, Object?>{};
        _forEachKeyed(_list(json), _idOf, (lessonKey, i, lesson) {
          final fields = Map<String, Object?>.of(_map(lesson));
          final vocabularies = _list(fields.remove('vocabularies') ?? []);
          lessons[lessonKey] = {'i': i, 'v': fields, 'n': vocabularies.length};
          for (var j = 0; j < vocabularies.length; j++) {
            words[LibraryStore.lessonWordKey(lessonKey, j)] = vocabularies[j];
          }
        });
        records[_lessons] = lessons;
        records[_lessonWords] = words;
      case LibraryStore.sharedVocabKey:
        records[_sharedVocab] = Map<String, Object?>.of(_map(json));
      case LibraryStore.sentencesKey:
        final sentences = <String, Object?>{};
        _forEachKeyed(_list(json), _idOf, (sentenceKey, i, sentence) {
          sentences[sentenceKey] = {'i': i, 'v': sentence};
        });
        records[_sentences] = sentences;
      case LibraryStore.aiDiscussionsKey:
        final chats = _map(json);
        for (final messages in chats.values) {
          _list(messages);
        }
        records[_aiDiscussions] = Map<String, Object?>.of(chats);
      default:
        throw ArgumentError.value(key, 'key');
    }

    await _db.transaction((txn) async {
      for (final MapEntry(key: store, value: wanted) in records.entries) {
        for (final record in await store.find(txn)) {
          if (!wanted.containsKey(record.key)) {
            await store.record(record.key).delete(txn);
          }
        }
        for (final MapEntry(:key, :value) in wanted.entries) {
          final saved = await store.record(key).get(txn);
          if (saved == null || !_sameJson(saved, value)) {
            await store.record(key).put(txn, value);
          }
        }
      }
      if (await _present.record(key).get(txn) != true) {
        await _present.record(key).put(txn, true);
      }
    });
  }

  /// See [LibraryStore.patchWords]. Checks every record before writing
  /// any, so a patch that does not fit writes nothing.
  Future<bool> _patchWords(
    Map<String, Object?> sharedVocab,
    Map<String, Object?> lessonWords,
  ) => _db.transaction((txn) async {
    if (await _present.record(LibraryStore.lessonsKey).get(txn) != true ||
        await _present.record(LibraryStore.sharedVocabKey).get(txn) != true) {
      return false;
    }
    final writes = <(StoreRef<String, Object?>, String, Object?)>[];
    for (final MapEntry(:key, :value) in sharedVocab.entries) {
      final saved = await _sharedVocab.record(key).get(txn);
      if (saved == null) return false;
      if (!_sameJson(saved, value)) writes.add((_sharedVocab, key, value));
    }
    for (final MapEntry(:key, :value) in lessonWords.entries) {
      final saved = await _lessonWords.record(key).get(txn);
      if (saved == null || saved['id'] != _map(value)['id']) return false;
      if (!_sameJson(saved, value)) writes.add((_lessonWords, key, value));
    }
    for (final (store, key, value) in writes) {
      await store.record(key).put(txn, value);
    }
    return true;
  });

  static List<Object?> _list(Object? json) => switch (json) {
    final List<Object?> list => list,
    _ => throw const FormatException('Expected a JSON list.'),
  };

  static Map<String, Object?> _map(Object? json) => switch (json) {
    final Map<String, Object?> map => map,
    final Map<Object?, Object?> map => map.cast<String, Object?>(),
    _ => throw const FormatException('Expected a JSON object.'),
  };

  /// [value] as plain, changeable maps and lists: sembast's are read-only.
  static Object? _plain(Object? value) => switch (value) {
    final Map<Object?, Object?> map => {
      for (final MapEntry(:key, :value) in map.entries)
        key as String: _plain(value),
    },
    final List<Object?> list => [for (final item in list) _plain(item)],
    _ => value,
  };

  static bool _sameJson(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final MapEntry(:key, :value) in a.entries) {
        if (!b.containsKey(key) || !_sameJson(value, b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameJson(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

/// The `id` of [element], a JSON object, or null.
Object? _idOf(Object? element) => element is Map ? element['id'] : null;

/// Calls [each] with a key for every element of [elements]: its id, given
/// by [idOf], with `#2`, `#3`… for one that comes again, or `#` and its
/// place for one without; never a key given already.
void _forEachKeyed<T>(
  List<T> elements,
  Object? Function(T element) idOf,
  void Function(String key, int index, T element) each,
) {
  final used = <String>{};
  for (var i = 0; i < elements.length; i++) {
    final element = elements[i];
    final id = idOf(element);
    final base = id is String ? id : '#$i';
    var key = base;
    for (var count = 2; !used.add(key); count++) {
      key = '$base#$count';
    }
    each(key, i, element);
  }
}
