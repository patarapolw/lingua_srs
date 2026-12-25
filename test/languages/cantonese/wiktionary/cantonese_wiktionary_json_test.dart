import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/cantonese/wiktionary/cantonese_wiktionary_json.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_lessons.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../../support/wiktionary_sample.dart';

void main() {
  Map<String, Object?> sound(String text, List<String> tags) => {
    'zh_pron': text,
    'tags': tags,
  };

  Map<String, Object?> example(
    String text,
    String roman,
    List<String> tags,
    List<int> at,
  ) => {
    'type': 'example',
    'text': text,
    'tags': tags,
    'roman': roman,
    'english': 'English of $roman',
    'bold_text_offsets': [at],
  };

  Map<String, Object?> entry(
    String word,
    List<Object?> sounds,
    List<Map<String, Object?>> senses,
  ) => {
    'word': word,
    'lang_code': 'zh',
    'pos': 'verb',
    'sounds': sounds,
    'senses': senses,
  };

  final (header, entries) = readWiktionary([
    entry(
      '車',
      [
        sound('chē', ['Mandarin', 'Pinyin']),
        sound('ce¹', ['Cantonese', 'Jyutping']),
        sound('ki⁵', ['Taishanese', 'Cantonese']),
      ],
      [
        {
          'glosses': ['vehicle'],
          'examples': [
            example('坐車', 'zuòchē', ['Traditional-Chinese', 'Pinyin'], [1, 2]),
          ],
        },
        {
          'raw_glosses': ['(Cantonese) to drive someone'],
          'glosses': ['to drive someone'],
          'tags': ['Cantonese'],
          'examples': [
            example(
              '車我去',
              'ce¹ ngo⁵ heoi³⁻²',
              ['Traditional-Chinese', 'Cantonese', 'Jyutping'],
              [0, 1],
            ),
            example(
              '车我去',
              'ce¹ ngo⁵ heoi³⁻²',
              ['Simplified-Chinese', 'Cantonese', 'Jyutping'],
              [0, 1],
            ),
          ],
        },
        {
          'glosses': ['a Hokkien meaning'],
          'tags': ['Hokkien'],
        },
        {
          'glosses': ['a Mandarin meaning'],
          'tags': ['Mandarin'],
        },
      ],
    ),
    entry(
      '垃圾',
      [
        sound('lājī', ['Mandarin', 'Pinyin']),
      ],
      [
        {
          'glosses': ['no Jyutping'],
        },
      ],
    ),
  ], CantoneseWiktionaryJson());

  test('has words with Jyutping, those shared with Mandarin too', () {
    final car = entries.single;
    expect(car.word, '車');
    expect(car.reading, 'ce1');
    expect(
      [for (final sense in car.senses) sense.gloss],
      ['vehicle', 'to drive someone'],
    );
  });

  test('tags what is marked Cantonese', () {
    expect(entries.single.senses.first.tags, ['partOfSpeech:verb']);
    expect(entries.single.senses.last.tags, [
      'example:any',
      'partOfSpeech:verb',
      'region:Cantonese',
    ]);
    expect(header.tags.last.label, 'marked Cantonese');
  });

  test('keeps only sentences in Cantonese, with the tones said', () {
    expect(entries.single.senses.first.examples, isEmpty);
    final example = entries.single.senses.last.examples.single;
    expect(example.text, '**車**我去');
    expect(example.simplified, '**车**我去');
    expect(example.reading, 'ce1 ngo5 heoi2');
  });

  test('leaves out a sentence marked Jyutping but read in pinyin', () {
    final (_, entries) = readWiktionary([
      entry(
        '打',
        [
          sound('daa²', ['Cantonese', 'Jyutping']),
        ],
        [
          {
            'glosses': ['to type'],
            'examples': [
              example('點打？', 'dī', ['Jyutping'], [1, 2]),
            ],
          },
        ],
      ),
    ], CantoneseWiktionaryJson());
    expect(entries.single.senses.single.examples, isEmpty);
  });

  test('touching marks are one', () {
    final (_, entries) = readWiktionary([
      entry(
        '啱',
        [
          sound('ngaam¹', ['Cantonese', 'Jyutping']),
        ],
        [
          {
            'glosses': ['just'],
            'tags': ['Cantonese'],
            'examples': [
              {
                ...example('啱啱', 'ngaam¹ ngaam¹', ['Jyutping'], [0, 1]),
                'bold_text_offsets': [
                  [0, 1],
                  [1, 2],
                ],
              },
            ],
          },
        ],
      ),
    ], CantoneseWiktionaryJson());
    expect(entries.single.senses.single.examples.single.text, '**啱啱**');
  });

  test('lessons are in traditional characters with Jyutping', () {
    final read = YamlParserService.parseLessonYaml(
      const WiktionaryLessons(WiktionaryLanguage.cantonese, 'yue')
          .write(
            [(entries.single, entries.single.senses.last)],
            path: const ['Wiktionary', 'test'],
            first: 1,
            perLesson: 20,
            tags: header.tags,
          )
          .single
          .contents,
    );
    expect(read.lesson.targetLanguage, 'yue');
    final word = read.lesson.vocabularies.single;
    expect(word.targetWord, '車');
    expect(word.reading, 'ce1');
    expect(word.notes, contains('#Chinese), CC BY-SA 4.0: verb; marked'));
    expect(read.sentences.single.targetText, '車我去');
    expect(read.sentences.single.notes, startsWith('ce1 ngo5 heoi2\n\n'));
  });
}
