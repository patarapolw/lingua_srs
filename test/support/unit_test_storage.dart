import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'library_files.dart';
import 'secret_storage_mock.dart';
import 'sync_state_file.dart';

/// The setup tests of app state share: the secret storage mock, and a
/// temporary directory where lessons' Markdown, the library and the sync
/// state are saved, removed after the file's tests (the library and the sync
/// state before each test).
void setUpUnitTestStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final markdownStorageDirectory = Directory.systemTemp.createTempSync(
    'lingua_srs_markdown_test_',
  );
  setUp(() async {
    setUpSecretStorage();
    deleteSyncStateFile(markdownStorageDirectory);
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
