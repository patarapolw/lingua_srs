import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the biggest parts of the library are kept: lessons, the shared part
/// of each word and the sentence library, each in a file of its own in the
/// app's support folder, or, on the web, which has no files, in a
/// preference (the browser's IndexedDB, see IndexedDbPreferencesStore).
///
/// In SharedPreferences every save sent the whole value over the platform
/// channel, and Android rewrote the whole preferences file, which had grown
/// to about 97 MB, so each save took about a second (#386).
///
/// Each file holds the JSON its preference held. A file is written to a
/// temporary file first, then renamed over the old one, so a crash mid-write
/// never leaves half a file. Saves of the same file run one after another,
/// so an older save never lands last. Files are encoded, written, read and
/// decoded off the UI isolate.
class LibraryStore {
  LibraryStore._(this._prefs, this._directory);

  /// The lessons, their vocabulary and cards.
  static const lessonsKey = 'lingua_srs_lessons';

  /// The shared part of each word, by its id, saved with the lessons.
  static const sharedVocabKey = 'lingua_srs_shared_vocab';

  /// The sentence library.
  static const sentencesKey = 'lingua_srs_sentences';

  /// Every key the store keeps, which used to be preferences of these names.
  /// Backups still carry them under these names (BackupService).
  static const keys = [lessonsKey, sharedVocabKey, sentencesKey];

  /// The folder in the app's support folder that holds the files. Android
  /// backs it up (`android/app/src/main/res/xml/data_extraction_rules.xml`).
  static const folderName = 'library';

  static const _fileNames = {
    lessonsKey: 'lessons.json',
    sharedVocabKey: 'shared_vocab.json',
    sentencesKey: 'sentences.json',
  };

  /// The name of [key]'s file in [folderName].
  static String fileName(String key) =>
      _fileNames[key] ?? (throw ArgumentError.value(key, 'key'));

  final SharedPreferences _prefs;
  final Directory? _directory;

  /// Saves under way, by file path: each save of a file waits for the one
  /// before it, and a read for the last one.
  static final Map<String, Future<void>> _writing = {};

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

  /// A store that keeps its files in [directory], for tests.
  @visibleForTesting
  static LibraryStore inDirectory(
    SharedPreferences prefs,
    Directory directory,
  ) => LibraryStore._(prefs, directory);

  File? _file(String key) {
    final directory = _directory;
    if (directory == null) return null;
    return File('${directory.path}${Platform.pathSeparator}${fileName(key)}');
  }

  /// The decoded JSON saved under [key], or null when there is none.
  /// Throws a [FormatException] when it cannot be decoded.
  ///
  /// The first time, a value still in the preference is moved to the file:
  /// written there, then removed from the preference. One that cannot be
  /// decoded is kept in the preference, as it is the user's data, and no file
  /// is written, so the next start tries again. A preference left beside a
  /// file is left over from before, and removed.
  Future<Object?> read(String key) async {
    final file = _file(key);
    if (file == null) return _decode(_prefs.getString(key));
    await _waitForSaves(file.path);
    if (await file.exists()) {
      if (_prefs.containsKey(key)) await _prefs.remove(key);
      return _readFile(file.path);
    }
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    final decoded = _decode(raw);
    if (decoded == null) {
      await _prefs.remove(key);
      return null;
    }
    await writeRaw(key, raw);
    await _prefs.remove(key);
    return decoded;
  }

  /// The JSON text saved under [key] as it is stored, without moving it or
  /// checking it, for a backup; null when there is none.
  Future<String?> readRaw(String key) async {
    final file = _file(key);
    if (file == null) return _prefs.getString(key);
    await _waitForSaves(file.path);
    if (await file.exists()) return _readFileRaw(file.path);
    return _prefs.getString(key);
  }

  /// Saves [json], a value made of maps, lists, strings, numbers, booleans
  /// and nulls, under [key].
  Future<void> write(String key, Object? json) {
    final file = _file(key);
    if (file == null) return _prefs.setString(key, jsonEncode(json));
    return _queue(file.path, () => _writeFile(file.path, json, null));
  }

  /// Saves [raw], JSON text, under [key] as it is, for a restore or a
  /// migration.
  Future<void> writeRaw(String key, String raw) {
    final file = _file(key);
    if (file == null) return _prefs.setString(key, raw);
    return _queue(file.path, () => _writeFile(file.path, null, raw));
  }

  /// Removes what is saved under [key], file and preference both.
  Future<void> remove(String key) async {
    final file = _file(key);
    if (file != null) {
      final path = file.path;
      await _queue(path, () async {
        if (await file.exists()) await file.delete();
      });
    }
    if (_prefs.containsKey(key)) await _prefs.remove(key);
  }

  static Future<void> _waitForSaves(String path) =>
      _writing[path] ?? Future.value();

  static Future<void> _queue(String path, Future<void> Function() save) {
    final result = _waitForSaves(path).then((_) => save());
    final done = result.then<void>((_) {}, onError: (_) {});
    _writing[path] = done;
    // Forget the queue once it is empty, so the map does not keep it.
    done.then((_) {
      if (identical(_writing[path], done)) _writing.remove(path);
    });
    return result;
  }

  static Object? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return jsonDecode(raw);
  }

  // Static, so the closures sent to another isolate hold only what they
  // name.
  static Future<Object?> _readFile(String path) =>
      Isolate.run(() => _decode(File(path).readAsStringSync()));

  static Future<String> _readFileRaw(String path) =>
      Isolate.run(() => File(path).readAsStringSync());

  static Future<void> _writeFile(String path, Object? json, String? raw) =>
      Isolate.run(() {
        final temporary = File('$path.tmp');
        temporary.parent.createSync(recursive: true);
        temporary.writeAsStringSync(raw ?? jsonEncode(json), flush: true);
        temporary.renameSync(path);
      });
}
