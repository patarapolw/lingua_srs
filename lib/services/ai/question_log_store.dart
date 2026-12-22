import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/question_offer_entry.dart';

/// Where the question-offer log (`QuestionLog`) is kept: a JSON Lines file of
/// its own in the app's support folder, one turn per line in the order they
/// were recorded, or, on the web, which has no files, a preference, as the
/// review log is kept (`ReviewLogStore`).
///
/// A turn adds one line to the file; only a restore rewrites it, to a
/// temporary file first, then renamed over the old one. Nothing ever changes
/// an entry once written, so the log is not kept in memory: it is read only
/// for a backup or the export.
class QuestionLogStore {
  QuestionLogStore._(this._prefs, this._file);

  /// The preference that keeps the log on the web, and carries it in backups
  /// (`BackupService`).
  static const prefsKey = 'lingua_srs_question_log';

  /// The file's name in the app's support folder.
  static const fileName = 'question_log.jsonl';

  final SharedPreferences _prefs;
  final File? _file;

  /// Writes run one after another, in the order they were asked for, so a
  /// line is never added to a file being replaced.
  static Future<void> _writing = Future.value();

  static Future<QuestionLogStore> open(SharedPreferences prefs) async {
    if (kIsWeb) return QuestionLogStore._(prefs, null);
    final directory = await getApplicationSupportDirectory();
    return QuestionLogStore._(
      prefs,
      File('${directory.path}${Platform.pathSeparator}$fileName'),
    );
  }

  /// A store that keeps the log in [prefs] alone, as on the web, for tests
  /// (`StorageService.questionLogInPreferencesForTesting`).
  static QuestionLogStore inPreferences(SharedPreferences prefs) =>
      QuestionLogStore._(prefs, null);

  /// A store that keeps the log in [file], for tests.
  @visibleForTesting
  static QuestionLogStore inFile(SharedPreferences prefs, File file) =>
      QuestionLogStore._(prefs, file);

  /// The log, in the order it was recorded. An entry that can't be read,
  /// such as a line cut short by a crash mid-append, is left out rather than
  /// losing the rest. Throws when the file can't be read.
  Future<List<QuestionOfferEntry>> read() async {
    final file = _file;
    if (file == null) return _decodeList(_prefs.getString(prefsKey));
    // Wait for a write under way, so this reads what it wrote.
    await _writing;
    if (!await file.exists()) return [];
    return [
      for (final line in const LineSplitter().convert(
        await file.readAsString(),
      ))
        ?_tryLine(line),
    ];
  }

  /// The log as JSON Lines, for the export: the entries that can be read,
  /// in the order recorded.
  Future<String> readJsonl() async =>
      [for (final entry in await read()) _line(entry)].join();

  /// Adds [entry] at the end of the log.
  Future<void> append(QuestionOfferEntry entry) async {
    final file = _file;
    if (file == null) {
      return _writePrefs([..._decodeList(_prefs.getString(prefsKey)), entry]);
    }
    final line = _line(entry);
    return _queue(() async {
      await file.parent.create(recursive: true);
      // A line cut short by a crash would run into this one: start it on a
      // line of its own.
      final length = await file.exists() ? await file.length() : 0;
      var text = line;
      if (length > 0) {
        final handle = await file.open();
        try {
          await handle.setPosition(length - 1);
          final last = await handle.readByte();
          if (last != 0x0A) text = '\n$line';
        } finally {
          await handle.close();
        }
      }
      await file.writeAsString(text, mode: FileMode.append, flush: true);
    });
  }

  /// Replaces the whole log with [entries], as a restore does.
  Future<void> write(List<QuestionOfferEntry> entries) {
    final file = _file;
    if (file == null) return _writePrefs(entries);
    final text = [for (final entry in entries) _line(entry)].join();
    return _queue(() async {
      final temporary = File('${file.path}.tmp');
      await temporary.parent.create(recursive: true);
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(file.path);
    });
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

  Future<void> _writePrefs(List<QuestionOfferEntry> entries) =>
      _prefs.setString(
        prefsKey,
        jsonEncode([for (final entry in entries) entry.toJson()]),
      );

  static Future<void> _queue(Future<void> Function() write) {
    final result = _writing.then((_) => write());
    _writing = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static String _line(QuestionOfferEntry entry) =>
      '${jsonEncode(entry.toJson())}\n';

  /// [raw] as the preference keeps it: a JSON list of entries.
  static List<QuestionOfferEntry> _decodeList(String? raw) {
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

  static QuestionOfferEntry? _tryLine(String line) {
    if (line.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(line);
      return decoded is Map ? _tryEntry(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  static QuestionOfferEntry? _tryEntry(Map item) {
    try {
      return QuestionOfferEntry.fromJson(Map<String, dynamic>.from(item));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
