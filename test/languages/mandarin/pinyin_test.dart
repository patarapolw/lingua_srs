import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pinyin.dart';

void main() {
  group('Pinyin.toToneMarks', () {
    test('marks a, e, the o of ou, or else the last vowel', () {
      expect(Pinyin.toToneMarks('zhong1guo2'), 'zhōngguó');
      expect(Pinyin.toToneMarks('hao3'), 'hǎo');
      expect(Pinyin.toToneMarks('xie4xie5'), 'xièxie');
      expect(Pinyin.toToneMarks('dou1'), 'dōu');
      expect(Pinyin.toToneMarks('gui4'), 'guì');
      expect(Pinyin.toToneMarks('liu2'), 'liú');
    });

    test('writes ü for v and u:', () {
      expect(Pinyin.toToneMarks('nv3'), 'nǚ');
      expect(Pinyin.toToneMarks('lu:4'), 'lǜ');
      expect(Pinyin.toToneMarks('nu:5'), 'nü');
    });

    test('keeps capitals, hyphens and spaces', () {
      expect(Pinyin.toToneMarks('Bei3jing1'), 'Běijīng');
      expect(Pinyin.toToneMarks('dong1zhang1-xi1wang4'), 'dōngzhāng-xīwàng');
      expect(Pinyin.toToneMarks('ni3 hao3'), 'nǐ hǎo');
    });

    test('puts an apostrophe before a, e or o inside a word', () {
      expect(Pinyin.toToneMarks('xi1an1'), "xī'ān");
      expect(Pinyin.toToneMarks('shi2er4'), "shí'èr");
      expect(Pinyin.toToneMarks('an1'), 'ān');
    });

    test('erhua r5 is r', () {
      expect(Pinyin.toToneMarks('na3r5'), 'nǎr');
    });

    test('leaves pinyin with marks, and letters that are no syllable', () {
      expect(Pinyin.toToneMarks('xuésheng'), 'xuésheng');
      expect(Pinyin.toToneMarks('MP3'), 'MP3');
    });
  });

  test('hasToneNumbers', () {
    expect(Pinyin.hasToneNumbers('xue2sheng5'), isTrue);
    expect(Pinyin.hasToneNumbers('xuésheng'), isFalse);
    expect(Pinyin.hasToneNumbers('MP3'), isFalse);
  });

  group('Pinyin.syllableCount', () {
    test('counts the syllables of a word, with or without marks', () {
      expect(Pinyin.syllableCount('Xiāofèizhě'), 3);
      expect(Pinyin.syllableCount('wēnhé'), 2);
      expect(Pinyin.syllableCount('le'), 1);
      expect(Pinyin.syllableCount('zhuang'), 1);
    });

    test('an erhua r goes with its syllable', () {
      expect(Pinyin.syllableCount('fānggér'), 2);
    });

    test('is null for a word that is not pinyin', () {
      expect(Pinyin.syllableCount('the'), isNull);
      expect(Pinyin.syllableCount('Harmony'), isNull);
    });
  });
}
