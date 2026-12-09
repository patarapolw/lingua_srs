import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library_records.dart';
import 'web_library_records.dart';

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
/// The web keeps the same records in the browser's IndexedDB
/// ([webDatabaseName], IndexedDbLibraryRecords, #486), and writes only the
/// records that changed. It kept them in preferences before
/// (IndexedDbPreferencesStore), a record each holding the whole value, so
/// every save wrote all of it; the first read moves a value from its
/// preference to the database, as off the web. The web has no isolates, so
/// there the database runs on the page's own thread, comparing records in
/// slices between frames (_LocalLibrary).
class LibraryStore {
  LibraryStore._(this._prefs, this._directory, [this._local]);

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

  /// The name of the web's IndexedDB database (#486), apart from the
  /// preferences' own (`lingua_srs`).
  static const webDatabaseName = 'lingua_srs_library';

  /// The files an earlier build of #386 kept each key in, before the
  /// database. Read once if the database has nothing for the key yet.
  static const _legacyFileNames = {
    lessonsKey: 'lessons.json',
    sharedVocabKey: 'shared_vocab.json',
    sentencesKey: 'sentences.json',
  };

  final SharedPreferences _prefs;

  /// The folder of the database a worker isolate keeps, off the web.
  final Directory? _directory;

  /// The database run on this isolate, on the web and in tests: its name,
  /// and how its records are opened.
  final (String, Future<LibraryRecords> Function())? _local;

  static Future<LibraryStore> open(SharedPreferences prefs) async {
    if (kIsWeb) return inIndexedDb(prefs, webDatabaseName);
    final directory = await getApplicationSupportDirectory();
    return LibraryStore._(
      prefs,
      Directory('${directory.path}${Platform.pathSeparator}$folderName'),
    );
  }

  /// A store that keeps everything in [prefs] alone, as the web did before
  /// #486, for widget tests (`StorageService.libraryInPreferencesForTesting`).
  static LibraryStore inPreferences(SharedPreferences prefs) =>
      LibraryStore._(prefs, null);

  /// A store that keeps its database in [directory], for tests.
  @visibleForTesting
  static LibraryStore inDirectory(
    SharedPreferences prefs,
    Directory directory,
  ) => LibraryStore._(prefs, directory);

  /// A store that keeps its records in the IndexedDB database [name], on
  /// the web; [webDatabaseName] in the app.
  static LibraryStore inIndexedDb(SharedPreferences prefs, String name) =>
      LibraryStore._(prefs, null, (
        name,
        () => openIndexedDbLibraryRecords(name),
      ));

  /// A store that runs its database on this isolate, as on the web, in a
  /// sembast database made by [factory] (its memory factory in tests).
  @visibleForTesting
  static LibraryStore onThisIsolate(
    SharedPreferences prefs,
    DatabaseFactory factory, [
    String name = webDatabaseName,
  ]) => LibraryStore._(prefs, null, (
    name,
    () async => _SembastRecords(await factory.openDatabase(name)),
  ));

  /// Closes the database once what was asked of it is done, so a test can
  /// remove its folder. The next use opens it again.
  @visibleForTesting
  static Future<void> closeForTesting() async {
    await _LibraryWorker.close();
    await _LocalLibrary.close();
  }

  /// Whether this store keeps the library in its database rather than in
  /// preferences (widget tests): in a background isolate off the web, on
  /// the page's thread on the web.
  bool get inDatabase => _directory != null || _local != null;

