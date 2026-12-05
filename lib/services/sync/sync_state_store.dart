import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sync_change_tracker.dart';

/// Where the sync state ([SyncChangeTracker]) is kept: a file of its own in
/// the app's support folder, or, on the web, which has no files, a
/// preference. It holds a record for everything in the library, so in
/// SharedPreferences every save copied the whole of it over the platform
/// channel, and Android rewrote the whole preferences file (#371).
///
/// The file is written to a temporary file first, then renamed over the old
/// one, so a crash mid-write never leaves half a state. It is encoded,
/// written and read off the UI isolate.
class SyncStateStore {
  SyncStateStore._(this._prefs, this._file);

  /// The preference that keeps the sync state on the web, and kept it
  /// everywhere before it had a file. Never in a backup
  /// (`BackupService._deviceOnlyKeys`).
  static const prefsKey = 'lingua_srs_sync_state';

  /// The file's name in the app's support folder. On Android that folder is
  /// not backed up (`android/app/src/main/res/xml/data_extraction_rules.xml`).
  static const fileName = 'sync_state.json';

  final SharedPreferences _prefs;
  final File? _file;

  /// Saves run one after another, so an older state never lands last.
  static Future<void> _writing = Future.value();

  static Future<SyncStateStore> open(SharedPreferences prefs) async {
    if (kIsWeb) return SyncStateStore._(prefs, null);
    final directory = await getApplicationSupportDirectory();
    return SyncStateStore._(
      prefs,
      File('${directory.path}${Platform.pathSeparator}$fileName'),
    );
  }

  /// A store that keeps the state in [prefs] alone, as on the web, for
  /// tests (`StorageService.syncStateInPreferencesForTesting`).
  static SyncStateStore inPreferences(SharedPreferences prefs) =>
      SyncStateStore._(prefs, null);

  /// A store that keeps the state in [file], for tests.
  @visibleForTesting
  static SyncStateStore inFile(SharedPreferences prefs, File file) =>
      SyncStateStore._(prefs, file);

  /// The saved state, or null when there is none. Throws when it cannot be
  /// read.
  ///
  /// The first time, a state still in the preference is moved to the file:
  /// written there, then removed from the preference. One that cannot be
  /// read is removed all the same, and the error thrown.
  Future<SyncChangeTracker?> read() async {
    final file = _file;
    if (file == null) return _decode(_prefs.getString(prefsKey));
    // Wait for a save under way, so this reads what it wrote.
    await _writing;
    if (await file.exists()) {
      // The file is this device's own; a preference beside it is left over.
      if (_prefs.containsKey(prefsKey)) await _prefs.remove(prefsKey);
      return _readFile(file.path);
    }
    final raw = _prefs.getString(prefsKey);
    if (raw == null) return null;
    final SyncChangeTracker? tracker;
    try {
      tracker = _decode(raw);
    } catch (_) {
      await _prefs.remove(prefsKey);
      rethrow;
    }
    if (tracker != null) await write(tracker);
    await _prefs.remove(prefsKey);
    return tracker;
  }

  Future<void> write(SyncChangeTracker tracker) {
    final file = _file;
    if (file == null) {
      return _prefs.setString(prefsKey, jsonEncode(tracker.toJson()));
    }
    final path = file.path;
    final result = _writing.then((_) => _writeFile(path, tracker));
    _writing = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static SyncChangeTracker? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return SyncChangeTracker.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  }

  // Static, so the closures sent to another isolate hold only what they
  // name.
  static Future<SyncChangeTracker?> _readFile(String path) =>
      Isolate.run(() => _decode(File(path).readAsStringSync()));

  static Future<void> _writeFile(String path, SyncChangeTracker tracker) =>
      Isolate.run(() {
        final temporary = File('$path.tmp');
        temporary.parent.createSync(recursive: true);
        temporary.writeAsStringSync(jsonEncode(tracker.toJson()), flush: true);
        temporary.renameSync(path);
      });
}
