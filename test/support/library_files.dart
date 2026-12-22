import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';

/// Closes the library's database (LibraryStore) and removes its folder from
/// [directory], the app support folder a test file's path_provider mock
/// returns. Preferences start again in every test, but a folder shared by
/// a file's tests keeps the lessons and sentences from one test to the
/// next, and the database wins over the preferences a test starts with,
/// unless it is removed in `setUp`. StorageService forgets what it saved
/// there, so the next test's first review saves in full (#484).
Future<void> deleteLibraryFiles(Directory directory) async {
  await LibraryStore.closeForTesting();
  // What the last test saved is gone: its reviews must save in full.
  StorageService.forgetSavedLessons();
  final folder = Directory(
    '${directory.path}${Platform.pathSeparator}${LibraryStore.folderName}',
  );
  if (folder.existsSync()) folder.deleteSync(recursive: true);
}

/// What is saved under [key] (LibraryStore.lessonsKey and the like),
/// decoded: from its file, or from the preference in tests that keep the
/// library there.
Future<Object?> savedLibrary(String key) async =>
    (await StorageService.openLibraryStore()).read(key);

/// Keeps lessons, shared vocab and sentences in preferences for the tests of
/// the file, as on the web, instead of their database, and the review and
/// question logs instead of their files. For widget tests: the database and the log are
/// written in a background isolate, so a save awaited in the fake-async zone
/// never finishes, and one still under way when the test ends races the
/// removal of its temporary folder. The database is tested in
/// `test/services/storage/`, the logs' files in `test/services/study/` and
/// `test/services/ai/`.
void keepLibraryInPreferences() {
  setUp(() {
    StorageService.libraryInPreferencesForTesting = true;
    StorageService.reviewLogInPreferencesForTesting = true;
    StorageService.questionLogInPreferencesForTesting = true;
  });
  tearDown(() {
    StorageService.libraryInPreferencesForTesting = false;
    StorageService.reviewLogInPreferencesForTesting = false;
    StorageService.questionLogInPreferencesForTesting = false;
  });
}
