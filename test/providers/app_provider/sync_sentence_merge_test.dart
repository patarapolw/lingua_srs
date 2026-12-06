import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/secret_storage_mock.dart';
import '../../support/library_files.dart';
import '../../support/sync_state_file.dart';

/// A lesson whose only word links [sentenceIds].
Lesson _lesson(List<String> sentenceIds) => Lesson(
  targetLanguage: 'ko',
  id: 'lesson',
  title: 'Boats',
  vocabularies: [
    VocabItem(
      id: 'boat',
      targetWord: '배',
      translation: 'boat',
      pos: 'nouns',
      sentenceIds: sentenceIds,
    ),
  ],
);

Sentence _sentence(String id, {String? audioUrl, String notes = ''}) =>
    Sentence(
      id: id,
      targetText: '저는 배를 탔어요',
      translationText: 'I took the boat.',
      audioUrl: audioUrl,
      notes: notes,
    );

Future<AppProvider> _load(Lesson lesson, List<Sentence> sentences) async {
  SharedPreferences.setMockInitialValues({
    'lingua_srs_windows_legacy_migration_complete': true,
    'lingua_srs_lessons': jsonEncode([lesson.toJson()]),
    'lingua_srs_sentences': jsonEncode([
      for (final sentence in sentences) sentence.toJson(),
    ]),
  });
  final provider = AppProvider();
  while (provider.isLoading) {
    await Future<void>.delayed(Duration.zero);
  }
  return provider;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storageDirectory = Directory.systemTemp.createTempSync(
    'lingua_srs_sentence_merge_test_',
  );
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(pathProviderChannel, (call) async {
        if (call.method == 'getApplicationSupportDirectory') {
          return storageDirectory.path;
        }
        throw MissingPluginException('Unexpected method: ${call.method}');
      });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await storageDirectory.delete(recursive: true);
  });
  setUp(() async {
    setUpSecretStorage();
    deleteSyncStateFile(storageDirectory);
    await deleteLibraryFiles(storageDirectory);
  });

  test('keeps the same copy of a duplicate whatever the order', () async {
    for (final order in [
      ['b-from-this-device', 'a-from-another'],
      ['a-from-another', 'b-from-this-device'],
    ]) {
      final provider = await _load(_lesson(order), [
        for (final id in order) _sentence(id),
      ]);

      expect(provider.sentences.map((s) => s.id), [
        'a-from-another',
      ], reason: '$order');
      expect(provider.lessons.single.vocabularies.single.sentenceIds, [
        'a-from-another',
      ], reason: '$order');
      provider.dispose();
    }
  });

  test(
    'keeps the copy with a recording, with the notes of the other',
    () async {
      final provider = await _load(_lesson(['a-plain', 'z-recorded']), [
        _sentence('a-plain', notes: 'Said on a ferry.'),
        _sentence('z-recorded', audioUrl: 'https://example.com/boat.mp3'),
      ]);

      final kept = provider.sentences.single;
      expect(kept.id, 'z-recorded');
      expect(kept.audioUrl, 'https://example.com/boat.mp3');
      expect(kept.notes, 'Said on a ferry.');
      provider.dispose();
    },
  );

  test('merges a pulled duplicate at once, onto the same copy', () async {
    final provider = await _load(_lesson(['z-local']), [_sentence('z-local')]);

    await provider.apply('this-device', {
      const SyncRecordKey('sentence', 'a-pulled'): _sentence('a-pulled')
          .toJson(),
    });

    expect(provider.sentences.map((s) => s.id), ['a-pulled']);
    expect(provider.lessons.single.vocabularies.single.sentenceIds, [
      'a-pulled',
    ]);
    // The merge is saved, not only made in memory.
    final saved = await savedLibrary(LibraryStore.sentencesKey) as List;
    expect(saved.map((s) => (s as Map)['id']), ['a-pulled']);
    provider.dispose();
  });

  test('an import keeps the pooled copy every device keeps', () async {
    // A sentence pulled from another device, with an id that sorts first, is
    // already in the pool. Importing the same sentence here must not replace
    // it with a new copy: the other device keeps the smallest id, so this
    // device would delete the copy it keeps and push that deletion.
    final provider = await _load(_lesson(['0-pulled']), [
      _sentence('0-pulled'),
    ]);

    await provider.importYaml('''
vocabulary:
  nouns:
    - ko: "배"
      en: "boat"
      examples:
        - ko: "저는 **배**를 탔어요"
          en: "I took the boat."
''', defaultTitle: 'Boats again');

    expect(provider.sentences.map((s) => s.id), ['0-pulled']);
    for (final lesson in provider.lessons) {
      expect(lesson.vocabularies.single.sentenceIds, [
        '0-pulled',
      ], reason: lesson.title);
    }
    provider.dispose();
  });

  group('a batch import of a sentence already in the pool', () {
    // Several files at once, as a folder or a Pleco export is imported: the
    // file's copy of a sentence is not in the pool, and only the words being
    // imported list it (#345).
    YamlParseResult file(String title) => YamlParserService.parseLessonYaml('''
vocabulary:
  nouns:
    - ko: "배"
      en: "boat"
      examples:
        - ko: "저는 **배**를 탔어요"
          en: "I took the boat."
''', defaultTitle: title);

    test('links it to the pooled copy every device keeps', () async {
      final provider = await _load(_lesson(['0-pulled']), [
        _sentence('0-pulled'),
      ]);

      await provider.importParsedLessons([
        file('Boats again'),
        file('Boats once more'),
      ]);

      expect(provider.sentences.map((s) => s.id), ['0-pulled']);
      for (final lesson in provider.lessons) {
        expect(lesson.vocabularies.single.sentenceIds, [
          '0-pulled',
        ], reason: lesson.title);
      }
      provider.dispose();
    });

    test(
      'moves saved words to the file\'s copy when that one is kept',
      () async {
        // The pooled copy's id sorts after the file's, so the file's copy is
        // the one every device keeps, and the saved word must follow it.
        final provider = await _load(_lesson(['z-local']), [
          _sentence('z-local'),
        ]);

        await provider.importParsedLessons([file('Boats again')]);

        final kept = provider.sentences.single;
        expect(kept.id, isNot('z-local'));
        for (final lesson in provider.lessons) {
          expect(lesson.vocabularies.single.sentenceIds, [
            kept.id,
          ], reason: lesson.title);
        }
        provider.dispose();
      },
    );
  });

  test('fits the emphasis to a sentence edited on another device', () async {
    final lesson = _lesson(['s1']);
    lesson.vocabularies.single.sentenceEmphasis = {
      's1': const SentenceEmphasis(
        target: '저는 **배**를 탔어요',
        translation: 'I took the **boat**.',
      ),
    };
    final provider = await _load(lesson, [_sentence('s1')]);

    // Only the sentence is pulled: this device's lesson record, with the
    // emphasis for the old text, won the conflict.
    await provider.apply('this-device', {
      const SyncRecordKey('sentence', 's1'): Sentence(
        id: 's1',
        targetText: '저는 어제 배를 탔어요',
        translationText: 'Yesterday I took the boat.',
      ).toJson(),
    });

    final emphasis =
        provider.lessons.single.vocabularies.single.sentenceEmphasis['s1']!;
    expect(Sentence.withoutEmphasis(emphasis.target), '저는 어제 배를 탔어요');
    expect(emphasis.target, contains('**배**'));
    expect(
      Sentence.withoutEmphasis(emphasis.translation),
      'Yesterday I took the boat.',
    );
    expect(emphasis.translation, contains('**boat**'));
    provider.dispose();
  });
}
