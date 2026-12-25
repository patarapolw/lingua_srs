import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pleco_flashcards.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

void main() {
  group('shortMeaning', () {
    test('joins the glosses that fit, up to the limit', () {
      expect(DictionaryLessons.shortMeaning(const []), isEmpty);
      expect(
        DictionaryLessons.shortMeaning(['to eat', 'to live on', 'to consume']),
        'to eat; to live on; to consume',
      );
      // 39 + 2 + 39 is the limit; a letter more is over it.
      final half = 'a' * 39;
      expect(
        DictionaryLessons.shortMeaning([half, 'b' * 39]),
        hasLength(DictionaryLessons.meaningLength),
      );
      expect(DictionaryLessons.shortMeaning([half, 'b' * 40]), half);
    });

    test('stops at the first gloss that does not fit', () {
      expect(
        DictionaryLessons.shortMeaning(['to eat', 'x' * 80, 'to consume']),
        'to eat',
      );
    });

    test('keeps the first gloss whole, however long', () {
      final long = 'to eat ' * 20;
      expect(DictionaryLessons.shortMeaning([long, 'to live on']), long);
    });
  });

  test('Pleco lessons use the shared limits and section', () {
    expect(PlecoFlashcards.partSize, DictionaryLessons.partSize);
    expect(PlecoDefinition.meaningLength, DictionaryLessons.meaningLength);
    expect(
      PlecoDefinition.parse('calm', headwords: {'冷静'}).section,
      DictionaryLessons.fallbackSection,
    );
  });

  const path = ['JMdict', 'food, cooking'];
  Lesson lesson(String title, {String unit = 'food, cooking', int words = 1}) =>
      YamlParserService.parseLessonYaml('''
target: ja
unit: "JMdict::$unit"
title: "$title"
vocabulary:
  nouns:
${[for (var i = 0; i < words; i++) '    - target: 水$i\n      meaning: water $i'].join('\n')}
''').lesson;

  List<(String, int)> split(int words, {int first = 1, int perLesson = 100}) =>
      [
        for (final (title, part) in DictionaryLessons.split(
          List.filled(words, 0),
          first: first,
          perLesson: perLesson,
        ))
          (title, part.length),
      ];

  test('names lessons for the places of their words', () {
    expect(split(250), [('1–100', 100), ('101–200', 100), ('201–250', 50)]);
    expect(split(41, perLesson: 20), [('1–20', 20), ('21–40', 20), ('41', 1)]);
    expect(split(30, first: 251), [('251–280', 30)]);
    expect(split(0), isEmpty);
  });

  test('makes 50 lessons of 100 words at most', () {
    final made = split(12000, perLesson: 200);
    expect(made, hasLength(50));
    expect(made.last, ('4901–5000', 100));
  });

  test('later lessons count on from those in the folder', () {
    int next(List<Lesson> lessons) => DictionaryLessons.nextWord(path, lessons);
    expect(next(const []), 1);
    expect(next([lesson('1–100'), lesson('101–120')]), 121);
    // One of a single word, and one deleted before the last.
    expect(next([lesson('121')]), 122);
    // Named by number before, or renamed: by the words they have.
    expect(next([lesson('Lesson 1', words: 3), lesson('Soup')]), 5);
    expect(next([lesson('1–100', unit: 'medicine')]), 1);
  });

  test('a folder has room for 50 lessons, of any name', () {
    expect(DictionaryLessons.room(path, const []), 50);
    expect(
      DictionaryLessons.room(path, [
        lesson('1–100'),
        lesson('Soup'),
        lesson('1–100', unit: 'medicine'),
      ]),
      48,
    );
    expect(
      DictionaryLessons.room(path, [
        for (var i = 1; i <= 51; i++) lesson('Lesson $i'),
      ]),
      0,
    );
  });
}