  Future<_LibraryConnection>? _worker() {
    final directory = _directory;
    if (directory != null) {
      return _LibraryWorker.forPath(databaseId!);
    }
    final local = _local;
    if (local != null) return _LocalLibrary.forName(local.$1, local.$2);
    return null;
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

  /// The database's file, or its name on the web, or null when this store
  /// keeps the library in preferences. A save remembers it to tell apart a
  /// database it saved to from another one opened since (tests use a
  /// folder or a name each).
  String? get databaseId {
    final directory = _directory;
    if (directory != null) {
      return '${directory.path}${Platform.pathSeparator}$databaseName';
    }
    final local = _local;
    return local == null ? null : 'local:${local.$1}';
  }

  /// Writes only these records of [lessonsKey] and [sharedVocabKey], in one
  /// transaction, for a change to a few words such as a review (#484):
  /// [sharedVocab], by word id, and [lessonWords], by [lessonWordKey].
  ///
  /// Each record must be there already, and each lesson word must have the
  /// same `id` as the word replacing it: a patch replaces words a full save
  /// wrote, never adds one or lands on another word. When one is not, or
  /// the library is in preferences (widget tests), nothing is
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

/// The UI isolate's handle on the library database: a worker isolate's
/// (_LibraryWorker) or one run on this isolate (_LocalLibrary).
abstract class _LibraryConnection {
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

  /// Runs [command] ([_LibraryDatabase._run]) after those asked before it.
  Future<Object?> _ask(String command, String key, Object? payload);
}

/// The library database run on this isolate, on the web, where there are
/// no isolates to run it in (#486), and in tests. It compares records in
/// slices, letting frames be drawn between them. One is open at a time;
/// asking for another name closes the one before.
class _LocalLibrary extends _LibraryConnection {
  _LocalLibrary._(this.name, this._database);

  final String name;
  final _LibraryDatabase _database;
  Future<void> _last = Future<void>.value();

  static Future<_LocalLibrary>? _current;

  static Future<_LocalLibrary> forName(
    String name,
    Future<LibraryRecords> Function() open,
  ) async {
    final current = _current;
    if (current != null) {
      final library = await current;
      if (library.name == name) return library;
      if (!identical(_current, current)) return forName(name, open);
    }
    final opening = () async {
      if (current != null) await (await current)._close();
      return _LocalLibrary._(
        name,
        _LibraryDatabase(await open(), breathe: _Breather().breathe),
      );
    }();
    _current = opening;
    opening.then(
      (_) {},
      onError: (_) {
        if (identical(_current, opening)) _current = null;
      },
    );
    return opening;
  }

  static Future<void> close() async {
    final current = _current;
    _current = null;
    if (current == null) return;
    try {
      await (await current)._close();
    } catch (_) {
      // It never opened.
    }
  }

  Future<void> _close() async {
    await _last;
    await _database._records.close();
  }

  @override
  Future<Object?> _ask(String command, String key, Object? payload) {
    final result = _last.then((_) => _database._run(command, key, payload));
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}

/// Lets the event loop run, and frames be drawn, whenever work on this
/// isolate has gone on for [slice] since it last did (#393).
class _Breather {
  static const slice = Duration(milliseconds: 8);
  final _watch = Stopwatch()..start();

  Future<void> breathe() async {
    if (_watch.elapsed < slice) return;
    await Future<void>.delayed(Duration.zero);
    _watch.reset();
  }
}

/// The background isolate that owns the library database, and the UI
/// isolate's handle on it. The app has one database, so one worker runs at
/// a time; asking for another path closes the one before (tests use a
/// folder each).
class _LibraryWorker extends _LibraryConnection {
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

  @override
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
  _LibraryDatabase(this._records, {this._breathe});

  final LibraryRecords _records;

  /// Called between records while a save compares them, on the web, where
  /// the database runs on the page's thread (_LocalLibrary); null in a
  /// worker isolate, which draws no frames.
  final Future<void> Function()? _breathe;

  static const _lessons = 'lessons';
  static const _lessonWords = 'lesson_words';
  static const _sharedVocab = 'shared_vocab';
  static const _sentences = 'sentences';
  static const _aiDiscussions = 'ai_discussions';
  static const _present = 'present';

  static Future<void> main(List<Object?> args) async {
    final ready = args[0] as SendPort;
    final Database db;
    try {
      db = await databaseFactoryIo.openDatabase(args[1] as String);
    } catch (error) {
      ready.send(['error', '$error']);
      return;
    }
    final database = _LibraryDatabase(_SembastRecords(db));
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
        if (!await _isPresent(key)) return [false, null];
        return [true, await _read(key)];
      case 'readRaw':
        if (!await _isPresent(key)) return null;
        return jsonEncode(await _read(key));
      case 'write':
        await _write(key, payload);
      case 'writeRaw':
        await _write(key, jsonDecode(payload as String));
      case 'patchWords':
        final [sharedVocab, lessonWords] = payload as List<Object?>;
        return _patchWords(_map(sharedVocab), _map(lessonWords));
      case 'remove':
        await _records.commit(
          clears: _storesOf(key),
          deletes: [(_present, key)],
        );
      default:
        throw ArgumentError.value(command, 'command');
    }
    return null;
  }

  Future<bool> _isPresent(String key) async =>
      await _records.get(_present, key) == true;

  static List<String> _storesOf(String key) => switch (key) {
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
        for (final MapEntry(:key, :value) in (await _records.all(
          _lessonWords,
        )).entries) {
          final slash = key.lastIndexOf('/');
          words.putIfAbsent(
            key.substring(0, slash),
            () => {},
          )[int.parse(key.substring(slash + 1))] = value;
        }
        return [
          for (final (key, lesson) in _inOrder(await _records.all(_lessons)))
            {
              ...(_plain(lesson['v']) as Map<String, Object?>),
              'vocabularies': [
                for (var i = 0; i < (lesson['n'] as num).toInt(); i++)
                  _plain(words[key]?[i]),
              ],
            },
        ];
      case LibraryStore.sharedVocabKey:
        return {
          for (final MapEntry(:key, :value) in (await _records.all(
            _sharedVocab,
          )).entries)
            key: _plain(value),
        };
      case LibraryStore.sentencesKey:
        return [
          for (final (_, sentence) in _inOrder(await _records.all(_sentences)))
            _plain(sentence['v']),
        ];
      case LibraryStore.aiDiscussionsKey:
        return {
          for (final MapEntry(:key, :value) in (await _records.all(
            _aiDiscussions,
          )).entries)
            key: _plain(value),
        };
    }
    throw ArgumentError.value(key, 'key');
  }

  /// The records of a list, by key, in the list's order (`i`).
  static List<(String, Map<Object?, Object?>)> _inOrder(
    Map<String, Object?> records,
  ) => [
    for (final MapEntry(:key, :value) in records.entries)
      (key, value as Map<Object?, Object?>),
  ]..sort((a, b) => (a.$2['i'] as num).compareTo(b.$2['i'] as num));

  Future<void> _write(String key, Object? json) async {
    final records = <String, Map<String, Object?>>{};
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

    // Compared first, then written in one transaction: on the web, the
    // frames let in between records would otherwise come inside it, and the
    // browser ends an IndexedDB transaction once it has nothing to do
    // (#486). Nothing else writes in between: this database does one thing
    // at a time.
    final deletes = <(String, String)>[];
    final puts = <(String, String, Object?)>[];
    for (final MapEntry(key: store, value: wanted) in records.entries) {
      final saved = await _records.all(store);
      for (final key in saved.keys) {
        if (!wanted.containsKey(key)) deletes.add((store, key));
      }
      for (final MapEntry(:key, :value) in wanted.entries) {
        await _breathe?.call();
        final old = saved[key];
        if (old == null || !_sameJson(old, value)) {
          puts.add((store, key, value));
        }
      }
    }
    final present = await _isPresent(key);
    if (deletes.isEmpty && puts.isEmpty && present) return;
    await _records.commit(
      deletes: deletes,
      puts: [...puts, if (!present) (_present, key, true)],
    );
  }

  /// See [LibraryStore.patchWords]. Checks every record before writing
  /// any, so a patch that does not fit writes nothing.
  Future<bool> _patchWords(
    Map<String, Object?> sharedVocab,
    Map<String, Object?> lessonWords,
  ) async {
    if (!await _isPresent(LibraryStore.lessonsKey) ||
        !await _isPresent(LibraryStore.sharedVocabKey)) {
      return false;
    }
    final puts = <(String, String, Object?)>[];
    for (final MapEntry(:key, :value) in sharedVocab.entries) {
      final saved = await _records.get(_sharedVocab, key);
      if (saved == null) return false;
      if (!_sameJson(saved, value)) puts.add((_sharedVocab, key, value));
    }
    for (final MapEntry(:key, :value) in lessonWords.entries) {
      final saved = await _records.get(_lessonWords, key);
      if (saved is! Map || saved['id'] != _map(value)['id']) return false;
      if (!_sameJson(saved, value)) puts.add((_lessonWords, key, value));
    }
    // Commands run one at a time, so nothing has changed since the checks.
    if (puts.isNotEmpty) await _records.commit(puts: puts);
    return true;
  }

  static List<Object?> _list(Object? json) => switch (json) {
    final List<Object?> list => list,
    _ => throw const FormatException('Expected a JSON list.'),
  };

  static Map<String, Object?> _map(Object? json) => switch (json) {
    final Map<String, Object?> map => map,
    final Map<Object?, Object?> map => map.cast<String, Object?>(),
    _ => throw const FormatException('Expected a JSON object.'),
  };

  /// [value] as plain, changeable maps and lists: sembast's are read-only,
  /// and IndexedDB's are decoded with keys of any type.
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

/// The library's records in a sembast database: its file off the web, in
/// a worker isolate, or in memory in tests.
class _SembastRecords implements LibraryRecords {
  _SembastRecords(this._db);

  final Database _db;

  static StoreRef<String, Object?> _store(String name) =>
      StoreRef<String, Object?>(name);

  @override
  Future<Map<String, Object?>> all(String store) async => {
    for (final record in await _store(store).find(_db))
      record.key: record.value,
  };

  @override
  Future<Object?> get(String store, String key) =>
      _store(store).record(key).get(_db);

  @override
  Future<void> commit({
    List<String> clears = const [],
    List<(String, String)> deletes = const [],
    List<(String, String, Object?)> puts = const [],
  }) => _db.transaction((txn) async {
    for (final store in clears) {
      await _store(store).delete(txn);
    }
    for (final (store, key) in deletes) {
      await _store(store).record(key).delete(txn);
    }
    for (final (store, key, value) in puts) {
      await _store(store).record(key).put(txn, value);
    }
  });

  @override
  Future<void> close() => _db.close();
}
