import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/mandarin_wiktionary_lessons.dart';
import 'package:lingua_srs/languages/note_formats.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/wiktionary_sample.dart';

void main() {
  final (header, entries) = wiktionarySample;
  WiktionaryWord word(String traditional, {int sense = 0}) {
    final entry = entries.firstWhere((e) => e.word == traditional);
    return (entry, entry.senses[sense]);
  }

  YamlParseResult parse(WiktionaryWord word, String language) =>
      YamlParserService.parseLessonYaml(
        MandarinWiktionaryLessons(language)
            .write(
              [word],
              path: const [WiktionaryLessons.name, 'test'],
              first: 1,
              perLesson: 20,
              tags: header.tags,
            )
            .single
            .contents,
      );

  VocabItem item(WiktionaryWord word, [String language = 'zh-cn']) =>
      parse(word, language).lesson.vocabularies.single;

  test('the Mainland gets simplified characters, Taiwan traditional', () {
    final mainland = parse(word('蘋果'), 'zh-cn');
    expect(mainland.lesson.targetLanguage, 'zh-CN');
    expect(mainland.lesson.meaningLanguage, 'en');
    expect(mainland.lesson.folderPath, ['Wiktionary', 'test']);
    final apple = mainland.lesson.vocabularies.single;
    expect(apple.targetWord, '苹果');
    expect(apple.traditional, '蘋果');
    expect(apple.reading, 'píngguǒ');
    expect(mainland.sentences.single.targetText, '我吃苹果。');

    final taiwan = parse(word('蘋果'), 'zh-tw');
    expect(taiwan.lesson.targetLanguage, 'zh-TW');
    expect(taiwan.lesson.vocabularies.single.targetWord, '蘋果');
    expect(taiwan.lesson.vocabularies.single.simplified, '苹果');
    expect(taiwan.sentences.single.targetText, '我吃蘋果。');
    // Studied apart, so not one word with one progress.
    expect(taiwan.lesson.vocabularies.single.id, isNot(apple.id));
  });

  test('Taiwan gets its own reading', () {
    expect(item(word('垃圾')).reading, 'lājī');
    expect(item(word('垃圾'), 'zh-tw').reading, 'lèsè');
    // The same in both scripts.
    expect(item(word('垃圾'), 'zh-tw').simplified, '');
  });

  test('the meaning is short, and the notes credit the page and say the '
      'rest', () {
    final apple = item(word('蘋果'));
    expect(apple.translation, 'apple (fruit)');
    expect(
      apple.notes,
      '```wiktionary 苹果\n'
      'tags: Beginning Mandarin; noun; Fruits\n'
      'measure word: 個／个; 顆／颗\n'
      'source: https://en.wiktionary.org/wiki/%E8%98%8B%E6%9E%9C#Chinese\n'
      'license: CC BY-SA 4.0\n'
      '```',
    );
    expect(
      NoteFormats.expand(apple.notes),
      '[Wiktionary](https://en.wiktionary.org/wiki/%E8%98%8B%E6%9E%9C#Chinese)'
      ', CC BY-SA 4.0: Beginning Mandarin; noun; Fruits\n\n'
      'Measure word: 個／个; 顆／颗',
    );
    final play = item(word('打'));
    expect(play.translation, 'to play (a drum; a gong)');
    expect(play.notes, contains('\nunder: to hit; to strike\n'));
    expect(
      NoteFormats.expand(play.notes),
      contains('Under: to hit; to strike'),
    );
  });

  test('sentences come with their pinyin and credit', () {
    final sentence = parse(word('蘋果'), 'zh-cn').sentences.single;
    expect(sentence.translationText, 'I eat apples.');
    expect(sentence.notes, startsWith('Wǒ chī píngguǒ.\n\n[Wiktionary]('));
  });

  test('a word goes in the section of its part of speech', () {
    expect(item(word('蘋果')).pos, 'nouns');
    expect(item(word('一見鍾情')).pos, 'idioms');
    expect(item(word('馬')).pos, 'words');
  });

  test('leaves out words saved before, and duplicates of a saved word', () {
    List<String> left(List<VocabGroup> saved) => [
      for (final (entry, _)
          in const MandarinWiktionaryLessons('zh-cn').newWords(
            [word('蘋果').$1, word('垃圾').$1],
            codes: {'partOfSpeech:noun'},
            tags: header.tags,
            saved: saved,
            limit: 10,
          ))
        entry.word,
    ];
    expect(left(const []), ['蘋果', '垃圾']);
    final (entry, sense) = word('蘋果');
    expect(
      left([const MandarinWiktionaryLessons('zh-cn').group(entry, sense)]),
      ['垃圾'],
    );
    // From elsewhere, such as Pleco.
    expect(
      left([
        VocabGroup(
          id: 'pleco-1',
          entry: VocabItem(
            id: 'pleco-1',
            targetWord: '苹果',
            translation: 'apple (fruit)',
            pos: 'nouns',
          ),
          reviews: 3,
          language: 'zh-cn',
        ),
      ]),
      ['垃圾'],
    );
  });
}
