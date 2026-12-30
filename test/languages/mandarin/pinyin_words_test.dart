import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pinyin_words.dart';

void main() {
  List<(String, String)>? split(String chinese, String pinyin) => [
    for (final (:word, :reading)
        in PinyinWords.split(chinese, pinyin) ??
            const <({String word, String reading})>[])
      (word, reading),
  ];

  test('cuts a sentence where its pinyin has spaces', () {
    expect(split('我們在銀行，等你。', 'Wǒmen zài yínháng, děng nǐ.'), [
      ('我們', 'wǒmen'),
      ('在', 'zài'),
      ('銀行', 'yínháng'),
      ('等', 'děng'),
      ('你', 'nǐ'),
    ]);
  });

  test('hyphens and apostrophes are inside a word', () {
    expect(split('西安第一', "Xī'ān dì-yī"), [('西安', 'xīān'), ('第一', 'dìyī')]);
  });

  test('the 儿 of an erhua has no syllable, in either script', () {
    expect(split('畫方格兒', 'huà fānggér'), [('畫', 'huà'), ('方格', 'fānggér')]);
    expect(split('画方格儿', 'huà fānggér'), [('画', 'huà'), ('方格', 'fānggér')]);
    expect(split('儿子', 'érzi'), [('儿子', 'érzi')]);
  });

  test('words in Latin letters and numbers are passed over', () {
    expect(split('我用Chrome 2年', 'Wǒ yòng Chrome 2 nián'), [
      ('我', 'wǒ'),
      ('用', 'yòng'),
      ('年', 'nián'),
    ]);
  });

  test('null when the pinyin is not that of the sentence', () {
    expect(PinyinWords.split('我們走', 'wǒmen'), isNull);
    expect(PinyinWords.split('我', 'wǒmen'), isNull);
    expect(PinyinWords.split('好彩', 'hó-chhói'), isNull);
  });
}
