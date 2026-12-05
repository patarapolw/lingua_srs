import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where StorageService keeps lessons, shared vocab and sentences: files of
/// their own (LibraryStore, #386), moved there from the preferences that
/// held them before. The store itself is tested in library_store_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_library_storage_test_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return storageDirectory.path;
          }
          throw MissingPluginException('Unexpected method: ${call.method}');
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    StorageService.libraryInPreferencesForTesting = false;
    await storageDirectory.delete(recursive: true);
  });

  File libraryFile(String key) => File(
    '${storageDirectory.path}/${LibraryStore.folderName}/'
    '${LibraryStore.fileName(key)}',
  );

  Lesson lesson(String id, String title) => Lesson(
    id: id,
    title: title,
    targetLanguage: 'ko',
    vocabularies: [
      VocabItem(id: 'pear', targetWord: '배', translation: 'pear', pos: 'noun')
        ..notes = 'a fruit',
    ],
  );

  test('lessons, shared vocab and sentences are saved to files', () async {
    SharedPreferences.setMockInitialValues({});

    await StorageService.saveLessons([lesson('l1', 'One')]);
    await StorageService.saveSentences([
      Sentence(id: 's1', targetText: '배', translationText: 'pear'),
    ]);

    for (final key in LibraryStore.keys) {
      expect(libraryFile(key).existsSync(), isTrue, reason: key);
    }
    final prefs = await SharedPreferences.getInstance();
    for (final key in LibraryStore.keys) {
      expect(prefs.containsKey(key), isFalse, reason: key);
    }
    final shared = jsonDecode(
      libraryFile(LibraryStore.sharedVocabKey).readAsStringSync(),
    ) as Map;
    expect(shared.keys, ['pear']);

    final lessons = await StorageService.loadLessons();
    expect(lessons.single.title, 'One');
    expect(lessons.single.vocabularies.single.notes, 'a fruit');
    expect((await StorageService.loadSentences()).single.targetText, '배');
  });

  test('lessons and sentences in preferences move to the files', () async {
    final lessons = jsonEncode([lesson('l1', 'One').toJson()]);
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: lessons,
      LibraryStore.sentencesKey: jsonEncode([
        Sentence(id: 's1', targetText: '배', translationText: 'pear').toJson(),
      ]),
    });

    expect((await StorageService.loadLessons()).single.title, 'One');
    expect((await StorageService.loadSentences()).single.id, 's1');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
    expect(libraryFile(LibraryStore.lessonsKey).readAsStringSync(), lessons);
    // Loaded again, from the files.
    expect((await StorageService.loadLessons()).single.title, 'One');
    expect((await StorageService.loadSentences()).single.id, 's1');
  });

  test('lessons in a preference that cannot be decoded load as none and '
      'stay', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: '[{"id": "l1"',
    });

    expect(await StorageService.loadLessons(), isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LibraryStore.lessonsKey), '[{"id": "l1"');
    expect(libraryFile(LibraryStore.lessonsKey).existsSync(), isFalse);
  });

  test('in preferences, as on the web, nothing is written to files', () async {
    SharedPreferences.setMockInitialValues({});
    StorageService.libraryInPreferencesForTesting = true;

    await StorageService.saveLessons([lesson('l1', 'One')]);
    await StorageService.saveSentences([]);

    final prefs = await SharedPreferences.getInstance();
    for (final key in LibraryStore.keys) {
      expect(prefs.containsKey(key), isTrue, reason: key);
    }
    expect(
      Directory('${storageDirectory.path}/${LibraryStore.folderName}')
          .existsSync(),
      isFalse,
    );
    expect((await StorageService.loadLessons()).single.title, 'One');
  });

  group('the Windows migration from the old data folder', () {
    final legacyLessons = jsonEncode([
      Lesson(id: 'old', title: 'Old', targetLanguage: 'ko').toJson(),
    ]);
    final legacyStore = {
      'flutter.${LibraryStore.lessonsKey}': legacyLessons,
      'flutter.${LibraryStore.sentencesKey}': '[]',
      'flutter.lingua_srs_autoplay': false,
    };

    test('writes the old lessons and sentences to the files', () async {
      SharedPreferences.setMockInitialValues({});

      await StorageService.migrateLegacyWindowsStoreForTesting(legacyStore);

      expect(
        libraryFile(LibraryStore.lessonsKey).readAsStringSync(),
        legacyLessons,
      );
      expect(libraryFile(LibraryStore.sentencesKey).readAsStringSync(), '[]');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
      expect(prefs.getBool('lingua_srs_autoplay'), isFalse);
      expect(
        prefs.getBool('lingua_srs_windows_legacy_migration_complete'),
        isTrue,
      );
      expect((await StorageService.loadLessons()).single.title, 'Old');
    });

    test('keeps a library already in the files', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.saveLessons([lesson('l1', 'Current')]);

      await StorageService.migrateLegacyWindowsStoreForTesting(legacyStore);

      expect((await StorageService.loadLessons()).single.title, 'Current');
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool('lingua_srs_windows_legacy_migration_complete'),
        isTrue,
      );
    });

    test('keeps a library still in the preferences', () async {
      SharedPreferences.setMockInitialValues({
        LibraryStore.lessonsKey: jsonEncode([lesson('l1', 'Current').toJson()]),
      });

      await StorageService.migrateLegacyWindowsStoreForTesting(legacyStore);

      expect((await StorageService.loadLessons()).single.title, 'Current');
    });
  });
}
