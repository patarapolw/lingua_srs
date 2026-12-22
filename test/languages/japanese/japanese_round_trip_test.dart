import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/lesson/lesson_export_service.dart';
import 'package:lingua_srs/services/lesson/markdown_archive_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// A Japanese lesson with words written in kanji (with their reading), in
/// kana (with their kanji, one with two), and examples that use the verbs
/// and adjectives conjugated (#357).
const _lesson = '''
---
target: ja
meaning: en
vocabulary:
  nouns:
    - target: 学生
      reading: がくせい
      meaning: student
      examples:
        - target: "私は**学生**です。"
          meaning: "I am a **student**."
    - target: すし
      kanji: [寿司, 鮨]
      meaning: sushi
      examples:
        - target: "**すし**が好きです。"
          meaning: "I like **sushi**."
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      examples:
        - target: "昨日、すしを**食べました**。"
          meaning: "I **ate** sushi yesterday."
        - target: "まだ**食べていない**。"
          meaning: "I **haven't eaten** yet."
    - target: 飲む
      reading: のむ
      meaning: to drink
      examples:
        - target: "お茶を**飲んだ**。"
          meaning: "I **drank** tea."
    - target: 勉強する
      reading: べんきょうする
      meaning: to study
      examples:
        - target: "毎日**勉強しています**。"
          meaning: "I **study** every day."
  adjectives:
    - target: たかい
      kanji: 高い
      meaning: expensive
      examples:
        - target: "このすしは**たかかった**。"
          meaning: "This sushi **was expensive**."
---

# Japanese round trip

Words in kanji and in kana, and conjugated examples.
''';

/// What a lesson's words say, for comparing a lesson before and after a
/// round trip: each word's forms and meaning, and its examples as marked.
List<String> _words(YamlParseResult parsed) {
  final sentences = {for (final s in parsed.sentences) s.id: s};
  return [
    for (final vocab in parsed.lesson.vocabularies)
      [
        vocab.targetWord,
        vocab.reading,
        vocab.kanji,
        vocab.translation,
        vocab.effectiveSectionPath.join('/'),
        for (final id in vocab.sentenceIds) ...[
          vocab.targetTextFor(sentences[id]!),
          vocab.translationTextFor(sentences[id]!),
        ],
      ].join(' | '),
  ];
}

/// [parsed] exported as a ZIP and imported again.
YamlParseResult _roundTrip(YamlParseResult parsed) {
  final files = MarkdownArchiveService.readMarkdownFiles(
    LessonExportService.createZip([parsed.lesson], parsed.sentences),
  );
  expect(files, hasLength(1));
  return YamlParserService.parseLessonYaml(files.single.contents);
}

/// The clozes of each word's examples, as its cards show them.
Map<String, List<String>> _clozes(YamlParseResult parsed) {
  final ja = LanguageSupport.of(parsed.lesson.targetLanguage);
  final sentences = {for (final s in parsed.sentences) s.id: s};
  return {
    for (final vocab in parsed.lesson.vocabularies)
      vocab.targetWord: [
        for (final id in vocab.sentenceIds)
          vocab.clozeFor(sentences[id]!, target: ja),
      ],
  };
}

void main() {
  final ja = LanguageSupport.of('ja');

  group('a Japanese lesson', () {
    late YamlParseResult parsed;
    setUp(() => parsed = YamlParserService.parseLessonYaml(_lesson));

    test('imports with its readings and kanji', () {
      expect(parsed.lesson.targetLanguage, 'ja');
      final words = {
        for (final vocab in parsed.lesson.vocabularies) vocab.targetWord: vocab,
      };
      expect(words['学生']!.reading, 'がくせい');
      expect(words['すし']!.kanji, '寿司 / 鮨');
      expect(words['食べる']!.reading, 'たべる');
      expect(words['食べる']!.sentenceIds, hasLength(2));
      expect(words['たかい']!.kanji, '高い');
    });

    test('blanks each word as its examples write it', () {
      expect(_clozes(parsed), {
        '学生': ['私は(___)です。'],
        'すし': ['(___)が好きです。'],
        '食べる': ['昨日、すしを(___)。', 'まだ(___)。'],
        '飲む': ['お茶を(___)。'],
        '勉強する': ['毎日(___)。'],
        'たかい': ['このすしは(___)。'],
      });
    });

    test('exports and imports again unchanged', () {
      final again = _roundTrip(parsed);
      expect(again.lesson.targetLanguage, 'ja');
      expect(again.lesson.displayTitle, 'Japanese round trip');
      expect(_words(again), _words(parsed));
      expect(_clozes(again), _clozes(parsed));
      // Twice gives the same file: nothing drifts on each export.
      expect(_words(_roundTrip(again)), _words(parsed));
    });

    test('writes reading and kanji under their own keys', () {
      final markdown = MarkdownArchiveService.readMarkdownFiles(
        LessonExportService.createZip([parsed.lesson], parsed.sentences),
      ).single.contents;
      expect(markdown, contains('"reading":"たべる"'));
      expect(markdown, contains('"kanji":["寿司","鮨"]'));
      expect(markdown, isNot(contains('"pinyin"')));
    });
  });

  group('a word whose example has no marking', () {
    // As a word added in the app to a pool sentence that another word
    // marked, so this word has no `**` of its own in it.
    final sentence = Sentence(
      id: 'tabemashita',
      targetText: '昨日、すしを食べました。',
      translationText: 'I ate sushi yesterday.',
    );
    VocabItem word(String target) => VocabItem(
      id: 'w-$target',
      targetWord: target,
      translation: 'to eat',
      pos: 'verbs',
      sentenceIds: [sentence.id],
    );
    Lesson lesson(VocabItem vocab) => Lesson(
      id: 'plain',
      title: 'Plain examples',
      targetLanguage: 'ja',
      vocabularies: [vocab],
      markdownContent: '# Plain examples',
    );

    test('is exported marked on the conjugated form', () {
      final vocab = word('食べる');
      expect(
        LessonExportService.exampleTarget(lesson(vocab), vocab, sentence),
        '昨日、すしを**食べました**。',
      );
      final files = MarkdownArchiveService.readMarkdownFiles(
        LessonExportService.createZip([lesson(vocab)], [sentence]),
      );
      final again = YamlParserService.parseLessonYaml(files.single.contents);
      final imported = again.lesson.vocabularies.single;
      expect(
        imported.clozeFor(again.sentences.single, target: ja),
        '昨日、すしを(___)。',
      );
    });

    test('is marked whole when its form is not found, so it still imports', () {
      // 飲む isn't in the sentence: the export marks the sentence whole, as
      // import needs a marking, for the learner to fix.
      final vocab = word('飲む');
      expect(
        LessonExportService.exampleTarget(lesson(vocab), vocab, sentence),
        '**昨日、すしを食べました。**',
      );
    });
  });

  test('the web demo\'s Japanese lessons round-trip unchanged', () {
    for (final name in [
      'japanese-meeting-people',
      'japanese-eating-out',
      'japanese-kanji',
      'japanese-reading',
    ]) {
      final parsed = YamlParserService.parseLessonYaml(
        File('assets/demo/$name.md').readAsStringSync(),
      );
      expect(_words(_roundTrip(parsed)), _words(parsed), reason: name);
      for (final clozes in _clozes(parsed).values) {
        for (final cloze in clozes) {
          expect(cloze, contains('(___)'), reason: '$name: $cloze');
        }
      }
    }
  });
}
