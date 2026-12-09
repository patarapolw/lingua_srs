import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _word(String id, String target) => {
  'id': id,
  'targetWord': target,
  'card': {'repetitions': 0},
};

List<Map<String, Object?>> _lessons() => [
  {
    'id': 'l1',
    'title': 'First',
    'vocabularies': [_word('v1', '사과'), _word('v2', '배')],
  },
  {
    'id': 'l2',
    'title': 'Second',
    'vocabularies': [_word('v3', '물'), _word('v1', '사과')],
  },
  {'id': 'l3', 'title': 'Empty', 'vocabularies': <Object?>[]},
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;

  setUp(() {
    directory = Directory.systemTemp.createTempSync(
      'lingua_srs_library_store_test_',
    );
  });

  tearDown(() async {
    await LibraryStore.closeForTesting();
    await directory.delete(recursive: true);
  });

  File database() => File(
    '${directory.path}${Platform.pathSeparator}${LibraryStore.databaseName}',
  );

  int lines() => database().readAsLinesSync().length;

  Future<LibraryStore> store() async => LibraryStore.inDirectory(
    await SharedPreferences.getInstance(),
    directory,
  );

  test('saves to the database and loads back the same', () async {
    SharedPreferences.setMockInitialValues({});

    await (await store()).write(LibraryStore.lessonsKey, _lessons());

    expect(database().existsSync(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());
    expect(
      jsonDecode((await (await store()).readRaw(LibraryStore.lessonsKey))!),
      _lessons(),
    );
  });

  test('what is saved is there after the database is opened again', () async {
    SharedPreferences.setMockInitialValues({});
    await (await store()).write(LibraryStore.lessonsKey, _lessons());
    await (await store()).write(LibraryStore.sentencesKey, [
      {'id': 's1'},
    ]);

    await LibraryStore.closeForTesting();

    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());
    expect(await (await store()).read(LibraryStore.sentencesKey), [
      {'id': 's1'},
    ]);
  });

  test('keys are kept apart', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await s.write(LibraryStore.lessonsKey, _lessons());
    await s.write(LibraryStore.sentencesKey, [
      {'id': 's1', 'targetText': '안녕'},
    ]);
    await s.write(LibraryStore.sharedVocabKey, {
      'v1': {'notes': 'a fruit'},
    });
    await s.write(LibraryStore.aiDiscussionsKey, {
      'v1:no-sentence': [
        {'role': 'user', 'content': 'q'},
      ],
    });

    expect(await s.read(LibraryStore.lessonsKey), _lessons());
    expect(await s.read(LibraryStore.sentencesKey), [
      {'id': 's1', 'targetText': '안녕'},
    ]);
    expect(await s.read(LibraryStore.sharedVocabKey), {
      'v1': {'notes': 'a fruit'},
    });
    expect(await s.read(LibraryStore.aiDiscussionsKey), {
      'v1:no-sentence': [
        {'role': 'user', 'content': 'q'},
      ],
    });
  });

  test('nothing saved reads as null, an empty list as an empty list', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    expect(await s.read(LibraryStore.sentencesKey), isNull);
    expect(await s.readRaw(LibraryStore.sentencesKey), isNull);

    await s.write(LibraryStore.sentencesKey, []);
    expect(await s.read(LibraryStore.sentencesKey), isEmpty);
    expect(await s.readRaw(LibraryStore.sentencesKey), '[]');
  });

  test('a save writes only the records that changed', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();
    await s.write(LibraryStore.lessonsKey, _lessons());
    final before = lines();

    await s.write(LibraryStore.lessonsKey, _lessons());
    expect(lines(), before, reason: 'nothing changed');

    final reviewed = _lessons();
    ((reviewed[1]['vocabularies'] as List)[0] as Map)['card'] = {
      'repetitions': 1,
    };
    await s.write(LibraryStore.lessonsKey, reviewed);

    expect(lines(), before + 1, reason: 'one word changed');
    expect(await s.read(LibraryStore.lessonsKey), reviewed);
  });

  group('patchWords (#484)', () {
    final keys = LibraryStore.lessonRecordKeys(['l1', 'l2', 'l3']);
    String wordKey(int lesson, int index) =>
        LibraryStore.lessonWordKey(keys[lesson], index);

    Future<LibraryStore> saved() async {
      final s = await store();
      await s.write(LibraryStore.lessonsKey, _lessons());
      await s.write(LibraryStore.sharedVocabKey, {
        'v1': {'card': 0},
        'v2': {'card': 0},
      });
      return s;
    }

    Map<String, Object?> reviewed(String id, String target) =>
        _word(id, target)..['card'] = {'repetitions': 1};

    test('writes the records given and no others', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await saved();
      final before = lines();

      final patched = await s.patchWords(
        sharedVocab: {
          'v1': {'card': 1},
        },
        lessonWords: {
          wordKey(0, 0): reviewed('v1', '사과'),
          wordKey(1, 1): reviewed('v1', '사과'),
        },
      );

      expect(patched, isTrue);
      expect(lines(), before + 3);
      final lessons = _lessons();
      (lessons[0]['vocabularies'] as List)[0] = reviewed('v1', '사과');
      (lessons[1]['vocabularies'] as List)[1] = reviewed('v1', '사과');
      expect(await s.read(LibraryStore.lessonsKey), lessons);
      expect(await s.read(LibraryStore.sharedVocabKey), {
        'v1': {'card': 1},
        'v2': {'card': 0},
      });
    });

    test('writes nothing for records that did not change', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await saved();
      final before = lines();

      expect(
        await s.patchWords(
          sharedVocab: {
            'v2': {'card': 0},
          },
          lessonWords: {wordKey(0, 1): _word('v2', '배')},
        ),
        isTrue,
      );
      expect(lines(), before);
    });

    test('the keys are those a full save gives lessons, even with ids that '
        'come again or are missing', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await store();
      final lessons = [
        {
          'id': 'same',
          'vocabularies': [_word('v1', 'a')],
        },
        {
          'id': 'same',
          'vocabularies': [_word('v1', 'a')],
        },
        {
          'vocabularies': [_word('v1', 'a')],
        },
      ];
      await s.write(LibraryStore.lessonsKey, lessons);
      await s.write(LibraryStore.sharedVocabKey, {'v1': <String, Object?>{}});

      final keys = LibraryStore.lessonRecordKeys(['same', 'same', null]);
      expect(
        await s.patchWords(
          sharedVocab: {'v1': <String, Object?>{}},
          lessonWords: {
            for (final key in keys)
              LibraryStore.lessonWordKey(key, 0): reviewed('v1', 'a'),
          },
        ),
        isTrue,
      );
      expect(await s.read(LibraryStore.lessonsKey), [
        for (final lesson in lessons)
          {
            ...lesson,
            'vocabularies': [reviewed('v1', 'a')],
          },
      ]);
    });

    test('a record that is not there, or holds another word, writes '
        'nothing', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await saved();
      final before = lines();
      final good = {wordKey(0, 0): reviewed('v1', '사과')};

      for (final (shared, words) in [
        // Another word at that place.
        (
          {
            'v1': {'card': 1},
          },
          {...good, wordKey(0, 1): reviewed('v1', '사과')},
        ),
        // A place past the end of the lesson.
        (
          {
            'v1': {'card': 1},
          },
          {...good, wordKey(2, 0): reviewed('v1', '사과')},
        ),
        // A word with no shared record.
        (
          {
            'v1': {'card': 1},
            'v3': {'card': 1},
          },
          {...good, wordKey(1, 0): reviewed('v3', '물')},
        ),
      ]) {
        expect(
          await s.patchWords(sharedVocab: shared, lessonWords: words),
          isFalse,
        );
      }

      expect(lines(), before);
      expect(await s.read(LibraryStore.lessonsKey), _lessons());
    });

    test('nothing saved yet, or in preferences, writes nothing', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await store();
      await s.write(LibraryStore.lessonsKey, _lessons());

      expect(
        await s.patchWords(
          sharedVocab: {
            'v1': {'card': 1},
          },
          lessonWords: {wordKey(0, 0): reviewed('v1', '사과')},
        ),
        isFalse,
        reason: 'no shared vocab saved',
      );
      expect(await s.read(LibraryStore.lessonsKey), _lessons());

      final inPreferences = LibraryStore.inPreferences(
        await SharedPreferences.getInstance(),
      );
      expect(
        await inPreferences.patchWords(sharedVocab: {}, lessonWords: {}),
        isFalse,
      );
    });
  });

  test('adding a sentence writes that sentence alone', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();
    final sentences = [
      for (var i = 0; i < 20; i++) {'id': 's$i', 'targetText': '$i'},
    ];
    await s.write(LibraryStore.sentencesKey, sentences);
    final before = lines();

    await s.write(LibraryStore.sentencesKey, [
      ...sentences,
      {'id': 'new', 'targetText': 'new'},
    ]);

    expect(lines(), before + 1);
  });

  test('a reply added to one AI chat writes that chat alone (#477)', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();
    Map<String, Object?> message(String content) => {
      'role': 'user',
      'content': content,
    };
    final chats = {
      for (var i = 0; i < 20; i++) 'v$i:no-sentence': [message('q$i')],
    };
    await s.write(LibraryStore.aiDiscussionsKey, chats);
    final before = lines();

    final replied = {
      ...chats,
      'v3:no-sentence': [message('q3'), message('a3')],
    };
    await s.write(LibraryStore.aiDiscussionsKey, replied);
    expect(lines(), before + 1, reason: 'one chat changed');

    final removed = Map.of(replied)..remove('v5:no-sentence');
    await s.write(LibraryStore.aiDiscussionsKey, removed);
    expect(lines(), before + 2, reason: 'one chat removed');
    expect(await s.read(LibraryStore.aiDiscussionsKey), removed);
  });

  test('AI chats that are not a map of lists are not saved', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await expectLater(
      s.write(LibraryStore.aiDiscussionsKey, ['not', 'a', 'map']),
      throwsFormatException,
    );
    await expectLater(
      s.write(LibraryStore.aiDiscussionsKey, {'v1': 'not a list'}),
      throwsFormatException,
    );
    expect(await s.read(LibraryStore.aiDiscussionsKey), isNull);
  });

  test('a lesson removed takes its words along', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();
    await s.write(LibraryStore.lessonsKey, _lessons());

    await s.write(LibraryStore.lessonsKey, [_lessons()[2]]);
    expect(await s.read(LibraryStore.lessonsKey), [_lessons()[2]]);

    // Back with fewer words than before: none of the old ones come back.
    final again = _lessons()[0]..['vocabularies'] = [_word('v9', '감')];
    await s.write(LibraryStore.lessonsKey, [again]);
    expect(await s.read(LibraryStore.lessonsKey), [again]);
  });

  test('keeps the order, ids that come twice and elements without an '
      'id', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();
    final sentences = [
      {'id': 'b', 'n': 1},
      {'id': 'a', 'n': 2},
      {'id': 'b', 'n': 3},
      {'n': 4},
      {'id': 'b#2', 'n': 5},
    ];

    await s.write(LibraryStore.sentencesKey, sentences);
    expect(await s.read(LibraryStore.sentencesKey), sentences);

    final moved = [sentences[4], sentences[0], sentences[2]];
    await s.write(LibraryStore.sentencesKey, moved);
    expect(await s.read(LibraryStore.sentencesKey), moved);
  });

  test('saves made at once land in order', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await Future.wait([
      for (var count = 1; count <= 5; count++)
        s.write(LibraryStore.sentencesKey, [
          for (var i = 0; i < count; i++) {'id': 's$i'},
        ]),
    ]);

    expect(await s.read(LibraryStore.sentencesKey), hasLength(5));
  });

  test('a read sees a save asked for before it', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    final saving = s.write(LibraryStore.lessonsKey, _lessons());
    final read = s.read(LibraryStore.lessonsKey);

    expect(await read, _lessons());
    await saving;
  });

  test('moves a value in the preference to the database', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: jsonEncode(_lessons()),
    });

    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
    await LibraryStore.closeForTesting();
    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());
  });

  test('the database wins over a preference left beside it, which '
      'goes', () async {
    SharedPreferences.setMockInitialValues({});
    await (await store()).write(LibraryStore.sentencesKey, [
      {'id': 'new'},
    ]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(LibraryStore.sentencesKey, jsonEncode(['old']));

    expect(await (await store()).read(LibraryStore.sentencesKey), [
      {'id': 'new'},
    ]);
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
  });

  test('a preference that cannot be decoded is kept, and nothing '
      'written', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: '[{"id": "l1", "ti',
    });

    await expectLater(
      (await store()).read(LibraryStore.lessonsKey),
      throwsFormatException,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LibraryStore.lessonsKey), '[{"id": "l1", "ti');
    // The next start tries again, and fails the same way; a backup still
    // takes the text as it is.
    await expectLater(
      (await store()).read(LibraryStore.lessonsKey),
      throwsFormatException,
    );
    expect(
      await (await store()).readRaw(LibraryStore.lessonsKey),
      '[{"id": "l1", "ti',
    );
  });

  test('an empty preference reads as nothing and goes', () async {
    SharedPreferences.setMockInitialValues({LibraryStore.sentencesKey: ''});

    expect(await (await store()).read(LibraryStore.sentencesKey), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
    expect(await (await store()).read(LibraryStore.sentencesKey), isNull);
  });

  test('moves the file an earlier build of #386 kept', () async {
    SharedPreferences.setMockInitialValues({});
    final legacy = File('${directory.path}/lessons.json')
      ..writeAsStringSync(jsonEncode(_lessons()));

    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());

    expect(legacy.existsSync(), isFalse);
    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());
  });

  test('a save cut off partway leaves the saves before it', () async {
    SharedPreferences.setMockInitialValues({});
    await (await store()).write(LibraryStore.lessonsKey, _lessons());
    await LibraryStore.closeForTesting();

    // What a crash while writing leaves: half a line at the end.
    database().writeAsStringSync(
      '{"key":"l1/0","store":"lesson_words","value":{"id":"v',
      mode: FileMode.append,
    );

    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons());
  });

  test('raw text is saved and read back', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await s.writeRaw(LibraryStore.sentencesKey, ' [ {"id": "s1"} ] ');

    expect(await s.read(LibraryStore.sentencesKey), [
      {'id': 's1'},
    ]);
    expect(await s.readRaw(LibraryStore.sentencesKey), '[{"id":"s1"}]');
    await expectLater(
      s.writeRaw(LibraryStore.sentencesKey, 'not json'),
      throwsFormatException,
    );
    await expectLater(
      s.writeRaw(LibraryStore.sentencesKey, '{"id": "s1"}'),
      throwsFormatException,
    );
    expect(await s.read(LibraryStore.sentencesKey), [
      {'id': 's1'},
    ]);
  });

  test('readRaw reads a preference not moved yet, and leaves it', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: 'not json',
    });

    expect(await (await store()).readRaw(LibraryStore.lessonsKey), 'not json');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LibraryStore.lessonsKey), 'not json');
  });

  test('remove deletes the records and the preference', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();
    await s.write(LibraryStore.lessonsKey, _lessons());
    await s.write(LibraryStore.sentencesKey, [
      {'id': 's1'},
    ]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(LibraryStore.lessonsKey, '[]');

    await s.remove(LibraryStore.lessonsKey);

    expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
    expect(await s.read(LibraryStore.lessonsKey), isNull);
    expect(await s.read(LibraryStore.sentencesKey), [
      {'id': 's1'},
    ]);
  });

  group('on this isolate, as on the web (#486)', () {
    late DatabaseFactory factory;
    setUp(() => factory = newDatabaseFactoryMemory());

    Future<LibraryStore> webStore() async => LibraryStore.onThisIsolate(
      await SharedPreferences.getInstance(),
      factory,
    );

    test('saves to the database and loads back the same, after it is '
        'opened again', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await webStore();
      expect(s.inDatabase, isTrue);

      await s.write(LibraryStore.lessonsKey, _lessons());
      await s.writeRaw(LibraryStore.sentencesKey, '[{"id":"s1"}]');
      await LibraryStore.closeForTesting();

      expect(
        await (await webStore()).read(LibraryStore.lessonsKey),
        _lessons(),
      );
      expect(
        await (await webStore()).readRaw(LibraryStore.sentencesKey),
        '[{"id":"s1"}]',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    test('moves the value in the preference to the database', () async {
      SharedPreferences.setMockInitialValues({
        LibraryStore.lessonsKey: jsonEncode(_lessons()),
      });

      expect(
        await (await webStore()).read(LibraryStore.lessonsKey),
        _lessons(),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
      await LibraryStore.closeForTesting();
      expect(
        await (await webStore()).read(LibraryStore.lessonsKey),
        _lessons(),
      );
    });

    test('a preference that cannot be decoded is kept', () async {
      SharedPreferences.setMockInitialValues({
        LibraryStore.lessonsKey: '[{"id": "l1"',
      });

      await expectLater(
        (await webStore()).read(LibraryStore.lessonsKey),
        throwsFormatException,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LibraryStore.lessonsKey), '[{"id": "l1"');
      // A backup still gets it as it is.
      expect(
        await (await webStore()).readRaw(LibraryStore.lessonsKey),
        '[{"id": "l1"',
      );
    });

    test('saves made at once land in order', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await webStore();

      await Future.wait([
        for (var i = 0; i < 5; i++)
          s.write(LibraryStore.sentencesKey, [
            for (var j = 0; j <= i; j++) {'id': 's$j'},
          ]),
      ]);

      expect(await s.read(LibraryStore.sentencesKey), hasLength(5));
    });

    test('a value read back can be changed without changing the saved '
        'one', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await webStore();
      final lessons = _lessons();
      await s.write(LibraryStore.lessonsKey, lessons);
      ((lessons[0]['vocabularies'] as List)[0] as Map)['targetWord'] = 'x';

      final read = await s.read(LibraryStore.lessonsKey) as List;
      expect(read, _lessons());
      ((read[0] as Map)['vocabularies'] as List).clear();
      expect(await s.read(LibraryStore.lessonsKey), _lessons());
    });

    test('patchWords writes the words given, and a word that is not '
        'there writes nothing (#484)', () async {
      SharedPreferences.setMockInitialValues({});
      final keys = LibraryStore.lessonRecordKeys(['l1', 'l2', 'l3']);
      final s = await webStore();
      await s.write(LibraryStore.lessonsKey, _lessons());
      await s.write(LibraryStore.sharedVocabKey, {
        'v1': {'card': 0},
      });
      final reviewed = _word('v1', '사과')..['card'] = 1;

      expect(
        await s.patchWords(
          sharedVocab: {
            'v1': {'card': 1},
          },
          lessonWords: {LibraryStore.lessonWordKey(keys[1], 0): reviewed},
        ),
        isFalse,
        reason: 'another word is at that place',
      );
      expect(
        await s.patchWords(
          sharedVocab: {
            'v1': {'card': 1},
          },
          lessonWords: {LibraryStore.lessonWordKey(keys[0], 0): reviewed},
        ),
        isTrue,
      );
      await LibraryStore.closeForTesting();

      final lessons = _lessons();
      (lessons[0]['vocabularies'] as List)[0] = reviewed;
      final again = await webStore();
      expect(await again.read(LibraryStore.lessonsKey), lessons);
      expect(await again.read(LibraryStore.sharedVocabKey), {
        'v1': {'card': 1},
      });
    });

    test('remove deletes the records and the preference', () async {
      SharedPreferences.setMockInitialValues({
        LibraryStore.sentencesKey: '["left"]',
      });
      final s = await webStore();
      await s.write(LibraryStore.sentencesKey, ['a']);

      await s.remove(LibraryStore.sentencesKey);

      expect(await s.read(LibraryStore.sentencesKey), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
    });
  });

  group('in preferences, as on the web', () {
    Future<LibraryStore> webStore() async =>
        LibraryStore.inPreferences(await SharedPreferences.getInstance());

    test('saves to the preference and loads back the same', () async {
      SharedPreferences.setMockInitialValues({});

      await (await webStore()).write(LibraryStore.lessonsKey, _lessons());

      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString(LibraryStore.lessonsKey)!), _lessons());
      expect(
        await (await webStore()).read(LibraryStore.lessonsKey),
        _lessons(),
      );
      expect(directory.listSync(), isEmpty);
    });

    test('reading leaves the preference where it is', () async {
      SharedPreferences.setMockInitialValues({
        LibraryStore.sentencesKey: jsonEncode(['a']),
      });

      expect(await (await webStore()).read(LibraryStore.sentencesKey), ['a']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LibraryStore.sentencesKey), jsonEncode(['a']));
    });

    test('raw text and remove go to the preference', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await webStore();

      await s.writeRaw(LibraryStore.sentencesKey, '["a"]');
      expect(await s.readRaw(LibraryStore.sentencesKey), '["a"]');
      await s.remove(LibraryStore.sentencesKey);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
    });
  });
}
