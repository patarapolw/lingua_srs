// Runs in a browser: `flutter test --platform chrome
// test/services/storage/library_store_web_test.dart`. The VM run skips it.
@TestOn('browser')
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/storage/web_library_records.dart';
import 'package:lingua_srs/services/study/srs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The library's database on the web: its records straight in the
/// browser's IndexedDB (#486). Its logic is tested on the VM, with
/// sembast's memory factory, in library_store_test.dart.
void main() {
  var databases = 0;
  late String name;

  setUp(() => name = 'lingua_srs_library_test_${databases++}');

  tearDown(() async {
    await LibraryStore.closeForTesting();
    await deleteIndexedDbLibraryRecords(name);
  });

  Future<LibraryStore> store() async =>
      LibraryStore.inIndexedDb(await SharedPreferences.getInstance(), name);

  final lessons = [
    {
      'id': 'l1',
      'title': 'One',
      'vocabularies': [
        {'id': 'v1', 'targetWord': '사과'},
      ],
    },
  ];

  test('the app opens the database in IndexedDB on the web', () async {
    SharedPreferences.setMockInitialValues({});
    StorageService.libraryInPreferencesForTesting = false;

    expect(kIsWeb, isTrue);
    expect((await StorageService.openLibraryStore()).inDatabase, isTrue);
  });

  test('what is saved is there after the database is opened again, and the '
      'preference it was in is gone', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.sentencesKey: '[{"id":"s1"}]',
    });

    expect(await (await store()).read(LibraryStore.sentencesKey), [
      {'id': 's1'},
    ]);
    await (await store()).write(LibraryStore.lessonsKey, lessons);
    await LibraryStore.closeForTesting();

    final s = await store();
    expect(await s.read(LibraryStore.lessonsKey), lessons);
    expect(await s.readRaw(LibraryStore.sentencesKey), '[{"id":"s1"}]');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
  });

  test('a save changing one word, and a removal, are kept', () async {
    SharedPreferences.setMockInitialValues({});
    await (await store()).write(LibraryStore.lessonsKey, lessons);
    final reviewed = [
      {
        ...lessons[0],
        'vocabularies': [
          {'id': 'v1', 'targetWord': '사과', 'card': 1},
        ],
      },
    ];

    await (await store()).write(LibraryStore.lessonsKey, reviewed);
    await (await store()).write(LibraryStore.sentencesKey, ['a']);
    await (await store()).remove(LibraryStore.sentencesKey);
    await LibraryStore.closeForTesting();

    expect(await (await store()).read(LibraryStore.lessonsKey), reviewed);
    expect(await (await store()).read(LibraryStore.sentencesKey), isNull);
  });

  test('a save long enough to let frames in is kept: the frames come '
      'between records, not inside the transaction', () async {
    // With sembast_web, tried first, the browser ended its IndexedDB
    // transaction while a frame was let in, and the save never finished.
    SharedPreferences.setMockInitialValues({});
    List<Object?> big(int reviewed) => [
      for (var i = 0; i < 20; i++)
        {
          'id': 'l$i',
          'vocabularies': [
            for (var j = 0; j < 300; j++)
              {
                'id': 'v$i-$j',
                'targetWord': 'w$j',
                'card': i == reviewed ? 1 : 0,
              },
          ],
        },
    ];
    await (await store()).write(LibraryStore.lessonsKey, big(-1));

    await (await store())
        .write(LibraryStore.lessonsKey, big(3))
        .timeout(const Duration(seconds: 20));
    await LibraryStore.closeForTesting();

    expect(await (await store()).read(LibraryStore.lessonsKey), big(3));
  });

  test(
    'a review saves the reviewed word alone, as off the web (#484)',
    () async {
      SharedPreferences.setMockInitialValues({});
      StorageService.libraryInPreferencesForTesting = false;
      addTearDown(() async {
        await LibraryStore.closeForTesting();
        await deleteIndexedDbLibraryRecords(LibraryStore.webDatabaseName);
      });
      VocabItem word(String id) =>
          VocabItem(id: id, targetWord: id, translation: id, pos: 'noun');
      final library = [
        Lesson(
          id: 'l1',
          title: 'One',
          targetLanguage: 'ko',
          vocabularies: [word('a'), word('b')],
        ),
      ];
      await StorageService.saveLessons(library);
      final [a, b] = library[0].vocabularies;
      SrsService.processReview(a.cardTargetToNative, SrsRating.good);
      b.notes = 'not saved by a review of a';

      await StorageService.saveWords(library, ['a']);
      await LibraryStore.closeForTesting();

      final [loaded] = await StorageService.loadLessons();
      final [loadedA, loadedB] = loaded.vocabularies;
      expect(loadedA.cardTargetToNative.repetitions, 1);
      expect(loadedB.notes, isEmpty, reason: 'only a was saved');
    },
  );
}
