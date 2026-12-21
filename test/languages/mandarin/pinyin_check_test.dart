import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pinyin.dart';
import 'package:lingua_srs/languages/mandarin/pinyin_check.dart';
import 'package:lingua_srs/languages/language_support.dart';

void main() {
  bool right(String typed, String answer, {String word = ''}) =>
      PinyinCheck.check(typed, answer, word: word)!.isRight;

  group('Pinyin.syllables', () {
    test('splits as written, one tone mark a syllable', () {
      expect(Pinyin.syllables('Xuésheng'), ['Xué', 'sheng']);
      expect(Pinyin.syllables('xīān'), ['xī', 'ān']);
      expect(Pinyin.syllables('nǎr'), ['nǎr']);
      expect(Pinyin.syllables('nv'), ['nv']);
      expect(Pinyin.syllables('xyz'), isNull);
    });

    test('tone of a syllable, and a syllable with a tone', () {
      expect(Pinyin.toneOf('xué'), 2);
      expect(Pinyin.toneOf('sheng'), 5);
      expect(Pinyin.withTone('nü', 3), 'nǚ');
      expect(Pinyin.withTone('sheng', 5), 'sheng');
    });
  });

  group('PinyinCheck.check', () {
    test('tone numbers, against tone marks or tone numbers', () {
      expect(right('xue2sheng5', 'xuésheng'), isTrue);
      expect(right('xue2sheng5', 'xue2sheng5'), isTrue);
      expect(right('zhong1guo2', 'Zhōngguó'), isTrue);
      expect(right('xue3sheng5', 'xuésheng'), isFalse);
      expect(right('xue2shen5', 'xuésheng'), isFalse);
    });

    test('the neutral tone: 5, 0 or no number; never 1 to 4', () {
      expect(right('xue2sheng', 'xuésheng'), isTrue);
      expect(right('xue2sheng0', 'xuésheng'), isTrue);
      expect(right('xue2sheng1', 'xuésheng'), isFalse);
      // No number on a syllable with a tone.
      expect(right('xuesheng', 'xuésheng'), isFalse);
    });

    test('case, spaces, apostrophes, v and u: don\'t count', () {
      expect(right('Xue2 Sheng5', 'xuésheng'), isTrue);
      expect(right("xi1'an1", "Xī'ān"), isTrue);
      expect(right('xi1 an1', "Xī'ān"), isTrue);
      expect(right('nv3er2', 'nǚ\'ér'), isTrue);
      expect(right('nu:3er2', 'nǚ\'ér'), isTrue);
    });

    test('tone marks typed are read too', () {
      expect(right('xuésheng', 'xuésheng'), isTrue);
    });

    test('erhua', () {
      expect(right('na3r', 'nǎr'), isTrue);
      expect(right('nar3', 'nǎr'), isTrue);
    });

    test('一 and 不 take their changed tones, by the word', () {
      expect(right('yi2ge4', 'yīgè', word: '一个'), isTrue);
      expect(right('yi1ge4', 'yígè', word: '一个'), isTrue);
      expect(right('bu2shi4', 'bùshì', word: '不是'), isTrue);
      expect(right('bu4shi4', 'búshì', word: '不是'), isTrue);
      expect(right('bu3shi4', 'bùshì', word: '不是'), isFalse);
      // Only 一 and 不 change: 以 yǐ is yi3.
      expect(right('yi2hou4', 'yǐhòu', word: '以后'), isFalse);
      // Unknown characters: no change.
      expect(right('yi2ge4', 'yīgè'), isFalse);
    });

    test('several answers: any one of the reading\'s alternatives', () {
      expect(right('shei2', 'shéi / shuí', word: '誰'), isTrue);
      expect(right('shui2', 'shéi; shuí'), isTrue);
      expect(right('shei2, shui2', 'shéi / shuí'), isTrue);
      expect(right('shei2 / shui3', 'shéi / shuí'), isFalse);
      expect(right('shui3', 'shéi / shuí'), isFalse);
    });

    test(
      'shows what was typed with tone marks, the wrong syllables marked',
      () {
        final check = PinyinCheck.check('xue2sheng1', 'xuésheng')!;
        expect(check.text, 'xuéshēng');
        expect(check.pieces.map((piece) => piece.right), [true, false]);

        final spaced = PinyinCheck.check('xi1 an1', "Xī'ān")!;
        expect(spaced.text, 'xī ān');
        final joined = PinyinCheck.check('xi1an1', "Xī'ān")!;
        expect(joined.text, "xī'ān");

        final several = PinyinCheck.check('shei2/shui3', 'shéi / shuí')!;
        expect(several.text, 'shéi / shuǐ');
        expect(several.pieces.map((piece) => piece.right), [true, true, false]);
      },
    );

    test('a different number of syllables: every syllable wrong', () {
      final check = PinyinCheck.check('xue2', 'xuésheng')!;
      expect(check.isRight, isFalse);
      expect(check.pieces.single.right, isFalse);
    });

    test('not pinyin: wrong, shown as typed', () {
      final check = PinyinCheck.check('学生', 'xuésheng')!;
      expect(check.isRight, isFalse);
      expect(check.text, '学生');
      expect(right('xue7sheng', 'xuésheng'), isFalse);
    });

    test('nothing typed, or no pinyin to check against: no check', () {
      expect(PinyinCheck.check('  ', 'xuésheng'), isNull);
      expect(PinyinCheck.check('xue2', '学生'), isNull);
    });

    test('the preview under the answer box', () {
      expect(PinyinCheck.preview('xue2sheng'), 'xuésheng');
      expect(PinyinCheck.preview('xue'), isNull);
    });
  });

  group('LanguageSupport.checkReading', () {
    const zh = 'zh-CN';
    test('Mandarin pinyin is checked', () {
      final check = LanguageSupport.of(zh)
          .checkReading('xue2sheng5', 'xuésheng', language: zh, word: '学生');
      expect(check?.isRight, isTrue);
    });

    test('Cantonese is compared whole, and has no preview', () {
      final check = LanguageSupport.of('zh-HK')
          .checkReading('Hok6saang1', 'hok6 saang1', language: 'zh-HK');
      expect(check?.isRight, isTrue);
      expect(
        LanguageSupport.of('zh-HK')
            .checkReading('hok6 saang3', 'hok6 saang1', language: 'zh-HK')
            ?.isRight,
        isFalse,
      );
      expect(
        LanguageSupport.of('zh-HK').typedReadingPreview('hok6', 'zh-HK'),
        isNull,
      );
    });
  });
}
