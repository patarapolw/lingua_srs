import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_backup_folder.dart';
import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  late AppProvider provider;
  late FakeBackupFolder folder;
  var now = DateTime(2026, 12, 7, 10);

  setUp(() async {
    now = DateTime(2026, 12, 7, 10);
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
    });
    provider = AppProvider();
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    BackupSchedule.clockForTesting = () => now;
    folder = FakeBackupFolder();
    provider.backupFolderAccess = folder;
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ko',
        title: 'Words',
        vocabularies: [
          VocabItem(
            id: 'v1',
            targetWord: '사과',
            translation: 'apple',
            pos: 'nouns',
          ),
        ],
      ),
    );
  });

  tearDown(() => provider.dispose());

  Future<void> change() async {
    await provider.saveState();
    // saveState notes the change without waiting for it.
    await BackupSchedule.load();
    await Future<void>.delayed(Duration.zero);
  }

  test('a save of lessons counts as a change to back up', () async {
    expect(provider.backupSchedule.changedSince, isNull);
    await change();
    expect(provider.backupSchedule.changedSince, now);
  });

  test('the reminder shows 14 days after the first change', () async {
    await change();
    expect(provider.backupReminderDue, isFalse);
    now = now.add(const Duration(days: 14));
    expect(provider.backupReminderDue, isTrue);

    await provider.snoozeBackupReminder();
    expect(provider.backupReminderDue, isFalse);
    now = now.add(const Duration(days: 7));
    expect(provider.backupReminderDue, isTrue);

    await provider.setBackupReminderOn(false);
    expect(provider.backupReminderDue, isFalse);
    await provider.setBackupReminderOn(true);
    expect(provider.backupReminderDue, isTrue);

    await provider.noteBackupSaved(now);
    expect(provider.backupReminderDue, isFalse);
    expect(provider.backupSchedule.lastBackupAt, now);
  });

  test('choosing a folder saves a backup there at once', () async {
    expect(provider.canAutoBackup, isTrue);
    expect(await provider.chooseAutoBackupFolder(), isTrue);
    final saved = folder.files['tree-1']!;
    expect(saved.keys, ['lingua_srs_backup_2026-12-07.json']);
    final backup = jsonDecode(saved.values.single) as Map;
    expect(backup['format'], 'lingua_srs_backup');
    expect(provider.backupSchedule.autoFolder, 'tree-1');
    expect(provider.backupSchedule.autoFolderName, 'Backups');
    expect(provider.backupSchedule.lastBackupAt, now);
  });

  test('a cancelled pick changes nothing', () async {
    folder.nextPick = null;
    expect(await provider.chooseAutoBackupFolder(), isFalse);
    expect(provider.backupSchedule.autoFolder, isNull);
    expect(folder.files, isEmpty);
  });

  test('backs up a day later, only after changes', () async {
    await provider.chooseAutoBackupFolder();
    await change();
    now = now.add(const Duration(hours: 23));
    await provider.autoBackup();
    expect(folder.files['tree-1']!.length, 1);

    now = now.add(const Duration(hours: 1));
    await provider.autoBackup();
    expect(folder.files['tree-1']!.keys, [
      'lingua_srs_backup_2026-12-07.json',
      'lingua_srs_backup_2026-12-08.json',
    ]);

    // Nothing changed since.
    now = now.add(const Duration(days: 2));
    await provider.autoBackup();
    expect(folder.files['tree-1']!.length, 2);
  });

  test('keeps the newest 5 automatic backups and other files', () async {
    folder.files['tree-1'] = {
      for (var day = 1; day <= 6; day++)
        autoBackupFileName(DateTime(2026, 12, day)): '{}',
      'mine.json': '{}',
    };
    await provider.chooseAutoBackupFolder();
    expect(folder.files['tree-1']!.keys.toSet(), {
      'lingua_srs_backup_2026-12-03.json',
      'lingua_srs_backup_2026-12-04.json',
      'lingua_srs_backup_2026-12-05.json',
      'lingua_srs_backup_2026-12-06.json',
      'lingua_srs_backup_2026-12-07.json',
      'mine.json',
    });
  });

  test('a failed backup is kept until one succeeds', () async {
    folder.failWith = PlatformException(
      code: 'io',
      message: 'No permission for the folder.',
    );
    await provider.chooseAutoBackupFolder();
    expect(
      provider.backupSchedule.autoProblem,
      'No permission for the folder.',
    );
    expect(provider.backupSchedule.lastBackupAt, isNull);
    // Shown on the lesson list at once.
    expect(provider.backupReminderDue, isTrue);

    folder.failWith = null;
    await change();
    await provider.autoBackup();
    expect(provider.backupSchedule.autoProblem, isNull);
    expect(provider.backupReminderDue, isFalse);
  });

  test('turning it off releases the folder and keeps its files', () async {
    await provider.chooseAutoBackupFolder();
    folder.nextPick = (id: 'tree-2', name: 'Other');
    await provider.chooseAutoBackupFolder();
    expect(folder.released, ['tree-1']);
    expect(provider.backupSchedule.autoFolder, 'tree-2');

    await provider.stopAutoBackup();
    expect(folder.released, ['tree-1', 'tree-2']);
    expect(provider.backupSchedule.autoFolder, isNull);
    expect(folder.files['tree-2'], isNotEmpty);

    await change();
    now = now.add(const Duration(days: 2));
    await provider.autoBackup();
    expect(folder.files['tree-2']!.length, 1);
  });

  test('no automatic backups where the platform has no folder', () async {
    provider.backupFolderAccess = null;
    expect(provider.canAutoBackup, isFalse);
    expect(await provider.chooseAutoBackupFolder(), isFalse);
  });
}
