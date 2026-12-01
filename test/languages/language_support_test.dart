import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/chinese/chinese_support.dart';
import 'package:lingua_srs/languages/japanese/japanese_support.dart';
import 'package:lingua_srs/languages/korean/korean_support.dart';
import 'package:lingua_srs/languages/language_support.dart';

void main() {
  group('LanguageSupport.of', () {
    test('finds a language by its code, with or without a region', () {
      expect(LanguageSupport.of('ko'), isA<KoreanSupport>());
      expect(LanguageSupport.of('ko-KR'), isA<KoreanSupport>());
      expect(LanguageSupport.of('zh-TW'), isA<ChineseSupport>());
      expect(LanguageSupport.of('ZH_hant'), isA<ChineseSupport>());
      expect(LanguageSupport.of(' ja '), isA<JapaneseSupport>());
    });

    test('is neutral, not Korean, for an unknown or missing language', () {
      for (final language in [null, '', 'es', 'fr-CA', 'en']) {
        final support = LanguageSupport.of(language);
        expect(support, same(LanguageSupport.neutral), reason: '$language');
        expect(support.code, isEmpty);
      }
    });
  });

  group('LanguageSupport.detect', () {
    test('tells the language from its script', () {
      expect(LanguageSupport.detect(['학생']), 'ko');
      expect(LanguageSupport.detect(['すし']), 'ja');
      expect(LanguageSupport.detect(['学生']), 'zh');
    });

    test('reads Han characters as Japanese when the context has kana', () {
      expect(LanguageSupport.detect(['学生'], context: 'がくせい'), 'ja');
    });

    test('is null for Latin text or Hangul mixed with kana', () {
      expect(LanguageSupport.detect(['hola']), isNull);
      expect(LanguageSupport.detect(['학생', 'すし']), isNull);
      expect(LanguageSupport.detect([]), isNull);
    });
  });

  group('edit dialog fields and export keys', () {
    test('each language offers its own forms', () {
      expect(LanguageSupport.of('ko').formFields, {WordForm.hanja});
      expect(LanguageSupport.of('zh').formFields, {
        WordForm.reading,
        WordForm.simplified,
        WordForm.traditional,
      });
      expect(LanguageSupport.of('ja').formFields, {
        WordForm.reading,
        WordForm.kanji,
      });
      expect(LanguageSupport.of('es').formFields, {WordForm.reading});
    });

    test('Chinese reads and exports pinyin; others a reading', () {
      expect(LanguageSupport.of('zh').readingLabel, 'Pinyin (optional)');
      expect(LanguageSupport.of('zh').readingKey, 'pinyin');
      for (final language in ['ko', 'ja', 'es', null]) {
        final support = LanguageSupport.of(language);
        expect(support.readingLabel, 'Reading (optional)');
        expect(support.readingKey, 'reading');
      }
    });

    test('漢字 means Hanja in Korean and kanji in Japanese', () {
      expect(LanguageSupport.of('ko').hanCharactersForm, 'hanja');
      expect(LanguageSupport.of('ja').hanCharactersForm, 'kanji');
      expect(LanguageSupport.of('zh').hanCharactersForm, isNull);
      expect(LanguageSupport.neutral.hanCharactersForm, isNull);
    });
  });

  group('classifyBracket', () {
    test('Korean: Han characters are the Hanja', () {
      const ko = KoreanSupport();
      expect(ko.classifyBracket('學生', '학생', 'ko')?.key, 'hanja');
      expect(ko.classifyBracket('student', '학생', 'ko'), isNull);
    });

    test('Chinese: the other character form, or pinyin with tones', () {
      const zh = ChineseSupport();
      expect(zh.classifyBracket('學生', '学生', 'zh-cn')?.key, 'traditional');
      expect(zh.classifyBracket('学生', '學生', 'zh-tw')?.key, 'simplified');
      expect(zh.classifyBracket('xuésheng', '学生', 'zh')?.key, 'reading');
      expect(zh.classifyBracket('xue2sheng5', '学生', 'zh')?.key, 'reading');
      expect(zh.classifyBracket('student', '学生', 'zh'), isNull);
    });

    test('Japanese: kana is the reading, kanji after kana the kanji', () {
      const ja = JapaneseSupport();
      expect(ja.classifyBracket('すし', '寿司', 'ja')?.key, 'reading');
      expect(ja.classifyBracket('寿司', 'すし', 'ja')?.key, 'kanji');
      expect(ja.classifyBracket('すし sushi', '寿司', 'ja'), isNull);
    });

    test('a language with no rules recognizes nothing', () {
      expect(LanguageSupport.neutral.classifyBracket('學生', 'x', 'es'), isNull);
    });
  });

  test('Korean -다 words are also looked for by their stem', () {
    expect(const KoreanSupport().wordStems('공부하다'), ['공부', '공부하']);
    expect(const KoreanSupport().wordStems('먹다'), ['먹']);
    expect(const KoreanSupport().wordStems('학생'), isEmpty);
    expect(LanguageSupport.of('ja').wordStems('食べる'), isEmpty);
  });

  test('only Korean has the pronunciation line', () {
    expect(LanguageSupport.of('ko').hasPronunciationLine, isTrue);
    for (final language in ['zh', 'ja', 'es', null]) {
      expect(LanguageSupport.of(language).hasPronunciationLine, isFalse);
    }
  });
}
