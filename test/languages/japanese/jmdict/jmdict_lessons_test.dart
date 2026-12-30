import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_lessons.dart';
import 'package:lingua_srs/languages/note_formats.dart';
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
    int first = 1,
  }) => [
    for (final file in JmdictLessons.write(
      words(codes),
      path: JmdictLessons.folderPath(tagsOf(codes)),
      first: first,
      perLesson: perLesson,
      tags: tags,
    ))
      YamlParserService.parseLessonYaml(file.contents).lesson,
  ];

  test('splits the words into lessons in a folder named for the tags', () {
    final made = lessons({'food', 'n'}, perLesson: 2, first: 101);
    expect([for (final l in made) l.displayTitle], ['101–102', '103']);
    expect([for (final l in made) l.vocabularies.length], [2, 1]);
    expect(made.first.folderPath, ['JMdict', 'noun + food, cooking']);
    expect(made.first.targetLanguage, 'ja');
    expect(made.first.meaningLanguage, 'en');
  });

  test('gives a word its sense\'s example sentences, credited', () {
    final file = JmdictLessons.write(
      words({'v1'}),
      path: JmdictLessons.folderPath(tagsOf({'v1'})),
      first: 1,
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
    // Its meaning is found in another form too, as the word's editor does.
    expect(eat.translationTextFor(sentence), 'I **ate** sushi yesterday.');
    // A word whose sense has none gets none.
    expect(lessons({'food'}).single.vocabularies.first.sentenceIds, isEmpty);
  });

  test('has the meaning in bold in an example\'s translation too', () {
    const dog = JmdictEntry(
      id: 9002,
      kanji: '犬',
      kana: 'いぬ',
      rank: JmdictRank.unmarked,
      senses: [
        JmdictSense(
          tags: ['n'],
          glosses: ['dog'],
          examples: [
            JmdictExample(
              tatoeba: 102,
              word: '犬',
              japanese: '犬が好きです。',
              english: 'I like dogs.',
            ),
          ],
        ),
      ],
    );
    final file = JmdictLessons.write(
      [(dog, dog.senses.single)],
      path: const ['JMdict'],
      first: 1,
      perLesson: 20,
      tags: tags,
    ).single;
    final parsed = YamlParserService.parseLessonYaml(file.contents);
    expect(
      parsed.lesson.vocabularies.single.translationTextFor(
        parsed.sentences.single,
      ),
      'I like **dog**s.',
    );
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
      first: 1,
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
    final whole = long.senses.single.glosses.join('; ');
    expect(word.notes, startsWith('```jmdict 仕舞う\ntags: '));
    expect(word.notes, endsWith('\nmeaning: $whole\n```'));
    expect(NoteFormats.expand(word.notes), startsWith('JMdict: '));
    expect(NoteFormats.expand(word.notes), endsWith('\n\n$whole'));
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

  test('never makes over 50 lessons, or 100 words in one', () {
    final word = words({'food'}).first;
    final files = JmdictLessons.write(
      List.filled(12000, word),
      path: const ['JMdict', 'food'],
      first: 1,
      perLesson: 200,
      tags: tags,
    );
    expect(files, hasLength(50));
    for (final file in files) {
      expect('"target": "すし"'.allMatches(file.contents), hasLength(100));
    }
  });
}
