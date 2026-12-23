import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../tool/device_checks/check_provider.dart';
import '../support/fake_backup_folder.dart';
import '../support/unit_test_storage.dart';

/// The files in tool/device_checks/ that aren't checks themselves.
const _notChecks = {'driver.dart', 'check_provider.dart'};

/// A provider a check makes for itself: a subclass, or a plain
/// [AppProvider], which syncs and backs up.
final _ownProvider = RegExp(
  r'\b(extends|implements)\s+(AppProvider|DeviceCheckProvider)\b'
  r'|\bAppProvider\(',
);

void main() {
  setUpUnitTestStorage();

  test('every device check uses the shared provider', () {
    final checks = [
      for (final file in Directory('tool/device_checks').listSync())
        if (file is File &&
            file.path.endsWith('.dart') &&
            !_notChecks.contains(file.uri.pathSegments.last))
          file,
    ];
    expect(checks, isNotEmpty);
    for (final check in checks) {
      final code = check.readAsStringSync();
      expect(code, contains('DeviceCheckProvider('), reason: check.path);
      expect(
        _ownProvider.allMatches(code).map((match) => match[0]),
        isEmpty,
        reason: '${check.path} makes its own provider',
      );
    }
  });

  final before = {
    for (var day = 1; day <= 5; day++)
      autoBackupFileName(DateTime(2026, 12, day)),
  };

  /// The files in a backup folder that held [before], once [provider] has
  /// changed the library and run a due automatic backup and a forced one.
  Future<Set<String>> filesAfterBackups(AppProvider provider) async {
    addTearDown(provider.dispose);
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final folder = FakeBackupFolder();
    folder.files['tree-1'] = {for (final name in before) name: '{}'};
    provider.backupFolderAccess = folder;
    final schedule = await BackupSchedule.load();
    await BackupSchedule.save(schedule.copyWith(autoFolder: () => 'tree-1'));
    provider.lessons.add(
      Lesson(
        targetLanguage: 'ja',
        title: 'Words',
        vocabularies: [
          VocabItem(
            id: 'v1',
            targetWord: '学生',
            reading: 'がくせい',
            translation: 'student',
            pos: 'nouns',
          ),
        ],
      ),
    );
    await provider.saveState();
    // saveState notes the change without waiting for it.
    await BackupSchedule.load();
    await Future<void>.delayed(Duration.zero);

    await provider.autoBackup();
    await provider.autoBackup(force: true);
    return folder.files['tree-1']!.keys.toSet();
  }

  group('with an automatic backup due', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
      });
      BackupSchedule.clockForTesting = () => DateTime(2026, 12, 7, 10);
    });

    test("the app's provider saves one and deletes the oldest", () async {
      expect(await filesAfterBackups(AppProvider()), {
        ...before.skip(1),
        autoBackupFileName(DateTime(2026, 12, 7)),
      });
    });

    test('the shared provider of the checks leaves the folder', () async {
      expect(await filesAfterBackups(DeviceCheckProvider()), before);
    });
  });
}
