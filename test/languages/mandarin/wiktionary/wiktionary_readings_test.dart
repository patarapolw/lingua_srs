import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/cantonese/wiktionary/cantonese_wiktionary_json.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_reader.dart';

import '../../../support/wiktionary_sample.dart';

/// Which of the readings an entry lists a word gets (#691).
void main() {
  /// An entry of [word] that lists [readings] and means [gloss], with
  /// [examples] as `(text, romanization)`, the word's part of it in `[]`.
  Map<String, Object?> entry(
    String word,
    List<String> readings,
    List<(String, String)> examples, {
    String gloss = 'thing',
    int? etymology = 1,
    Map<String, List<String>> tags = const {},
    bool cantonese = false,
  }) => {
    'word': word,
    'lang_code': 'zh',
    'pos': 'character',
    'etymology_number': ?etymology,
    'sounds': [
      for (final reading in readings)
        {
          'zh_pron': reading,
          'tags': [
            if (cantonese) ...[
              'Cantonese',
              'Jyutping',
            ] else ...[
              'Mandarin',
              'Pinyin',
              ...tags[reading] ?? ['Standard-Chinese'],
            ],
          ],
        },
    ],
    'senses': [
      {
        'glosses': [gloss],
        'examples': [
          for (final (text, roman) in examples)
            for (final script in ['Traditional-Chinese', 'Simplified-Chinese'])
              {
                'type': 'example',
                'text': text,
                'roman': roman.replaceAll(RegExp(r'[\[\]]'), ''),
                'bold_roman_offsets': [
                  [roman.indexOf('['), roman.indexOf(']') - 1],
                ],
                'tags': [script, if (cantonese) 'Jyutping'],
                'english': 'example',
              },
        ],
      },
    ],
  };

  List<String> read(
    List<Map<String, Object?>> entries, [
    WiktionaryReader? reader,
  ]) => [
    for (final entry in readWiktionary(entries, reader).$2)
      '${entry.word} ${entry.reading}: '
          '${[for (final sense in entry.senses) sense.gloss].join('; ')}',
  ];

  test('a character has the reading of its own examples, apart from its other '
      'words', () {
    expect(
      read([
        entry('的', ['dì', 'dí', 'de'], [('目的', 'mù[dì]')], gloss: 'target'),
        entry(
          '的',
          ['dì', 'dí', 'de'],
          [('我的書', 'wǒ [de] shū'), ('你的', 'nǐ [de]')],
          gloss: 'of',
          etymology: 2,
        ),
      ]),
      unorderedEquals(['的 dì: target', '的 de: of']),
    );
  });

  test('so it does when only the tone differs', () {
    expect(
      read([
        entry('只', ['zhǐ', 'zhī'], [('一只貓', 'yī [zhī] māo')]),
      ]),
      ['只 zhī: thing'],
    );
  });

  test('the first is kept without examples, or when they are mixed', () {
    expect(
      read([
        entry('的', ['dì', 'de'], []),
      ]),
      ['的 dì: thing'],
    );
    expect(
      read([
        entry(
          '著',
          ['zhuó', 'zháo'],
          [('著火', '[zháo]huǒ'), ('睡著', 'shuì[zháo]'), ('著手', '[zhuó]shǒu')],
        ),
      ]),
      ['著 zhuó: thing'],
    );
  });

  test('mostly another is over twice as often', () {
    expect(
      read([
        entry(
          '著',
          ['zhuó', 'zháo'],
          [
            ('著火', '[zháo]huǒ'),
            ('睡著', 'shuì[zháo]'),
            ('著涼', '[zháo]liáng'),
            ('著手', '[zhuó]shǒu'),
          ],
        ),
      ]),
      ['著 zháo: thing'],
    );
  });

  test('a page with one etymology keeps its first reading', () {
    expect(
      read([
        entry('角', ['jiǎo', 'jué'], [('角色', '[jué]sè')], etymology: null),
      ]),
      ['角 jiǎo: thing'],
    );
  });

  test('a longer word keeps its standard reading', () {
    expect(
      read([
        entry('朋友', ['péngyou', 'péngyǒu'], [('朋友來', '[péngyǒu] lái')]),
      ]),
      ['朋友 péngyou: thing'],
    );
  });

  test('a reading marked as a variant is not taken', () {
    expect(
      read([
        entry(
          '癖',
          ['pǐ', 'pì'],
          [('書癖', 'shū[pì]')],
          tags: {
            'pì': ['Standard-Chinese'],
          },
        )..update(
          'sounds',
          (sounds) => [
            ...sounds! as List,
            {
              'zh_pron': 'pì',
              'tags': ['Mandarin', 'Pinyin', 'Standard-Chinese', 'variant'],
            },
          ],
        ),
      ]),
      ['癖 pǐ: thing'],
    );
  });

  test('Taiwan\'s reading goes with the one listed first', () {
    final entries = readWiktionary([
      for (final example in [('蛤蜊', '[gé]lí'), ('蛤', '[há]')])
        entry(
          '蛤',
          ['gé', 'há', 'gě'],
          [example],
          tags: {
            'gě': ['Standard-Chinese', 'Taiwan'],
          },
        ),
    ]).$2;
    expect(
      {for (final entry in entries) entry.reading: entry.otherReading},
      {'gé': 'gě', 'há': ''},
    );
  });

  test('Cantonese too, by the tone a character has on its own', () {
    expect(
      read([
        entry(
          '返',
          ['faan²', 'faan¹'],
          [('返屋企', '[faan¹] uk¹ kei⁵⁻²')],
          cantonese: true,
        ),
        // Said `wai2` here, which Wiktionary gives beside its own tone.
        entry('位', ['wai⁶', 'wai²'], [('座位', 'zo⁶ [wai⁶⁻²]')], cantonese: true),
      ], CantoneseWiktionaryJson()),
      unorderedEquals(['返 faan1: thing', '位 wai6: thing']),
    );
  });
}
