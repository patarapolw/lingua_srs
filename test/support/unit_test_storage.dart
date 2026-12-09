import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/backup_schedule.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/study/review_log_store.dart';

import 'library_files.dart';
import 'secret_storage_mock.dart';
import 'sync_state_file.dart';

/// The setup tests of app state share: the secret storage mock, and a
/// temporary directory where lessons' Markdown, the library, the sync state
/// and the review log are saved, removed after the file's tests (the library,
/// the sync state and the review log before each test).
void setUpUnitTestStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final markdownStorageDirectory = Directory.systemTemp.createTempSync(
    'lingua_srs_markdown_test_',
  );
  setUp(() async {
    setUpSecretStorage();
    // The backup state is read once and kept; each test starts without it.
    BackupSchedule.resetForTesting();
    // Chats a test could not read are saved again in the next, as after a
    // restart.
    StorageService.resetAiDiscussionsUnreadableForTesting();
    deleteSyncStateFile(markdownStorageDirectory);
    final reviewLog = File(
      '${markdownStorageDirectory.path}${Platform.pathSeparator}'
      '${ReviewLogStore.fileName}',
    );
    if (reviewLog.existsSync()) reviewLog.deleteSync();
    await deleteLibraryFiles(markdownStorageDirectory);
  });
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(pathProviderChannel, (call) async {
        if (call.method == 'getApplicationSupportDirectory') {
          return markdownStorageDirectory.path;
        }
        throw MissingPluginException('Unexpected method: ${call.method}');
      });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await markdownStorageDirectory.delete(recursive: true);
  });
}
