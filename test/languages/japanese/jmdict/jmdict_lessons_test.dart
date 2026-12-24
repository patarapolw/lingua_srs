import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_lessons.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/jmdict_sample.dart';

void main() {
  final (header, entries) = jmdictSample;
  final tags = header.tags;
  List<JmdictTag> tagsOf(Set<String> codes) =>
      tags.where((tag) => codes.contains(tag.code)).toList();

  VocabGroup saved(String id, String word, String reading, String meaning) =>
      VocabGroup(
        id: id,
        entry: VocabItem(
          id: id,
          targetWord: word,
          reading: reading,
          translation: meaning,
          pos: 'nouns',
        ),
        reviews: 0,
        language: 'ja',
      );

  List<(JmdictEntry, JmdictSense)> words(
    Set<String> codes, {
    List<VocabGroup> having = const [],
    int limit = 100,
  }) => JmdictLessons.newWords(
    entries,
    codes: codes,
    tags: tags,
    saved: having,
    limit: limit,
  );

  List<Lesson> lessons(
    Set<String> codes, {
    int perLesson = 20,
    List<int> numbers = const [1, 2, 3],
  }) => [
    for (final file in JmdictLessons.write(
      words(codes),
      path: JmdictLessons.folderPath(tagsOf(codes)),
      numbers: numbers,
      perLesson: perLesson,
      tags: tags,
    ))
      YamlParserService.parseLessonYaml(file.contents).lesson,
  ];

  test('splits the words into lessons in a folder named for the tags', () {
    final made = lessons({'food', 'n'}, perLesson: 2, numbers: [6, 9]);
    expect([for (final l in made) l.displayTitle], ['Lesson 6', 'Lesson 9']);
    expect([for (final l in made) l.vocabularies.length], [2, 1]);
    expect(made.first.folderPath, ['JMdict', 'noun + food, cooking']);
    expect(made.first.targetLanguage, 'ja');
    expect(made.first.meaningLanguage, 'en');
  });

  test('gives a word its sense\'s example sentences, credited', () {
    final file = JmdictLessons.write(
      words({'v1'}),
      path: JmdictLessons.folderPath(tagsOf({'v1'})),
      numbers: const [1],
      perLesson: 20,
      tags: tags,
    ).single;
    final parsed = YamlParserService.parseLessonYaml(file.contents);
    final eat = parsed.lesson.vocabularies.single;
    final sentence = parsed.sentences.single;
    expect(sentence.targetText, contains('昨日、寿司を食べた。'));
    expect(sentence.translationText, 'I ate sushi yesterday.');
    expect(
      sentence.notes,
      '[Tatoeba](https://tatoeba.org/en/sentences/show/101), CC BY 2.0 FR',
    );
    expect(eat.sentenceIds, [sentence.id]);
    // The conjugated form is what the cloze hides.
    expect(file.contents, contains('昨日、寿司を**食べた**。'));
    // A word whose sense has none gets none.
    expect(lessons({'food'}).single.vocabularies.first.sentenceIds, isEmpty);
  });

  test('keeps a meaning short, as every dictionary, the rest in the notes', () {
    const long = JmdictEntry(
      id: 9001,
      kanji: '仕舞う',
      kana: 'しまう',
      rank: JmdictRank.unmarked,
      senses: [
        JmdictSense(
          tags: ['v5u', 'any-verb'],
          glosses: [
            'to finish',
            'to stop',
            'to end',
            'to put an end to',
            'to bring to a close and be done with it entirely',
          ],
        ),
      ],
    );
    final file = JmdictLessons.write(
      [(long, long.senses.single)],
      path: const ['JMdict', 'test'],
      numbers: const [1],
      perLesson: 20,
      tags: tags,
    ).single;
    final word = YamlParserService.parseLessonYaml(file.contents)
        .lesson
        .vocabularies
        .single;
    expect(
      word.translation,
      DictionaryLessons.shortMeaning(long.senses.single.glosses),
    );
    expect(word.translation, isNot(contains('entirely')));
    expect(word.notes, contains('to bring to a close and be done with it'));
    // A word with no part of speech the lessons know goes where every
    // dictionary puts it.
    expect(
      JmdictLessons.section(const JmdictSense(tags: ['exp-x'], glosses: [])),
      DictionaryLessons.fallbackSection,
    );
  });

  test('writes kanji with its reading, and kana with its kanji', () {
    final food = lessons({'food'}).single.vocabularies;
    final sushi = food.singleWhere((word) => word.targetWord == 'すし');
    expect(sushi.kanji, '寿司');
    expect(sushi.id, 'jmdict-1002-1');
    final porridge = food.singleWhere((word) => word.targetWord == '粥');
    expect(porridge.reading, 'かゆ');
    expect(porridge.translation, 'rice porridge; congee & gruel');
    expect(porridge.pos, 'nouns');
    // The meaning is of the sense that is about food.
    final soup = food.singleWhere((word) => word.targetWord == '汁');
    expect(soup.translation, 'soup');
    expect(soup.notes, contains('food, cooking'));
    expect(lessons({'v1'}).single.vocabularies.single.pos, 'verbs');
  });

  test('passes over words already saved, from JMdict or not', () {
    final left = words(
      {'food'},
      having: [
        saved('jmdict-1003-1', '粥', 'かゆ', 'edited since'),
        saved('mine', '寿司', 'すし', 'sushi'),
        // Read the same, but another meaning: another word.
        saved('juice', '汁', 'しる', 'juice'),
      ],
    );
    expect([for (final (entry, _) in left) entry.id], [1005]);
    expect(words({'food'}, limit: 2), hasLength(2));
  });

  test('numbers new lessons where the folder has none, up to 50', () {
    Lesson lesson(String title, String unit) =>
        YamlParserService.parseLessonYaml('''
target: ja
unit: $unit
title: $title
vocabulary:
  nouns:
    - target: 水
      meaning: water
''').lesson;
    final path = JmdictLessons.folderPath(tagsOf({'food'}));
    expect(path, ['JMdict', 'food, cooking']);
    // Lesson 1 is free, and Soup takes a place too.
    final free = JmdictLessons.freeNumbers(path, [
      lesson('Lesson 2', 'JMdict::food, cooking'),
      lesson('Soup', 'JMdict::food, cooking'),
      lesson('Lesson 9', 'JMdict::medicine'),
    ]);
    expect(free.take(3), [1, 3, 4]);
    expect(free, hasLength(48));
    expect(JmdictLessons.freeNumbers(path, []), hasLength(50));
    expect(
      JmdictLessons.freeNumbers(path, [
        for (var i = 1; i <= 50; i++)
          lesson('Lesson $i', 'JMdict::food, cooking'),
      ]),
      isEmpty,
    );
  });

  test('never makes over 50 lessons, or 100 words in one', () {
    final word = words({'food'}).first;
    final files = JmdictLessons.write(
      List.filled(12000, word),
      path: const ['JMdict', 'food'],
      numbers: [for (var i = 1; i <= 80; i++) i],
      perLesson: 200,
      tags: tags,
    );
    expect(files, hasLength(50));
    for (final file in files) {
      expect('"target": "すし"'.allMatches(file.contents), hasLength(100));
    }
  });
}
