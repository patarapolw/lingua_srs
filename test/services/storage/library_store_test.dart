import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lessons = [
  {'id': 'l1', 'title': 'First'},
  {'id': 'l2', 'title': 'Second'},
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
    await directory.delete(recursive: true);
  });

  File file(String key) => File(
    '${directory.path}${Platform.pathSeparator}${LibraryStore.fileName(key)}',
  );

  Future<LibraryStore> store() async => LibraryStore.inDirectory(
    await SharedPreferences.getInstance(),
    directory,
  );

  test('each key has a file of its own', () {
    expect(LibraryStore.keys.map(LibraryStore.fileName).toSet(), {
      'lessons.json',
      'shared_vocab.json',
      'sentences.json',
    });
  });

  test('saves to its file and loads back the same', () async {
    SharedPreferences.setMockInitialValues({});

    await (await store()).write(LibraryStore.lessonsKey, _lessons);

    final saved = file(LibraryStore.lessonsKey);
    expect(saved.existsSync(), isTrue);
    expect(File('${saved.path}.tmp').existsSync(), isFalse);
    expect(jsonDecode(saved.readAsStringSync()), _lessons);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons);
    expect(
      await (await store()).readRaw(LibraryStore.lessonsKey),
      jsonEncode(_lessons),
    );
  });

  test('keys are kept apart', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await s.write(LibraryStore.lessonsKey, _lessons);
    await s.write(LibraryStore.sentencesKey, ['sentence']);
    await s.write(LibraryStore.sharedVocabKey, {'v1': {}});

    expect(await s.read(LibraryStore.lessonsKey), _lessons);
    expect(await s.read(LibraryStore.sentencesKey), ['sentence']);
    expect(await s.read(LibraryStore.sharedVocabKey), {'v1': {}});
  });

  test('nothing saved reads as null', () async {
    SharedPreferences.setMockInitialValues({});

    expect(await (await store()).read(LibraryStore.sentencesKey), isNull);
    expect(await (await store()).readRaw(LibraryStore.sentencesKey), isNull);
    expect(file(LibraryStore.sentencesKey).existsSync(), isFalse);
  });

  test('saves made at once land in order', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    await Future.wait([
      for (var count = 1; count <= 5; count++)
        s.write(LibraryStore.sentencesKey, List.filled(count, 'x')),
    ]);

    expect(await s.read(LibraryStore.sentencesKey), List.filled(5, 'x'));
  });

  test('a read waits for a save under way', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await store();

    final saving = s.write(LibraryStore.lessonsKey, _lessons);
    final read = s.read(LibraryStore.lessonsKey);

    expect(await read, _lessons);
    await saving;
  });

  test('moves a value in the preference to the file', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: jsonEncode(_lessons),
    });

    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.lessonsKey), isFalse);
    expect(
      jsonDecode(file(LibraryStore.lessonsKey).readAsStringSync()),
      _lessons,
    );
    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons);
  });

  test('the file wins over a preference left beside it, which goes', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.sentencesKey: jsonEncode(['old']),
    });
    file(LibraryStore.sentencesKey)
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(['new']));

    expect(await (await store()).read(LibraryStore.sentencesKey), ['new']);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
  });

  test('a preference that cannot be decoded is kept, and no file '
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
    expect(file(LibraryStore.lessonsKey).existsSync(), isFalse);
    // The next start tries again, and fails the same way.
    await expectLater(
      (await store()).read(LibraryStore.lessonsKey),
      throwsFormatException,
    );
  });

  test('an empty preference reads as nothing and goes', () async {
    SharedPreferences.setMockInitialValues({LibraryStore.sentencesKey: ''});

    expect(await (await store()).read(LibraryStore.sentencesKey), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
    expect(file(LibraryStore.sentencesKey).existsSync(), isFalse);
  });

  test('a save cut off partway leaves the previous file readable', () async {
    SharedPreferences.setMockInitialValues({});
    await (await store()).write(LibraryStore.lessonsKey, _lessons);

    // What a crash while writing leaves: a half-written temporary file.
    final saved = file(LibraryStore.lessonsKey);
    File('${saved.path}.tmp').writeAsStringSync('[{"id": "l1", "ti');

    expect(await (await store()).read(LibraryStore.lessonsKey), _lessons);

    // The next save writes over the temporary file.
    await (await store()).write(LibraryStore.lessonsKey, [_lessons.first]);
    expect(await (await store()).read(LibraryStore.lessonsKey), [
      _lessons.first,
    ]);
    expect(File('${saved.path}.tmp').existsSync(), isFalse);
  });

  test('raw text is saved as it is', () async {
    SharedPreferences.setMockInitialValues({});
    const raw = '[ {"id": "l1"} ]';

    await (await store()).writeRaw(LibraryStore.lessonsKey, raw);

    expect(file(LibraryStore.lessonsKey).readAsStringSync(), raw);
    expect(await (await store()).readRaw(LibraryStore.lessonsKey), raw);
  });

  test('readRaw reads a preference not moved yet, and leaves it', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.lessonsKey: 'not json',
    });

    expect(await (await store()).readRaw(LibraryStore.lessonsKey), 'not json');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LibraryStore.lessonsKey), 'not json');
    expect(file(LibraryStore.lessonsKey).existsSync(), isFalse);
  });

  test('remove deletes the file and the preference', () async {
    SharedPreferences.setMockInitialValues({
      LibraryStore.sentencesKey: jsonEncode(['old']),
    });
    await (await store()).write(LibraryStore.sentencesKey, ['new']);

    await (await store()).remove(LibraryStore.sentencesKey);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LibraryStore.sentencesKey), isFalse);
    expect(file(LibraryStore.sentencesKey).existsSync(), isFalse);
    expect(await (await store()).read(LibraryStore.sentencesKey), isNull);
  });

  group('in preferences, as on the web', () {
    Future<LibraryStore> webStore() async =>
        LibraryStore.inPreferences(await SharedPreferences.getInstance());

    test('saves to the preference and loads back the same', () async {
      SharedPreferences.setMockInitialValues({});

      await (await webStore()).write(LibraryStore.lessonsKey, _lessons);

      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString(LibraryStore.lessonsKey)!), _lessons);
      expect(await (await webStore()).read(LibraryStore.lessonsKey), _lessons);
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
