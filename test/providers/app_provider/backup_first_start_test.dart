import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

/// The first start with the backup reminder (#356): an update from a version
/// without it, or a fresh install.
void main() {
  setUpUnitTestStorage();

  final now = DateTime(2026, 12, 7, 10);

  Future<AppProvider> loadWith(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      ...prefs,
    });
    BackupSchedule.resetForTesting();
    BackupSchedule.clockForTesting = () => now;
    final loaded = AppProvider();
    addTearDown(loaded.dispose);
    while (loaded.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return loaded;
  }

  final savedLessons = jsonEncode([
    Lesson(targetLanguage: 'ko', id: 'l1', title: 'Saved').toJson(),
  ]);

  test('reminds at once with lessons and no backup record', () async {
    final updated = await loadWith({'lingua_srs_lessons': savedLessons});
    expect(updated.lessons, hasLength(1));
    expect(updated.backupReminderDue, isTrue);
    expect(
      updated.backupSchedule.changedSince,
      now.subtract(BackupScheduleState.overdueAfter),
    );
  });

  test('a fresh install waits', () async {
    final fresh = await loadWith({});
    expect(fresh.backupReminderDue, isFalse);
    expect(fresh.backupSchedule.changedSince, isNull);
  });

  test('later starts keep what was saved', () async {
    final later = await loadWith({
      'lingua_srs_lessons': savedLessons,
      BackupSchedule.prefsKey: jsonEncode(
        BackupScheduleState(lastBackupAt: now.subtract(const Duration(days: 2)))
            .toJson(),
      ),
    });
    expect(later.backupReminderDue, isFalse);
    expect(later.backupSchedule.changedSince, isNull);
  });
}
