import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where StorageService keeps lessons, shared vocab, sentences and AI chats:
/// a database of their own (LibraryStore, #386 and #477), moved there from
/// the
/// preferences that held them before. The store itself is tested in library_store_test.dart.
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
    StorageService.resetAiDiscussionsUnreadableForTesting();
    await LibraryStore.closeForTesting();
    await storageDirectory.delete(recursive: true);
  });

  File database() => File(
    '${storageDirectory.path}/${LibraryStore.folderName}/'
    '${LibraryStore.databaseName}',
  );

  /// What the library store holds for [key], as JSON. With the preference
  /// gone, this is what the database holds.
  Future<Object?> saved(String key) async {
    final raw = await (await StorageService.openLibraryStore()).readRaw(key);
    return raw == null ? null : jsonDecode(raw);
  }

  Lesson lesson(String id, String title) => Lesson(
    id: id,
    title: title,
    targetLanguage: 'ko',
    vocabularies: [
      VocabItem(id: 'pear', targetWord: '배', translation: 'pear', pos: 'noun')
        ..notes = 'a fruit',
    ],
  );

  test('lessons, shared vocab, sentences and AI chats are saved to the '
      'database', () async {
    SharedPreferences.setMockInitialValues({});

    await StorageService.saveLessons([lesson('l1', 'One')]);
    await StorageService.saveSentences([
      Sentence(id: 's1', targetText: '배', translationText: 'pear'),
    ]);
    await StorageService.saveAiDiscussions({
      'pear:no-sentence': [
        AiDiscussionMessage(role: 'user', content: 'What is 배?'),
      ],
    });

    expect(database().existsSync(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    for (final key in LibraryStore.keys) {
      expect(prefs.containsKey(key), isFalse, reason: key);
      expect(await saved(key), isNotNull, reason: key);
    }
    final shared = await saved(LibraryStore.sharedVocabKey) as Map;
    expect(shared.keys, ['pear']);

    final lessons = await StorageService.loadLessons();
    expect(lessons.single.title, 'One');
    expect(lessons.single.vocabularies.single.notes, 'a fruit');
    expect((await StorageService.loadSentences()).single.targetText, '배');
    final chats = await StorageService.loadAiDiscussions();
    expect(chats.keys, ['pear:no-sentence']);
    expect(chats['pear:no-sentence']!.single.content, 'What is 배?');
  });

  test('AI chats in their preference move to the database (#477)', () async {
    final chats = {
      'pear:no-sentence': [
        {'role': 'user', 'content': 'What is 배?'},
        {'role': 'assistant', 'content': 'A pear.'},
      ],
    };
    SharedPreferences.setMockInitialValues({
      LibraryStore.aiDiscussionsKey: jsonEncode(chats),
    });

    final loaded = await StorageService.loadAiDiscussions();
    expect(
      [for (final m in loaded['pear:no-sentence']!) m.content],
      ['What is 배?', 'A pear.'],
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.aiDiscussionsKey), isFalse);
    expect(await saved(LibraryStore.aiDiscussionsKey), chats);
    // Loaded again, from the database.
    await LibraryStore.closeForTesting();
    expect(
      (await StorageService.loadAiDiscussions())['pear:no-sentence'],
      hasLength(2),
    );
  });

  test('AI chats in a preference that cannot be decoded load as none, are '
      'not saved over, and stay (#477)', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.aiDiscussionsKey: '{"pear": [',
    });

    expect(await StorageService.loadAiDiscussions(), isEmpty);
    expect(StorageService.aiDiscussionsUnreadable, isTrue);

    await StorageService.saveAiDiscussions({
      'new:no-sentence': [AiDiscussionMessage(role: 'user', content: 'q')],
    });
    await StorageService.librarySaved();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LibraryStore.aiDiscussionsKey), '{"pear": [');
    // Reading opened the database, but no chat was written to it.
    expect(
      database().existsSync() ? database().readAsStringSync() : '',
      isNot(contains('new:no-sentence')),
    );
  });

  test('AI chats load as none and are not saved while the database does '
      'not open, and save again once they load (#477)', () async {
    final chats = {
      'pear:no-sentence': [
        {'role': 'user', 'content': 'What is 배?'},
      ],
    };
    SharedPreferences.setMockInitialValues({});
    await (await StorageService.openLibraryStore()).write(
      LibraryStore.aiDiscussionsKey,
      chats,
    );
    await LibraryStore.closeForTesting();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pathProviderChannel,
      (call) async => throw PlatformException(code: 'unavailable'),
    );

    expect(await StorageService.loadAiDiscussions(), isEmpty);
    expect(StorageService.aiDiscussionsUnreadable, isTrue);
    // Nothing is written: the save would fail to open the database too, but
    // it is not even tried.
    await StorageService.saveAiDiscussions({});

    messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return storageDirectory.path;
      }
      throw MissingPluginException('Unexpected method: ${call.method}');
    });
    final loaded = await StorageService.loadAiDiscussions();
    expect(loaded.keys, ['pear:no-sentence']);
    expect(StorageService.aiDiscussionsUnreadable, isFalse);

    await StorageService.saveAiDiscussions({
      ...loaded,
      'apple:no-sentence': [AiDiscussionMessage(role: 'user', content: 'q')],
    });
    await StorageService.librarySaved();
    expect((await saved(LibraryStore.aiDiscussionsKey) as Map).keys, {
      'pear:no-sentence',
      'apple:no-sentence',
    });
  });

  test('lessons and sentences in preferences move to the database', () async {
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
    expect(await saved(LibraryStore.lessonsKey), jsonDecode(lessons));
    // Loaded again, from the database.
    await LibraryStore.closeForTesting();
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
    // Nothing went to the database: the next start reads the preference
    // again.
    expect(await StorageService.loadLessons(), isEmpty);
    expect(prefs.getString(LibraryStore.lessonsKey), '[{"id": "l1"');
  });

  test(
    'in preferences, as on the web, nothing is written to the database',
    () async {
      SharedPreferences.setMockInitialValues({});
      StorageService.libraryInPreferencesForTesting = true;

      await StorageService.saveLessons([lesson('l1', 'One')]);
      await StorageService.saveSentences([]);
      await StorageService.saveAiDiscussions({});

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
    },
  );

  group('the Windows migration from the old data folder', () {
    final legacyLessons = jsonEncode([
      Lesson(id: 'old', title: 'Old', targetLanguage: 'ko').toJson(),
    ]);
    final legacyStore = {
      'flutter.${LibraryStore.lessonsKey}': legacyLessons,
      'flutter.${LibraryStore.sentencesKey}': '[]',
      'flutter.lingua_srs_autoplay': false,
    };

    test('writes the old lessons and sentences to the database', () async {
      SharedPreferences.setMockInitialValues({});

      await StorageService.migrateLegacyWindowsStoreForTesting(legacyStore);

      expect(await saved(LibraryStore.lessonsKey), jsonDecode(legacyLessons));
      expect(await saved(LibraryStore.sentencesKey), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
      expect(prefs.getBool('lingua_srs_autoplay'), isFalse);
      expect(
        prefs.getBool('lingua_srs_windows_legacy_migration_complete'),
        isTrue,
      );
      expect((await StorageService.loadLessons()).single.title, 'Old');
    });

    test('keeps a library already in the database', () async {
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

  group('saves encoded in slices (#393)', () {
    Lesson withWords(String id, List<String> words) => Lesson(
      id: id,
      title: id,
      targetLanguage: 'ko',
      vocabularies: [
        for (final word in words)
          VocabItem(id: word, targetWord: word, translation: word, pos: 'noun'),
      ],
    );

    List<String> savedWords(Object? lessons, String id) => [
      for (final word
          in ((lessons as List).firstWhere(
                (lesson) => (lesson as Map)['id'] == id,
              ) as Map)['vocabularies']
              as List)
        (word as Map)['id'] as String,
    ];

    test(
      'each lesson\'s text is saved, and saved again when it changes',
      () async {
        // The files are written side by side (#345).
        SharedPreferences.setMockInitialValues({});
        Lesson withText(String id, String text) =>
            lesson(id, id)..markdownContent = text;
        Future<Map<String, String>> loadedTexts() async => {
          for (final lesson in await StorageService.loadLessons())
            lesson.id: lesson.markdownContent,
        };

        await StorageService.saveLessons([
          for (var i = 0; i < 5; i++) withText('l$i', '# Lesson $i'),
        ]);
        expect(await loadedTexts(), {
          for (var i = 0; i < 5; i++) 'l$i': '# Lesson $i',
        });

        await StorageService.saveLessons([
          for (var i = 0; i < 5; i++)
            withText('l$i', i.isEven ? '# Lesson $i, again' : '# Lesson $i'),
        ]);
        expect(await loadedTexts(), {
          for (var i = 0; i < 5; i++)
            'l$i': i.isEven ? '# Lesson $i, again' : '# Lesson $i',
        });
      },
    );

    test('saves made one after another land in that order', () async {
      SharedPreferences.setMockInitialValues({});

      final first = StorageService.saveLessons([
        withWords('l1', ['a', 'b']),
      ]);
      final second = StorageService.saveLessons([
        withWords('l1', ['a']),
      ]);
      final third = StorageService.saveSentences([
        Sentence(id: 's1', targetText: '1', translationText: '1'),
      ]);
      final fourth = StorageService.saveSentences([]);
      await Future.wait([first, second, third, fourth]);

      expect(savedWords(await saved(LibraryStore.lessonsKey), 'l1'), ['a']);
      expect(await saved(LibraryStore.sentencesKey), isEmpty);
      expect((await saved(LibraryStore.sharedVocabKey) as Map).keys, ['a']);
    });

    test(
      'which words each lesson holds is taken when the save starts',
      () async {
        SharedPreferences.setMockInitialValues({});
        final from = withWords('from', ['moved', 'stays']);
        final to = withWords('to', ['other']);

        final saving = StorageService.saveLessons([from, to]);
        // Moved before the save has encoded anything.
        final moved = from.vocabularies.removeAt(0);
        to.vocabularies.add(moved);
        await saving;

        final lessons = await saved(LibraryStore.lessonsKey);
        expect(savedWords(lessons, 'from'), ['moved', 'stays']);
        expect(savedWords(lessons, 'to'), ['other']);

        await StorageService.saveLessons([from, to]);
        final after = await saved(LibraryStore.lessonsKey);
        expect(savedWords(after, 'from'), ['stays']);
        expect(savedWords(after, 'to'), ['other', 'moved']);
      },
    );

    test('librarySaved waits for the saves started so far', () async {
      SharedPreferences.setMockInitialValues({});

      unawaited(
        StorageService.saveLessons([
          withWords('l1', ['a']),
        ]),
      );
      unawaited(
        StorageService.saveSentences([
          Sentence(id: 's1', targetText: '1', translationText: '1'),
        ]),
      );
      await StorageService.librarySaved();

      expect(savedWords(await saved(LibraryStore.lessonsKey), 'l1'), ['a']);
      expect(await saved(LibraryStore.sentencesKey), hasLength(1));
    });

    test('the text saved is what jsonEncode gives', () async {
      SharedPreferences.setMockInitialValues({});
      StorageService.libraryInPreferencesForTesting = true;
      final lessons = [
        withWords('l1', ['a', 'b']),
        withWords('l2', []),
      ];

      await StorageService.saveLessons(lessons);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(LibraryStore.lessonsKey),
        jsonEncode(lessons.map((lesson) => lesson.toJson()).toList()),
      );
    });
  });
}
