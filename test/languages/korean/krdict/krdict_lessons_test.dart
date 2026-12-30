import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_data.dart';
import 'package:lingua_srs/languages/korean/krdict/krdict_lessons.dart';
import 'package:lingua_srs/languages/note_formats.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/lesson/dictionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/krdict_sample.dart';

void main() {
  final (header, entries) = krdictSample;
  KrdictEntry entry(String word, {int at = 0}) =>
      entries.where((entry) => entry.word == word).elementAt(at);

  YamlParseResult parse(List<KrdictEntry> words, {int perLesson = 20}) =>
      YamlParserService.parseLessonYaml(
        KrdictLessons.write(
          words,
          path: const [KrdictLessons.folder, 'test'],
          first: 1,
          perLesson: perLesson,
          tags: header.tags,
        ).single.contents,
      );

  VocabItem word(KrdictEntry entry) =>
      parse([entry]).lesson.vocabularies.single;

  test('splits words into lessons in the folder of the tags', () {
    final tags = [
      for (final tag in header.tags)
        if (tag.code == KrdictTag.beginner || tag.code == 'meaning:자연') tag,
    ];
    final path = DictionaryLessons.folderPath(KrdictLessons.folder, tags);
    expect(path, ['Korean Basic Dictionary', 'beginner (초급) + nature (자연)']);
    final made = [
      for (final file in KrdictLessons.write(
        entries,
        path: path,
        first: 31,
        perLesson: 10,
        tags: header.tags,
      ))
        YamlParserService.parseLessonYaml(file.contents).lesson,
    ];
    expect([for (final l in made) l.displayTitle], ['31–40', '41']);
    expect([for (final l in made) l.vocabularies.length], [10, 1]);
    expect(made.first.folderPath, path);
    expect(made.first.targetLanguage, 'ko');
    expect(made.first.meaningLanguage, 'en');
  });

  test('a word has its Hanja, its first sense\'s meaning, and the rest in '
      'its notes', () {
    final student = word(entry('학생'));
    expect(student.id, 'krdict-1001');
    expect(student.targetWord, '학생');
    expect(student.hanja, '學生');
    expect(student.translation, 'student');
    expect(
      student.notes,
      allOf(
        startsWith('```krdict 학생\ntags: beginner; noun'),
        contains('\ndefinition: A person who attends school.'),
        contains('\nown definition: 학교에 다니면서 공부하는 사람.'),
      ),
    );
    expect(
      NoteFormats.expand(student.notes),
      startsWith('Korean Basic Dictionary: beginner; noun'),
    );

    final eye = word(entry('눈'));
    expect(eye.translation, 'eye');
    expect(eye.notes, contains('\nmeaning 2: eyesight; vision\n'));
    expect(NoteFormats.expand(eye.notes), contains('2. eyesight; vision'));
    expect(word(entry('컴퓨터')).hanja, isEmpty);
  });

  test('keeps a meaning short, as every dictionary, the rest in the notes', () {
    final first = word(entry('첫인상'));
    expect(
      first.translation,
      DictionaryLessons.shortMeaning(entry('첫인상').senses.first.glosses),
    );
    expect(first.translation, isNot(contains('first time')));
    expect(first.notes, contains('for the first time'));
  });

  test('a word goes in the section of its part of speech or kind', () {
    String section(String word) => KrdictLessons.section(entry(word));
    expect(section('학생'), 'nouns');
    expect(section('가다'), 'verbs');
    expect(section('춥다'), 'adjectives');
    expect(section('첫'), 'determiners');
    expect(section('첫 단추를 끼우다'), 'idioms');
  });

  test('an idiom under a word has an id of its own', () {
    expect(KrdictLessons.wordId(entry('첫')), 'krdict-1009');
    expect(KrdictLessons.wordId(entry('첫 단추를 끼우다')), 'krdict-1009-첫단추를끼우다');
  });

  group('example sentences', () {
    String? marked(String sentence, String word) =>
        KrdictLessons.emphasized(sentence, entry(word));

    test('mark the word as written, or conjugated', () {
      expect(marked('저는 학생이에요.', '학생'), '저는 **학생**이에요.');
      // A stem joined with its ending, which the language's rules know.
      expect(marked('어제 학교에 갔어요.', '가다'), '어제 학교에 **갔어요**.');
      expect(marked('아, 추워. 담요 좀 가져다줘.', '춥다'), '아, **추워**. 담요 좀 가져다줘.');
      // Or a form krdict lists.
      expect(marked('날이 추우니 입고 가.', '춥다'), '날이 **추우니** 입고 가.');
    });

    test('are left out where the word isn\'t', () {
      // 눈물 (tears) is another word.
      expect(marked('눈물이 났다.', '눈'), isNull);
      expect(marked('몸이 아파요.', '학생'), isNull);
    });

    test('come with the word, as many as fit, its own sense\'s', () {
      final parsed = parse([entry('학생'), entry('눈'), entry('컴퓨터')]);
      final [student, eye, computer] = parsed.lesson.vocabularies;
      expect(student.sentenceIds, hasLength(KrdictLessons.maxExamples));
      final sentences = {
        for (final sentence in parsed.sentences) sentence.id: sentence,
      };
      expect(
        [for (final id in eye.sentenceIds) sentences[id]!.targetText],
        ['눈이 아파요.'],
      );
      // krdict's sentences have no translation.
      expect(sentences[eye.sentenceIds.single]!.translationText, isEmpty);
      expect(computer.sentenceIds, isEmpty);
    });
  });

  test('leaves out words saved before and their duplicates', () {
    VocabGroup saved(String id, String word, String meaning) => VocabGroup(
      id: id,
      entry: VocabItem(
        id: id,
        targetWord: word,
        translation: meaning,
        pos: 'nouns',
      ),
      reviews: 0,
      language: 'ko',
    );
    final found = KrdictLessons.newWords(
      entries,
      saved: [
        saved('krdict-1001', '학생', 'student'),
        saved('mine', '음식', 'food'),
        // Another word spelled the same, with another meaning, stays.
        saved('mine-2', '눈', 'snow'),
      ],
      limit: 100,
    );
    final words = [for (final entry in found) entry.word];
    expect(words, isNot(contains('학생')));
    expect(words, isNot(contains('음식')));
    expect(words.where((word) => word == '눈'), hasLength(1));
    expect(
      KrdictLessons.newWords(entries, saved: const [], limit: 2),
      hasLength(2),
    );
  });
}
