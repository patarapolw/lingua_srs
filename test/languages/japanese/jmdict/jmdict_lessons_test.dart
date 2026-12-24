import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_lessons.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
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
    int firstNumber = 1,
  }) => [
    for (final file in JmdictLessons.write(
      words(codes),
      path: JmdictLessons.folderPath(tagsOf(codes)),
      firstNumber: firstNumber,
      perLesson: perLesson,
      tags: tags,
    ))
      YamlParserService.parseLessonYaml(file.contents).lesson,
  ];

  test('splits the words into lessons in a folder named for the tags', () {
    final made = lessons({'food', 'n'}, perLesson: 2, firstNumber: 6);
    expect([for (final l in made) l.displayTitle], ['Lesson 6', 'Lesson 7']);
    expect([for (final l in made) l.vocabularies.length], [2, 1]);
    expect(made.first.folderPath, [
      'JMdict',
      'noun (common) (futsuumeishi) + food, cooking',
    ]);
    expect(made.first.targetLanguage, 'ja');
    expect(made.first.meaningLanguage, 'en');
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

  test('numbers new lessons after those of the folder', () {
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
    expect(
      JmdictLessons.nextNumber(path, [
        lesson('Lesson 2', 'JMdict::food, cooking'),
        lesson('Soup', 'JMdict::food, cooking'),
        lesson('Lesson 9', 'JMdict::medicine'),
      ]),
      3,
    );
    expect(JmdictLessons.nextNumber(path, []), 1);
  });
}
