part of '../app_provider.dart';

/// Backups: when the last one was made, the reminder when it is old, and
/// automatic backups to a folder (#356).
mixin _BackupArea on _AppProviderState {
  /// The backup state of this device: the last backup, the reminder's
  /// settings and the automatic backup folder.
  BackupScheduleState get backupSchedule => BackupSchedule.state;

  /// Whether this platform can save backups to a folder by itself.
  bool get canAutoBackup => backupFolderAccess != null;

  /// Whether the lesson list reminds the learner to back up now.
  bool get backupReminderDue => BackupSchedule.state.isOverdue(
    BackupSchedule.now(),
    hasLessons: _lessons.isNotEmpty,
  );

  /// Notes a backup file the learner saved, made from the data as it stood
  /// at [startedAt].
  Future<void> noteBackupSaved(DateTime startedAt) async {
    await BackupSchedule.noteBackup(startedAt);
    notifyListeners();
  }

  /// Hides the reminder for a week.
  Future<void> snoozeBackupReminder() async {
    final current = await BackupSchedule.load();
    await BackupSchedule.save(
      current.copyWith(
        snoozedUntil: () =>
            BackupSchedule.now().add(BackupScheduleState.snooze),
      ),
    );
    notifyListeners();
  }

  Future<void> setBackupReminderOn(bool on) async {
    final current = await BackupSchedule.load();
    await BackupSchedule.save(
      current.copyWith(reminderOn: on, snoozedUntil: () => null),
    );
    notifyListeners();
  }

  /// Asks for a folder and saves a backup there now, and from then on each
  /// day the library changed. False when the learner cancelled.
  Future<bool> chooseAutoBackupFolder() async {
    final access = backupFolderAccess;
    if (access == null) return false;
    final picked = await access.pick();
    if (picked == null) return false;
    final current = await BackupSchedule.load();
    final previous = current.autoFolder;
    await BackupSchedule.save(
      current.copyWith(
        autoFolder: () => picked.id,
        autoFolderName: () => picked.name,
        autoProblem: () => null,
      ),
    );
    if (previous != null && previous != picked.id) {
      await _releaseQuietly(access, previous);
    }
    notifyListeners();
    await autoBackup(force: true);
    return true;
  }

  /// Stops automatic backups. The files already saved stay.
  Future<void> stopAutoBackup() async {
    final current = await BackupSchedule.load();
    final folder = current.autoFolder;
    await BackupSchedule.save(
      current.copyWith(
        autoFolder: () => null,
        autoFolderName: () => null,
        autoProblem: () => null,
      ),
    );
    final access = backupFolderAccess;
    if (folder != null && access != null) {
      await _releaseQuietly(access, folder);
    }
    notifyListeners();
  }

  Future<void> _releaseQuietly(BackupFolder access, String folder) async {
    try {
      await access.release(folder);
    } catch (error) {
      debugPrint('Could not release the backup folder: $error');
    }
  }

  Future<void>? _autoBackupRunning;

  /// Saves a backup to the automatic backup folder when one is due (a day
  /// after the last backup, with changes since), or now with [force], and
  /// keeps the newest [BackupScheduleState.autoKeep] there. Runs when the
  /// app goes to the background and once it has loaded. A failure is kept,
  /// for Settings and the lesson list to show, until a backup succeeds.
  Future<void> autoBackup({bool force = false}) {
    return _autoBackupRunning ??= _autoBackup(force: force)
        .whenComplete(() => _autoBackupRunning = null);
  }

  Future<void> _autoBackup({required bool force}) async {
    final access = backupFolderAccess;
    if (access == null || _isLoading) return;
    final state = await BackupSchedule.load();
    final folder = state.autoFolder;
    if (folder == null) return;
    final now = BackupSchedule.now();
    if (!force && !state.autoBackupDue(now, hasLessons: _lessons.isNotEmpty)) {
      return;
    }
    try {
      final backup = await BackupService.createBackup();
      await access.write(folder, autoBackupFileName(now), backup);
      await BackupSchedule.noteBackup(now);
      try {
        for (final old in autoBackupsToDelete(await access.list(folder))) {
          await access.delete(folder, old);
        }
      } catch (error) {
        // The backup is saved; older ones are cleared next time.
        debugPrint('Could not clear old backups: $error');
      }
    } catch (error) {
      final current = await BackupSchedule.load();
      // Stopped or moved meanwhile: the failure is of a folder not used.
      if (current.autoFolder == folder) {
        await BackupSchedule.save(
          current.copyWith(autoProblem: () => _autoBackupProblem(error)),
        );
      }
    }
    notifyListeners();
  }

  static String _autoBackupProblem(Object error) =>
      error is PlatformException ? (error.message ?? error.code) : '$error';
}
