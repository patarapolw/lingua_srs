/// The same sentence in two languages is two sentences (#612).
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/app_harness.dart';

const _pinyin = 'Nǐ hǎo ma?';
const _jyutping = 'nei5 hou2 maa3?';

YamlParseResult _file(String language, String notes, {String? title}) =>
    YamlParserService.parseLessonYaml('''
---
target: $language
vocabulary:
  phrases:
    - target: 你好
      en: hello
      examples:
        - target: "**你好**嗎？"
          en: How are you?
          notes: "$notes"
---
''', defaultTitle: title ?? 'Greetings $language');

Lesson _lesson(
  String id,
  String language, {
  List<String> sentenceIds = const [],
  String word = '你好',
}) => Lesson(
  id: id,
  title: id,
  targetLanguage: language,
  vocabularies: [
    VocabItem(
      id: '$id-word',
      targetWord: word,
      translation: 'hello',
      pos: 'phrases',
      sentenceIds: [...sentenceIds],
    ),
  ],
);

Sentence _sentence(
  String id, {
  String notes = '',
  String? lessonId,
  String? language,
}) => Sentence(
  id: id,
  targetText: '你好嗎？',
  translationText: 'How are you?',
  notes: notes,
  lessonId: lessonId,
  language: language,
);

Future<AppProvider> _load(
  List<Lesson> lessons,
  List<Sentence> sentences,
) async {
  SharedPreferences.setMockInitialValues({
    'lingua_srs_windows_legacy_migration_complete': true,
    'lingua_srs_lessons': jsonEncode([
      for (final lesson in lessons) lesson.toJson(),
    ]),
    'lingua_srs_sentences': jsonEncode([
      for (final sentence in sentences) sentence.toJson(),
    ]),
  });
  final provider = AppProvider();
  addTearDown(provider.dispose);
  while (provider.isLoading) {
    await Future<void>.delayed(Duration.zero);
  }
  return provider;
}

/// The notes of the only example of [language]'s only word.
String _notesOf(AppProvider provider, String language) {
  final lesson = provider.lessons.firstWhere(
    (lesson) => lesson.languageKey == Lesson.languageKeyOf(language),
  );
  return provider.getSentencesForVocab(lesson.vocabularies.single).single.notes;
}

