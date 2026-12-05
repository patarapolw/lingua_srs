import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';

/// Removes the library's files (LibraryStore) from [directory], the app
/// support folder a test file's path_provider mock returns. Preferences
/// start again in every test, but a folder shared by a file's tests keeps
/// the lessons and sentences from one test to the next, and a file wins over
/// the preferences a test starts with, unless it is removed in `setUp`.
void deleteLibraryFiles(Directory directory) {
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
/// the file, as on the web, instead of their files. For widget tests: a file
/// is written off the UI isolate, so a save awaited in the fake-async zone
/// never finishes, and one still under way when the test ends races the
/// removal of its temporary folder. The files are tested in
/// `test/services/storage/`.
void keepLibraryInPreferences() {
  setUp(() => StorageService.libraryInPreferencesForTesting = true);
  tearDown(() => StorageService.libraryInPreferencesForTesting = false);
}
