import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 7, 10);
  DateTime daysAgo(num days) =>
      now.subtract(Duration(minutes: (days * 24 * 60).round()));

  group('isOverdue', () {
    test('never with an empty library', () {
      final state = BackupScheduleState(changedSince: daysAgo(30));
      expect(state.isOverdue(now, hasLessons: false), isFalse);
      expect(state.isOverdue(now, hasLessons: true), isTrue);
    });

    test('never when nothing changed since the last backup', () {
      final state = BackupScheduleState(lastBackupAt: daysAgo(100));
      expect(state.isOverdue(now, hasLessons: true), isFalse);
    });

    test('14 days after the last backup, with changes since', () {
      BackupScheduleState state(num days) => BackupScheduleState(
        lastBackupAt: daysAgo(days),
        changedSince: daysAgo(1),
      );
      expect(state(13.9).isOverdue(now, hasLessons: true), isFalse);
      expect(state(14).isOverdue(now, hasLessons: true), isTrue);
    });

    test('with no backup, 14 days after the first change', () {
      expect(
        BackupScheduleState(changedSince: daysAgo(13))
            .isOverdue(now, hasLessons: true),
        isFalse,
      );
      expect(
        BackupScheduleState(changedSince: daysAgo(14))
            .isOverdue(now, hasLessons: true),
        isTrue,
      );
    });

    test('not while snoozed, or when turned off', () {
      final overdue = BackupScheduleState(changedSince: daysAgo(30));
      expect(
        overdue
            .copyWith(snoozedUntil: () => now.add(const Duration(hours: 1)))
            .isOverdue(now, hasLessons: true),
        isFalse,
      );
      expect(
        overdue
            .copyWith(snoozedUntil: () => daysAgo(0.1))
            .isOverdue(now, hasLessons: true),
        isTrue,
      );
      expect(
        overdue.copyWith(reminderOn: false).isOverdue(now, hasLessons: true),
        isFalse,
      );
    });

    test('at once when an automatic backup failed', () {
      final state = BackupScheduleState(
        lastBackupAt: daysAgo(1),
        autoFolder: 'folder',
        autoProblem: 'Permission denied',
      );
      expect(state.isOverdue(now, hasLessons: true), isTrue);
    });
  });

  group('autoBackupDue', () {
    test('needs a folder, changes and a day since the last backup', () {
      final due = BackupScheduleState(
        autoFolder: 'folder',
        lastBackupAt: daysAgo(1),
        changedSince: daysAgo(0.5),
      );
      expect(due.autoBackupDue(now, hasLessons: true), isTrue);
      expect(due.autoBackupDue(now, hasLessons: false), isFalse);
      expect(
        due
            .copyWith(autoFolder: () => null)
            .autoBackupDue(now, hasLessons: true),
        isFalse,
      );
      expect(
        due
            .copyWith(changedSince: () => null)
            .autoBackupDue(now, hasLessons: true),
        isFalse,
      );
      expect(
        due
            .copyWith(lastBackupAt: () => daysAgo(0.9))
            .autoBackupDue(now, hasLessons: true),
        isFalse,
      );
      expect(
        due
            .copyWith(lastBackupAt: () => null)
            .autoBackupDue(now, hasLessons: true),
        isTrue,
      );
    });
  });

  test('the state reads back as saved', () {
    final state = BackupScheduleState(
      lastBackupAt: daysAgo(3),
      changedSince: daysAgo(2),
      snoozedUntil: daysAgo(-7),
      reminderOn: false,
      autoFolder: 'content://tree/primary%3ABackups',
      autoFolderName: 'Backups',
      autoProblem: 'Gone',
    );
    final read = BackupScheduleState.fromJson(
      jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
    );
    expect(read.lastBackupAt, state.lastBackupAt);
    expect(read.changedSince, state.changedSince);
    expect(read.snoozedUntil, state.snoozedUntil);
    expect(read.reminderOn, isFalse);
    expect(read.autoFolder, state.autoFolder);
    expect(read.autoFolderName, 'Backups');
    expect(read.autoProblem, 'Gone');
    expect(BackupScheduleState.fromJson(const {}).reminderOn, isTrue);
  });

  group('BackupSchedule', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      BackupSchedule.resetForTesting();
    });

    test('keeps the first change since the last backup', () async {
      BackupSchedule.clockForTesting = () => daysAgo(3);
      await BackupSchedule.noteChange();
      BackupSchedule.clockForTesting = () => daysAgo(1);
      await BackupSchedule.noteChange();
      expect(BackupSchedule.state.changedSince, daysAgo(3));

      // Read again from the preference.
      BackupSchedule.resetForTesting();
      expect((await BackupSchedule.load()).changedSince, daysAgo(3));
    });

    test('a backup clears the changes it holds', () async {
      BackupSchedule.clockForTesting = () => daysAgo(3);
      await BackupSchedule.noteChange();
      BackupSchedule.clockForTesting = () => now;
      await BackupSchedule.noteBackup(daysAgo(0.1));
      expect(BackupSchedule.state.lastBackupAt, now);
      expect(BackupSchedule.state.changedSince, isNull);
    });

    test('a change made while a backup was being made stays', () async {
      final started = daysAgo(0.2);
      BackupSchedule.clockForTesting = () => daysAgo(0.1);
      await BackupSchedule.noteChange();
      BackupSchedule.clockForTesting = () => now;
      await BackupSchedule.noteBackup(started);
      expect(BackupSchedule.state.lastBackupAt, now);
      expect(BackupSchedule.state.changedSince, daysAgo(0.1));
    });

    test('a backup clears an automatic backup failure', () async {
      await BackupSchedule.save(
        const BackupScheduleState(autoFolder: 'f', autoProblem: 'Gone'),
      );
      await BackupSchedule.noteBackup(now);
      expect(BackupSchedule.state.autoProblem, isNull);
      expect(BackupSchedule.state.autoFolder, 'f');
    });

    test('an unreadable state starts over', () async {
      SharedPreferences.setMockInitialValues({
        BackupSchedule.prefsKey: '{not json',
      });
      final state = await BackupSchedule.load();
      expect(state.lastBackupAt, isNull);
      expect(state.reminderOn, isTrue);
    });
  });

  test('automatic backups are named by day', () {
    expect(
      autoBackupFileName(DateTime(2026, 3, 9, 23)),
      'lingua_srs_backup_2026-03-09.json',
    );
  });

  test('only the oldest automatic backups beyond the newest 5 go', () {
    final names = [
      for (var day = 1; day <= 7; day++)
        autoBackupFileName(DateTime(2026, 12, day)),
      'lingua_srs_backup.json',
      'notes.txt',
      'lingua_srs_backup_2026-12-01.json.partial',
    ]..shuffle();
    expect(autoBackupsToDelete(names), [
      'lingua_srs_backup_2026-12-01.json',
      'lingua_srs_backup_2026-12-02.json',
    ]);
    expect(autoBackupsToDelete(names.take(3)), isEmpty);
  });
}