void main() {
  setUpAppHarness();

  for (final order in [
    ['zh-CN', 'yue'],
    ['yue', 'zh-CN'],
  ]) {
    for (final together in [true, false]) {
      test('importing $order ${together ? 'at once' : 'one by one'} keeps '
          'each reading, also when imported again', () async {
        final provider = await _load([], []);
        List<YamlParseResult> files() => [
          for (final language in order)
            _file(language, language == 'yue' ? _jyutping : _pinyin),
        ];
        for (var round = 0; round < 2; round++) {
          if (together) {
            await provider.importParsedLessons(files());
          } else {
            for (final file in files()) {
              await provider.importParsedLessons([file]);
            }
          }
          expect(provider.sentences, hasLength(2), reason: 'round $round');
          expect(_notesOf(provider, 'zh-CN'), _pinyin);
          expect(_notesOf(provider, 'yue'), _jyutping);
        }
        await provider.setActiveLanguage('yue');
        expect(provider.activeSentences.single.notes, _jyutping);
      });
    }
  }

  test('Japanese and Chinese keep their own too', () async {
    final provider = await _load([], []);
    await provider.importParsedLessons([
      _file('ja', 'read one way'),
      _file('zh-TW', 'read another'),
    ]);
    expect(_notesOf(provider, 'ja'), 'read one way');
    expect(_notesOf(provider, 'zh-TW'), 'read another');
  });

  test('lessons of one language, and Mandarin\'s regions, share it', () async {
    final provider = await _load([], []);
    await provider.importParsedLessons([
      _file('zh-CN', _pinyin, title: 'One'),
      _file('zh-CN', _pinyin, title: 'Two'),
      _file('zh-TW', _pinyin, title: 'Three'),
    ]);
    expect(provider.sentences, hasLength(1));
  });

  test('starting the app keeps two languages\' sentences apart', () async {
    final provider = await _load(
      [
        _lesson('mandarin', 'zh-CN', sentenceIds: ['a']),
        _lesson('cantonese', 'yue', sentenceIds: ['b']),
      ],
      [_sentence('a', notes: _pinyin), _sentence('b', notes: _jyutping)],
    );
    expect(_notesOf(provider, 'zh-CN'), _pinyin);
    expect(_notesOf(provider, 'yue'), _jyutping);
  });

  group('a sentence two languages already share', () {
    test('becomes one for each, the same whatever the order', () async {
      for (final reversed in [false, true]) {
        final lessons = [
          _lesson('mandarin', 'zh-CN', sentenceIds: ['a']),
          _lesson('cantonese', 'yue', sentenceIds: ['a']),
        ];
        final provider = await _load(
          reversed ? lessons.reversed.toList() : lessons,
          [_sentence('a', notes: _pinyin, lessonId: 'mandarin')],
        );
        List<String> idsOf(String id) => provider.lessons
            .firstWhere((lesson) => lesson.id == id)
            .vocabularies
            .single
            .sentenceIds;
        expect(idsOf('mandarin'), ['a']);
        expect(idsOf('cantonese'), ['a-yue']);
        expect(provider.getSentenceById('a-yue')!.lessonId, 'cantonese');

        await provider.importParsedLessons([
          _file('yue', _jyutping, title: 'cantonese'),
        ]);
        expect(provider.sentences, hasLength(2));
        expect(_notesOf(provider, 'yue'), _jyutping);
        expect(_notesOf(provider, 'zh-CN'), _pinyin);
      }
    });

    test('is split when a sync brings it', () async {
      final provider = await _load([], []);
      await provider.apply('this-device', {
        const SyncRecordKey('sentence', 'a'): _sentence(
          'a',
          lessonId: 'cantonese',
        ).toJson(),
        for (final (id, language) in [
          ('mandarin', 'zh-CN'),
          ('cantonese', 'yue'),
        ])
          SyncRecordKey('lesson', id): _lesson(
            id,
            language,
            sentenceIds: ['a'],
          ).toJson(),
      });
      expect(provider.sentences.map((s) => s.id).toSet(), {'a', 'a-zh'});
    });
  });

  test('a pulled sentence waits for its lesson, not merged', () async {
    final provider = await _load(
      [
        _lesson('mandarin', 'zh-CN', sentenceIds: ['a']),
      ],
      [_sentence('a', notes: _pinyin)],
    );
    // Another device's push stopped before the lesson.
    await provider.apply('this-device', {
      const SyncRecordKey('sentence', 'b'): _sentence(
        'b',
        notes: _jyutping,
        lessonId: 'cantonese',
      ).toJson(),
    });
    expect(provider.sentences.map((s) => s.id), ['a', 'b']);

    await provider.apply('this-device', {
      const SyncRecordKey('lesson', 'cantonese'): _lesson(
        'cantonese',
        'yue',
        sentenceIds: ['b'],
      ).toJson(),
    });
    expect(_notesOf(provider, 'yue'), _jyutping);
    expect(_notesOf(provider, 'zh-CN'), _pinyin);
  });

  test('one added by hand joins only its language\'s', () async {
    final provider = await _load(
      [
        _lesson('mandarin', 'zh-CN', sentenceIds: ['a']),
        _lesson('cantonese', 'yue'),
      ],
      [_sentence('a', notes: _pinyin)],
    );
    await provider.setActiveLanguage('yue');
    expect(provider.findDuplicateSentence(_sentence('new')), isNull);
    expect(provider.hasSentenceLike(_sentence('new'), language: 'yue'), false);
    expect(provider.hasSentenceLike(_sentence('new'), language: 'zh-TW'), true);
    await provider.addSentenceToPool(_sentence('new', notes: _jyutping));
    expect(provider.sentences.map((s) => s.id), ['a', 'new']);
    expect(provider.getSentenceById('a')!.notes, _pinyin);
    // Added again, or edited, it still joins its own.
    await provider.addSentenceToPool(_sentence('newer'));
    expect(provider.sentences, hasLength(2));
  });

  test('a review without an example shows its language\'s only', () async {
    final provider = await _load(
      [
        _lesson('mandarin', 'zh-CN', sentenceIds: ['a']),
        _lesson('cantonese', 'yue'),
      ],
      [_sentence('a', notes: _pinyin)],
    );
    final word = provider.lessons.last.vocabularies.single;
    expect(provider.hasSentenceForVocab(word), isFalse);
    expect(provider.getRandomSentenceForVocab(word), isNull);
    await provider.setActiveLanguage('yue');
    await provider.addSentenceToPool(_sentence('b', notes: _jyutping));
    expect(provider.getRandomSentenceForVocab(word)?.id, 'b');
  });
}
