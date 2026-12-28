import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pinyin.dart';

/// Pinyin in syllables with their tones (`Pinyin.parts`), as shown in tone
/// marks or numbers and in colour.
void main() {
  String shown(String text, {bool numbers = false}) =>
      [for (final part in Pinyin.parts(text, numbers: numbers)) part.text]
          .join();
  List<int> tones(String text) => [
    for (final part in Pinyin.parts(text)) ?part.tone,
  ];

  test('splits syllables, each with its tone', () {
    expect(Pinyin.parts('xuésheng'), [
      (text: 'xué', tone: 2),
      (text: 'sheng', tone: 5),
    ]);
    expect(tones('mā má mǎ mà ma'), [1, 2, 3, 4, 5]);
    expect(tones('kěnéng'), [3, 2]);
    expect(tones('de'), [5]);
  });

  test('marks and numbers written either way show the same', () {
    for (final (marks, numbers) in [
      ('xuésheng', 'xue2sheng5'),
      ("Xī'ān", 'Xi1an1'),
      ("nǚ'ér", 'nü3er2'),
      ('bú kèqi', 'bu2 ke4qi5'),
      ('dōngzhāng-xīwàng', 'dong1zhang1-xi1wang4'),
      ('shéi / shuí', 'shei2 / shui2'),
      ('fǎngǎn', 'fan3gan3'),
      ('Ālābó', 'A1la1bo2'),
    ]) {
      for (final written in [marks, numbers]) {
        expect(shown(written), marks);
        expect(shown(written, numbers: true), numbers);
        expect(tones(written), tones(marks));
      }
    }
  });

  test('ü from v and u:, erhua and tone 0', () {
    expect(shown('lu:4 nv3', numbers: true), 'lü4 nü3');
    expect(shown('na3r5'), 'nǎr');
    expect(shown('na3r5', numbers: true), 'na3r5');
    expect(shown('ma0', numbers: true), 'ma5');
    expect(tones('ma0'), [5]);
  });

  test('tone marks of separate characters are read', () {
    expect(shown('xue\u0301sheng', numbers: true), 'xue2sheng5');
  });

  test('what is no pinyin, or has no tones, is left as it is', () {
    for (final text in ['MP3', 'xuesheng', 'xue sheng', 'T-shirt', '']) {
      expect(shown(text), text);
      expect(shown(text, numbers: true), text);
      expect(tones(text), isEmpty);
    }
    expect(shown('kǎlā OK', numbers: true), 'ka3la1 OK');
  });

  test('in tone marks, reads as toToneMarks writes it', () {
    for (final text in ['xi1an1', 'na3r5', 'MP3 ji1', 'xue2sheng', 'huir4']) {
      expect(shown(text), Pinyin.toToneMarks(text));
    }
  });
}
