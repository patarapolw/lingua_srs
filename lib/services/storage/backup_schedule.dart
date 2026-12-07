/// When the last backup was made, whether one is overdue, and the automatic
/// backup folder (#356). Kept on this device only, never in a backup.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/saved_time.dart';

/// The backup state of this device, as saved. Immutable; the store replaces
/// it.
@immutable
class BackupScheduleState {
  /// When a backup file was last saved, by hand or automatically.
  final DateTime? lastBackupAt;

  /// The first change to lessons or progress since [lastBackupAt] (or
  /// since the app started counting, if there was no backup), or null when
  /// nothing changed since.
  final DateTime? changedSince;

  /// The reminder stays hidden until then ("Remind me in a week").
  final DateTime? snoozedUntil;

  /// False when the reminder was turned off in Settings.
  final bool reminderOn;

  /// Where automatic backups are saved: a folder path on desktop, a
  /// Storage Access Framework tree URI on Android. Null when automatic
  /// backup is off.
  final String? autoFolder;

  /// The folder's name, as the learner knows it.
  final String? autoFolderName;

  /// Why the last automatic backup failed, until one succeeds.
  final String? autoProblem;

  const BackupScheduleState({
    this.lastBackupAt,
    this.changedSince,
    this.snoozedUntil,
    this.reminderOn = true,
    this.autoFolder,
    this.autoFolderName,
    this.autoProblem,
  });

  /// How long after the last backup the reminder shows, if anything changed.
  static const overdueAfter = Duration(days: 14);

  /// How long "Remind me in a week" hides it.
  static const snooze = Duration(days: 7);

  /// The least time between two automatic backups.
  static const autoEvery = Duration(days: 1);

  /// How many automatic backup files the folder keeps.
  static const autoKeep = 5;

  /// Whether to remind the learner to back up at [now]: something changed
  /// in the library since the last backup, at least [overdueAfter] ago (or
  /// that long after the first change, with no backup yet), the library is
  /// not empty, and the reminder is on and not snoozed. An automatic backup
  /// that failed shows it too, whatever the time.
  bool isOverdue(DateTime now, {required bool hasLessons}) {
    if (!hasLessons || !reminderOn) return false;
    if (snoozedUntil != null && now.isBefore(snoozedUntil!)) return false;
    if (autoFolder != null && autoProblem != null) return true;
    final since = changedSince;
    if (since == null) return false;
    final from = lastBackupAt ?? since;
    return !now.isBefore(from.add(overdueAfter));
  }

  /// Whether an automatic backup should be made at [now]: a folder is set,
  /// something changed since the last backup, and that was at least
  /// [autoEvery] ago.
  bool autoBackupDue(DateTime now, {required bool hasLessons}) =>
      hasLessons &&
      autoFolder != null &&
      changedSince != null &&
      (lastBackupAt == null || !now.isBefore(lastBackupAt!.add(autoEvery)));

  BackupScheduleState copyWith({
    DateTime? Function()? lastBackupAt,
    DateTime? Function()? changedSince,
    DateTime? Function()? snoozedUntil,
    bool? reminderOn,
    String? Function()? autoFolder,
    String? Function()? autoFolderName,
    String? Function()? autoProblem,
  }) => BackupScheduleState(
    lastBackupAt: lastBackupAt == null ? this.lastBackupAt : lastBackupAt(),
    changedSince: changedSince == null ? this.changedSince : changedSince(),
    snoozedUntil: snoozedUntil == null ? this.snoozedUntil : snoozedUntil(),
    reminderOn: reminderOn ?? this.reminderOn,
    autoFolder: autoFolder == null ? this.autoFolder : autoFolder(),
    autoFolderName: autoFolderName == null
        ? this.autoFolderName
        : autoFolderName(),
    autoProblem: autoProblem == null ? this.autoProblem : autoProblem(),
  );

  Map<String, dynamic> toJson() => {
    if (lastBackupAt != null) 'lastBackupAt': savedTime(lastBackupAt!),
    if (changedSince != null) 'changedSince': savedTime(changedSince!),
    if (snoozedUntil != null) 'snoozedUntil': savedTime(snoozedUntil!),
    if (!reminderOn) 'reminderOn': false,
    if (autoFolder != null) 'autoFolder': autoFolder,
    if (autoFolderName != null) 'autoFolderName': autoFolderName,
    if (autoProblem != null) 'autoProblem': autoProblem,
  };

