import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/cantonese/wiktionary/cantonese_wiktionary_json.dart';

import '../../../support/wiktionary_sample.dart';

/// An entry of Kaikki's, with [examples]: `(type, text, romanization, ref,
/// system)`.
Map<String, Object?> _entry(
  String word,
  String jyutping, [
  List<(String, String, String, String, String)> examples = const [],
]) => {
  'word': word,
  'lang_code': 'zh',
  'pos': 'noun',
  'sounds': [
    {
      'zh_pron': jyutping,
      'tags': ['Cantonese', 'Jyutping'],
    },
  ],
  'senses': [
    {
      'glosses': ['thing'],
      'examples': [
        for (final (type, text, roman, ref, system) in examples)
          {
            'type': type,
            'text': text,
            'roman': roman,
            'ref': ref,
            'tags': ['Traditional-Chinese', system],
            'english': 'example',
          },
      ],
    },
  ],
};

(String, String, String, String, String) _said(String text, String jyutping) =>
    ('example', text, jyutping, '', 'Jyutping');

List<String> _order(List<Map<String, Object?>> entries) => [
  for (final entry in readWiktionary(entries, CantoneseWiktionaryJson()).$2)
    '${entry.word} ${entry.reading}',
];

void main() {
  test('the words more sentences use come first', () {
    expect(
      _order([
        _entry('車', 'ce¹'),
        _entry('佢', 'keoi⁵', [
          _said('佢食飯', 'keoi⁵ sik⁶ faan⁶'),
          _said('佢坐車', 'keoi⁵ co⁵ ce¹'),
        ]),
      ]),
      ['佢 keoi5', '車 ce1'],
    );
  });

  test('the longest word is counted, not the ones in it', () {
    expect(
      _order([
        _entry('真', 'zan¹'),
        _entry('係', 'hai⁶'),
        _entry('真係', 'zan¹ hai⁶', [_said('真係好', 'zan¹ hai⁶ hou²')]),
        _entry('好', 'hou²'),
      ]),
      ['真係 zan1 hai6', '好 hou2', '真 zan1', '係 hai6'],
    );
  });

  test('words written alike are told apart by their reading, but a tone can '
      'change', () {
    expect(
      _order([
        _entry('中', 'zung³'),
        _entry('中', 'zung¹', [_said('中女', 'zung¹ neoi⁵⁻²')]),
        _entry('生', 'saang¹'),
        _entry('女', 'neoi⁵'),
      ]),
      ['中 zung1', '女 neoi5', '中 zung3', '生 saang1'],
    );
  });

  test('sentences in Mandarin and old quotations don\'t count', () {
    expect(
      _order([
        _entry('人', 'jan⁴'),
        _entry('車', 'ce¹', [
          ('example', '有車', 'yǒu chē', '', 'Pinyin'),
          ('quotation', '坐車', 'co⁵ ce¹', '1855, a paper', 'Jyutping'),
        ]),
        _entry('飯', 'faan⁶', [
          ('quotation', '食飯', 'sik⁶ faan⁶', '2008 May 1, a paper', 'Jyutping'),
        ]),
      ]),
      ['飯 faan6', '人 jan4', '車 ce1'],
    );
  });
}
