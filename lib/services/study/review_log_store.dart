import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/review_log_entry.dart';
import 'review_log.dart';

/// Where the review log (`ReviewLog`) is kept: a JSON Lines file of its own in
/// the app's support folder, one entry per line in the order they were
/// recorded, or, on the web, which has no files, a preference (#425).
///
/// In SharedPreferences every rating re-encoded the whole log, and Android
/// rewrote the whole preferences file. In the file a rating adds one line;
/// only undo and re-rating, which are rare, rewrite it, to a temporary file
/// first, then renamed over the old one, so a crash mid-write never leaves
/// half a log. The file is read and rewritten off the UI isolate.
class ReviewLogStore {
  ReviewLogStore._(this._prefs, this._file);

  /// The preference that keeps the log on the web, kept it everywhere before
  /// it had a file, and carries it in backups (`BackupService`).
  static const prefsKey = 'lingua_srs_review_log';

  /// The file's name in the app's support folder.
  static const fileName = 'review_log.jsonl';

  final SharedPreferences _prefs;
  final File? _file;

  /// Writes run one after another, in the order they were asked for, so a
  /// line is never added to a file being replaced.
  static Future<void> _writing = Future.value();

  static Future<ReviewLogStore> open(SharedPreferences prefs) async {
    if (kIsWeb) return ReviewLogStore._(prefs, null);
    final directory = await getApplicationSupportDirectory();
    return ReviewLogStore._(
      prefs,
      File('${directory.path}${Platform.pathSeparator}$fileName'),
    );
  }

  /// A store that keeps the log in [prefs] alone, as on the web, for tests
  /// (`StorageService.reviewLogInPreferencesForTesting`).
  static ReviewLogStore inPreferences(SharedPreferences prefs) =>
      ReviewLogStore._(prefs, null);

  /// A store that keeps the log in [file], for tests.
  @visibleForTesting
  static ReviewLogStore inFile(SharedPreferences prefs, File file) =>
      ReviewLogStore._(prefs, file);

  /// The log, in the order it was recorded. An entry that can't be read is
  /// left out rather than losing the rest. Throws when the file can't be
  /// read.
  ///
  /// The first time, a log still in the preference is moved to the file:
  /// written there, then removed from the preference. Once the file exists, a
  /// preference beside it is left over from that move and is removed.
  Future<List<ReviewLogEntry>> read() async {
    final file = _file;
    if (file == null) return _decodeList(_prefs.getString(prefsKey));
    // Wait for a write under way, so this reads what it wrote.
    await _writing;
    if (await file.exists()) {
      if (_prefs.containsKey(prefsKey)) await _prefs.remove(prefsKey);
      final path = file.path;
      final (entries, clean) = await Isolate.run(() => _readFile(path));
      // A line cut short, as by a crash mid-append, would run into the next
      // line added: write the file again without it.
      if (!clean) await write(entries);
      return entries;
    }
    final entries = _decodeList(_prefs.getString(prefsKey));
    if (entries.isNotEmpty) await write(entries);
    await _prefs.remove(prefsKey);
    return entries;
  }

  /// The log as JSON Lines, as the file keeps it: for the export.
  Future<String> readJsonl() async {
    final file = _file;
    if (file == null) return ReviewLog.toJsonl(await read());
    // Moves a log still in the preference, and drops a line cut short.
    await read();
    await _writing;
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  /// Adds [entry] at the end of the log. [all] is the whole log with [entry]
  /// last, which the preference, on the web, is written from.
  Future<void> append(ReviewLogEntry entry, List<ReviewLogEntry> all) async {
    final file = _file;
    if (file == null) return _writePrefs(all);
    // A log not moved from the preference yet goes first, or the file would
    // start without it and the preference then be dropped as left over.
    if (_prefs.containsKey(prefsKey)) await read();
    final line = _line(entry);
    return _queue(() async {
      await file.parent.create(recursive: true);
      await file.writeAsString(line, mode: FileMode.append, flush: true);
    });
  }

  /// Replaces the whole log with [entries], as undo and re-rating do, and a
  /// restore.
  Future<void> write(List<ReviewLogEntry> entries) {
    final file = _file;
    if (file == null) return _writePrefs(entries);
    final path = file.path;
    final copy = List<ReviewLogEntry>.of(entries);
    return _queue(() => Isolate.run(() => _writeFile(path, copy)));
  }

  /// Removes the log, as a restore of a backup without one does.
  Future<void> clear() async {
    await _prefs.remove(prefsKey);
    final file = _file;
    if (file == null) return;
    await _queue(() async {
      if (await file.exists()) await file.delete();
    });
  }

  Future<void> _writePrefs(List<ReviewLogEntry> entries) => _prefs.setString(
    prefsKey,
    jsonEncode([for (final entry in entries) entry.toJson()]),
  );

  static Future<void> _queue(Future<void> Function() write) {
    final result = _writing.then((_) => write());
    _writing = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static String _line(ReviewLogEntry entry) =>
      '${jsonEncode(entry.toJson())}\n';

  /// [raw] as the preference keeps it: a JSON list of entries.
  static List<ReviewLogEntry> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return [];
    }
    if (decoded is! List) return [];
    return [
      for (final item in decoded)
        if (item is Map) ?_tryEntry(item),
    ];
  }

  static ReviewLogEntry? _tryEntry(Map item) {
    try {
      return ReviewLogEntry.fromJson(Map<String, dynamic>.from(item));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// The entries in the file at [path], and whether every line was read and
  /// the file ends with a line break.
  static (List<ReviewLogEntry>, bool) _readFile(String path) {
    final text = File(path).readAsStringSync();
    var clean = text.isEmpty || text.endsWith('\n');
    final entries = <ReviewLogEntry>[];
    for (final line in const LineSplitter().convert(text)) {
      if (line.trim().isEmpty) {
        clean = false;
        continue;
      }
      ReviewLogEntry? entry;
      try {
        final decoded = jsonDecode(line);
        if (decoded is Map) entry = _tryEntry(decoded);
      } on FormatException {
        entry = null;
      }
      if (entry == null) {
        clean = false;
      } else {
        entries.add(entry);
      }
    }
    return (entries, clean);
  }

  static void _writeFile(String path, List<ReviewLogEntry> entries) {
    final temporary = File('$path.tmp');
    temporary.parent.createSync(recursive: true);
    final sink = StringBuffer();
    for (final entry in entries) {
      sink.write(_line(entry));
    }
    temporary.writeAsStringSync(sink.toString(), flush: true);
    temporary.renameSync(path);
  }
}