  /// Reads what [toJson] wrote; a field that cannot be read is left out.
  factory BackupScheduleState.fromJson(Map<String, dynamic> json) {
    DateTime? time(String key) {
      final value = json[key];
      return value is String ? tryLoadedTime(value) : null;
    }

    String? text(String key) {
      final value = json[key];
      return value is String ? value : null;
    }

    return BackupScheduleState(
      lastBackupAt: time('lastBackupAt'),
      changedSince: time('changedSince'),
      snoozedUntil: time('snoozedUntil'),
      reminderOn: json['reminderOn'] != false,
      autoFolder: text('autoFolder'),
      autoFolderName: text('autoFolderName'),
      autoProblem: text('autoProblem'),
    );
  }
}

/// Keeps the [BackupScheduleState] in a preference of this device. Its key
/// is one of a backup's device-only keys (`BackupService`): never written
/// to a backup file, and left alone by a restore.
class BackupSchedule {
  static const prefsKey = 'lingua_srs_backup_schedule';

  static BackupScheduleState? _state;

  /// The latest change noted while this app runs, which a backup made
  /// meanwhile may have missed.
  static DateTime? _latestChange;

  static DateTime Function() _clock = DateTime.now;

  /// The time backups are dated and reminders are timed by.
  static DateTime now() => _clock();

  /// Test hook: the time used instead of the clock.
  @visibleForTesting
  static set clockForTesting(DateTime Function() clock) => _clock = clock;

  /// Forgets the state read, for tests that change preferences between
  /// runs.
  @visibleForTesting
  static void resetForTesting() {
    _state = null;
    _latestChange = null;
    _clock = DateTime.now;
  }

  /// The state as last loaded or saved; the default before [load].
  static BackupScheduleState get state => _state ?? const BackupScheduleState();

  static Future<BackupScheduleState> load() async {
    if (_state != null) return _state!;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    var loaded = const BackupScheduleState();
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          loaded = BackupScheduleState.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } on FormatException {
        // An unreadable state starts over.
      }
    }
    return _state ??= loaded;
  }

  static Future<void> save(BackupScheduleState state) async {
    _state = state;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(state.toJson()));
  }

  /// Settles the first start with this feature: when nothing was saved yet
  /// and lessons were (an update from a version without it), there may
  /// never have been a backup, so the reminder shows at once, as if the
  /// first change were [BackupScheduleState.overdueAfter] old. A fresh
  /// install, with no lessons, waits as usual. Later starts change nothing.
  static Future<void> settleFirstStart({required bool hasLessons}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(prefsKey)) return;
    final current = await load();
    await save(
      hasLessons && current.changedSince == null
          ? current.copyWith(
              changedSince: () =>
                  _clock().subtract(BackupScheduleState.overdueAfter),
            )
          : current,
    );
  }

  /// Notes that lessons, progress or sentences changed. Saves only the first
  /// change since the last backup, so a review adds no write.
  static Future<void> noteChange() async {
    final now = _clock();
    _latestChange = now;
    final current = await load();
    if (current.changedSince != null) return;
    await save(current.copyWith(changedSince: () => now));
  }

  /// Notes a backup file saved, made from the data as it stood at
  /// [startedAt]: a change made after that is still to be backed up.
  static Future<void> noteBackup(DateTime startedAt) async {
    final current = await load();
    final latest = _latestChange;
    await save(
      current.copyWith(
        lastBackupAt: () => _clock(),
        changedSince: () =>
            latest != null && latest.isAfter(startedAt) ? latest : null,
        autoProblem: () => null,
      ),
    );
  }
}

/// The name of an automatic backup made on [day], such as
/// `lingua_srs_backup_2026-12-07.json`. Names sort by date.
String autoBackupFileName(DateTime day) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'lingua_srs_backup_${day.year}-${two(day.month)}-${two(day.day)}'
      '.json';
}

final _autoBackupName = RegExp(r'^lingua_srs_backup_\d{4}-\d{2}-\d{2}\.json$');

/// Which of the files named [names] in the backup folder to delete so that
/// the newest [keep] automatic backups stay. Files the app did not name are
/// never deleted.
List<String> autoBackupsToDelete(
  Iterable<String> names, {
  int keep = BackupScheduleState.autoKeep,
}) {
  final backups = names.where(_autoBackupName.hasMatch).toSet().toList()
    ..sort();
  return backups.length <= keep
      ? const []
      : backups.sublist(0, backups.length - keep);
}
