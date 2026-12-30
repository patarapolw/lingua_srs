import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/cantonese/wiktionary/cantonese_wiktionary_json.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/mandarin_word_use.dart';
import 'package:lingua_srs/languages/mandarin/wiktionary/wiktionary_json.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_data.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_reader.dart';

import '../../../support/wiktionary_sample.dart';

KaikkiWord _word(
  String word,
  String reading, {
  String simplified = '',
  String taiwan = '',
  bool example = false,
}) => KaikkiWord(word, reading)
  ..simplified = simplified
  ..otherReading = taiwan
  ..senses.add(
    KaikkiSense(
      pos: 'noun',
      gloss: 'thing',
      context: '',
      tags: {},
      subjects: {},
      examples: [
        if (example)
          WiktionaryExample(
            text: '**$word**',
            simplified: '',
            reading: reading,
            english: 'thing',
          ),
      ],
    ),
  );

/// [words] in order after counting [sentences], as `行 háng`.
List<String> _order(List<(String, String)> sentences, List<KaikkiWord> words) {
  final use = MandarinWordUse();
  for (final (text, pinyin) in sentences) {
    use.addSentence(text, pinyin);
  }
  return [
    for (final word in use.inOrder(words)) '${word.word} ${word.reading}',
  ];
}

/// An entry of Kaikki's, with [examples]: `(type, text, pinyin, ref, tag)`.
Map<String, Object?> _entry(
  String word,
  String pinyin, {
  String? level,
  List<(String, String, String, String, String)> examples = const [],
}) => {
  'word': word,
  'lang_code': 'zh',
  'pos': 'noun',
  'sounds': [
    {
      'zh_pron': pinyin,
      'tags': ['Mandarin', 'Standard-Chinese', 'Pinyin'],
    },
    {
      'zh_pron': 'maa⁵',
      'tags': ['Cantonese', 'Jyutping'],
    },
  ],
  'categories': [
    if (level != null) {'name': level},
  ],
  'senses': [
    {
      'glosses': ['thing'],
      'examples': [
        for (final (type, text, roman, ref, tag) in examples)
          {
            'type': type,
            'text': text,
            'roman': roman,
            'ref': ref,
            'tags': [tag],
            'english': 'example',
          },
      ],
    },
  ],
};

void main() {
  test('the words more sentences use come first', () {
    expect(
      _order(
        [('我們走', 'Wǒmen zǒu'), ('我們看書', 'Wǒmen kàn shū'), ('看我', 'Kàn wǒ')],
        [
          _word('走', 'zǒu'),
          _word('馬', 'mǎ'),
          _word('看', 'kàn'),
          _word('我們', 'wǒmen'),
          _word('我', 'wǒ'),
        ],
      ),
      // 我 is only a part of 我們 in two of them.
      ['看 kàn', '我們 wǒmen', '走 zǒu', '我 wǒ', '馬 mǎ'],
    );
  });

  test('a sentence in both scripts, or under two words, counts once', () {
    expect(
      _order(
        [
          ('騎馬', 'qí mǎ'),
          ('骑马', 'qí mǎ'),
          ('坐車', 'zuò chē'),
          ('車來', 'chē lái'),
        ],
        [_word('馬', 'mǎ', simplified: '马'), _word('車', 'chē', simplified: '车')],
      ),
      ['車 chē', '馬 mǎ'],
    );
  });

  test('words written alike are told apart by their reading', () {
    expect(
      _order([('兩行', 'liǎng háng')], [_word('行', 'xíng'), _word('行', 'háng')]),
      ['行 háng', '行 xíng'],
    );
  });

  test('a tone changed in the sentence is the same word, another reading is '
      'not', () {
    expect(
      _order(
        [('不要', 'bú yào'), ('我們都不', 'wǒmen dōu bù')],
        [_word('都', 'dū'), _word('馬', 'mǎ'), _word('不', 'bù')],
      ),
      ['不 bù', '都 dū', '馬 mǎ'],
    );
  });

  test('Taiwan\'s reading counts too', () {
    expect(
      _order(
        [('倒垃圾', 'dào lèsè')],
        [_word('馬', 'mǎ'), _word('垃圾', 'lājī', taiwan: 'lèsè')],
      ),
      ['垃圾 lājī', '馬 mǎ'],
    );
  });

  test('a word the pinyin writes as several is found', () {
    expect(
      _order(
        [('你去的話', 'nǐ qù de huà')],
        [_word('馬', 'mǎ'), _word('的話', 'dehuà')],
      ),
      ['的話 dehuà', '馬 mǎ'],
    );
  });

  test('a word with an example is moved up, but not before a common one', () {
    expect(
      _order(
        [
              for (final v in ['看', '說', '寫', '讀']) ('$v書', 'x shū'),
            ].indexed
            .map((s) => (s.$2.$1, '${['kàn', 'shuō', 'xiě', 'dú'][s.$1]} shū'))
            .toList(),
        [_word('看', 'kàn'), _word('馬', 'mǎ', example: true), _word('書', 'shū')],
      ),
      ['書 shū', '馬 mǎ', '看 kàn'],
    );
  });

  group('in the file', () {
    test('the levels still come first, and words of one are in the new order, '
        'with an example or not', () {
      const example = 'example', tag = 'Traditional-Chinese';
      final (_, entries) = readWiktionary([
        _entry('馬', 'mǎ', level: 'Elementary Mandarin'),
        _entry('車', 'chē', level: 'Elementary Mandarin'),
        _entry(
          '人',
          'rén',
          examples: [
            (example, '車來', 'chē lái', '', tag),
            (example, '人來', 'rén lái', '', tag),
            (example, '人走', 'rén zǒu', '', tag),
          ],
        ),
      ]);
      expect(
        [for (final entry in entries) (entry.word, entry.rank)],
        [('人', WiktionaryRank.others), ('車', 1), ('馬', 1)],
      );
    });

    List<String> order(WiktionaryReader reader) {
      final (_, entries) = readWiktionary([
        _entry('馬', 'mǎ'),
        _entry(
          '車',
          'chē',
          examples: [
            (
              'quotation',
              '有車',
              'yǒu chē',
              '1610, a novel',
              'Traditional-Chinese',
            ),
            ('quotation', '用車', 'yòng chē', '', 'Traditional-Chinese'),
            ('example', '其車', 'qí chē', '', 'Classical-Chinese'),
          ],
        ),
        _entry(
          '人',
          'rén',
          examples: [
            (
              'quotation',
              '有人',
              'yǒu rén',
              ' 2016 August 18, a newspaper',
              'Traditional-Chinese',
            ),
          ],
        ),
      ], reader);
      return [for (final entry in entries) entry.word];
    }

    test('quotations count only from today\'s Chinese', () {
      expect(order(MandarinWiktionaryJson()), ['人', '馬', '車']);
    });

    test('Cantonese keeps its order', () {
      expect(order(CantoneseWiktionaryJson()), ['馬', '車', '人']);
    });
  });
}
