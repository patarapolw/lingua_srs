import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/mandarin_support.dart';
import 'package:lingua_srs/languages/english/english_support.dart';
import 'package:lingua_srs/languages/japanese/japanese_support.dart';
import 'package:lingua_srs/languages/cantonese/cantonese_support.dart';
import 'package:lingua_srs/languages/korean/korean_support.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/services/search/text_search.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

void main() {
  test('the example lesson reads as a lesson of its language', () {
    for (final (language, words, reading, hanja) in [
      ('ko', ['학교', '학생', '가다'], '', '學生'),
      ('ja', ['学校', '学生', '行く'], 'がくせい', ''),
      ('zh-CN', ['学校', '学生', '去'], 'xuésheng', ''),
      ('zh-TW', ['學校', '學生', '去'], 'xuésheng', ''),
      ('yue', ['學校', '學生', '去'], 'hok6 saang1', ''),
      ('es', ['word', 'word', 'verb'], 'reading', ''),
    ]) {
      final parsed = YamlParserService.parseLessonYaml(
        LanguageSupport.of(language).lessonExample(language).markdown,
        language: language,
      );
      final lesson = parsed.lesson;
      expect(lesson.languageKey, Lesson.languageKeyOf(language));
      expect(lesson.title, 'Lesson 1');
      // Japanese shows a kanji too, with its readings.
      final support = LanguageSupport.of(language);
      final kanji = lesson.vocabularies.where((v) => v.isKanjiEntryIn(support));
      expect(
        kanji.map((v) => (v.targetWord, v.onyomi, v.kunyomi, v.translation)),
        [if (language == 'ja') ('食', 'ショク', 'た.べる', 'eat, food')],
      );
      final entries = lesson.vocabularies.where(
        (v) => !v.isKanjiEntryIn(support),
      );
      expect(entries.map((v) => v.targetWord), words);
      expect(entries.map((v) => v.pos), ['nouns', 'nouns', 'verbs']);
      expect(lesson.vocabularies.first.notes, 'Optional notes about the word.');
      if (language != 'es') {
        expect(lesson.vocabularies[1].reading, reading, reason: language);
      }
      expect(lesson.vocabularies[1].hanja, hanja);
      // The word is found in each example, so none is left as a note.
      expect(parsed.sentences, hasLength(2), reason: language);
      expect(
        parsed.sentences.first.notes,
        'Optional notes about the sentence.',
      );
    }
  });

  test('with a dictionary, the import example lists one word alone', () {
    for (final language in LanguageSupport.official) {
      final support = LanguageSupport.of(language);
      expect(support.wordDictionary(language), isNotNull, reason: language);
      final parsed = YamlParserService.parseLessonYaml(
        support.lessonExample(language).markdownWithBareWord('JMdict'),
        language: language,
      );
      expect(parsed.wordsToFill, hasLength(1), reason: language);
      expect(
        parsed.lesson.vocabularies.where((v) => !v.isKanjiEntryIn(support)),
        hasLength(2),
        reason: language,
      );
    }
  });

  group('LanguageSupport.of', () {
    test('finds a language by its code, with or without a region', () {
      expect(LanguageSupport.of('ko'), isA<KoreanSupport>());
      expect(LanguageSupport.of('ko-KR'), isA<KoreanSupport>());
      expect(LanguageSupport.of('zh-TW'), isA<MandarinSupport>());
      expect(LanguageSupport.of('ZH_hant'), isA<MandarinSupport>());
      expect(LanguageSupport.of('cmn-TW'), isA<MandarinSupport>());
      expect(LanguageSupport.of(' ja '), isA<JapaneseSupport>());
    });

    test('Chinese switches to zh-cn or zh-tw for Mandarin and yue for '
        'Cantonese', () {
      const zh = MandarinSupport();
      expect(zh.switchKey('zh'), 'zh-cn');
      expect(zh.switchKey('cmn-CN'), 'zh-cn');
      expect(zh.switchKey('zh-TW'), 'zh-tw');
      expect(zh.switchKey('cmn-TW'), 'zh-tw');
      expect(zh.switchKey('zh-Hant'), 'zh-tw');
      expect(zh.switchKey('zh-SG'), 'zh-sg');
      expect(zh.switchKey('zh-HK'), 'yue');
      expect(zh.switchKey('zh-yue'), 'yue');
      expect(const KoreanSupport().switchKey('ko-KR'), isNull);
      expect(LanguageSupport.neutral.switchKey('de-AT'), isNull);
    });

    test('Mandarin regions share one key for AI instructions, and '
        'Cantonese keeps its own', () {
      for (final language in [
        'zh',
        'zh-CN',
        'zh-TW',
        'zh-Hant',
        'cmn',
        'zh-SG',
        'zh-tw',
        'zh-cn',
      ]) {
        expect(Lesson.aiInstructionsKeyOf(language), 'zh', reason: language);
      }
      for (final language in ['yue', 'zh-HK', 'zh-Hant-MO', 'zh-yue']) {
        expect(Lesson.aiInstructionsKeyOf(language), 'yue', reason: language);
      }
    });

    test('other languages keep their AI instructions under their switch '
        'key', () {
      expect(Lesson.aiInstructionsKeyOf('ko-KR'), 'ko');
      expect(Lesson.aiInstructionsKeyOf('ja'), 'ja');
      expect(Lesson.aiInstructionsKeyOf('de-AT'), 'de');
      // Regions the switch keeps apart keep their own text, for now (#12).
      expect(Lesson.aiInstructionsKeyOf('en-GB'), 'en-gb');
      expect(Lesson.aiInstructionsKeyOf('en-US'), 'en-us');
      expect(Lesson.aiInstructionsKeyOf('pt-BR'), 'pt-br');
    });

    test('is neutral, not Korean, for an unknown or missing language', () {
      for (final language in [null, '', 'es', 'de-CH']) {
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
      // Mandarin and Cantonese each offer the other's reading (#566), and
      // Mandarin Zhuyin.
      expect(LanguageSupport.of('zh').formFields, {
        WordForm.reading,
        WordForm.simplified,
        WordForm.traditional,
        WordForm.jyutping,
        WordForm.zhuyin,
      });
      expect(LanguageSupport.of('zh-HK').formFields, {
        WordForm.reading,
        WordForm.simplified,
        WordForm.traditional,
        WordForm.pinyin,
      });
      expect(LanguageSupport.of('ja').formFields, {
        WordForm.reading,
        WordForm.kanji,
      });
      expect(LanguageSupport.of('es').formFields, {WordForm.reading});
    });

    test('Chinese reads and exports pinyin; others a reading', () {
      expect(LanguageSupport.of('zh').readingLabel, 'Pinyin');
      expect(LanguageSupport.of('zh').readingKey, 'pinyin');
      for (final language in ['ko', 'ja', 'es', null]) {
        final support = LanguageSupport.of(language);
        expect(support.readingLabel, 'Reading');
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
      const zh = MandarinSupport();
      expect(zh.classifyBracket('學生', '学生', 'zh-cn')?.key, 'traditional');
      expect(zh.classifyBracket('学生', '學生', 'zh-tw')?.key, 'simplified');
      expect(zh.classifyBracket('xuésheng', '学生', 'zh')?.key, 'reading');
      expect(zh.classifyBracket('xue2sheng5', '学生', 'zh')?.key, 'reading');
      expect(zh.classifyBracket('student', '学生', 'zh'), isNull);
    });

    test('Chinese shows pinyin with tone numbers with tone marks', () {
      const zh = MandarinSupport();
      expect(zh.displayReading('xue2sheng5', 'zh-CN'), 'xuésheng');
      expect(zh.displayReading('shei2 / shui2', 'zh-TW'), 'shéi / shuí');
      expect(zh.displayReading('xuésheng', 'zh'), 'xuésheng');
      // Not all pinyin: left as it is.
      expect(zh.displayReading('学生 xue2', 'zh'), '学生 xue2');
      expect(LanguageSupport.neutral.displayReading('ma1', 'xx'), 'ma1');
      // Jyutping, whose tone numbers are how it is written.
      for (final language in ['zh-HK', 'zh-yue', 'yue']) {
        expect(
          LanguageSupport.of(language).displayReading('nei5 hou2', language),
          'nei5 hou2',
        );
      }
    });

    test('Cantonese is its own support, whichever way it is written '
        '(#566)', () {
      for (final language in [
        'yue',
        'yue-HK',
        'zh-HK',
        'zh-Hant-MO',
        'zh-yue',
      ]) {
        final support = LanguageSupport.of(language);
        expect(support, isA<CantoneseSupport>(), reason: language);
        expect(Lesson.languageKeyOf(language), 'yue', reason: language);
        expect(support.readingLabel, 'Jyutping');
        expect(support.readingKey, 'jyutping');
        expect(support.otherReadingKey, 'pinyin');
        // Its Han forms are Mandarin's.
        expect(support.knownPieces(['學生']), {'學', '生'});
      }
      for (final language in ['zh', 'zh-TW', 'cmn', 'zh-SG']) {
        final support = LanguageSupport.of(language);
        expect(support, isNot(isA<CantoneseSupport>()), reason: language);
        expect(support.readingLabel, 'Pinyin');
        expect(support.readingKey, 'pinyin');
        expect(support.otherReadingKey, 'jyutping');
      }
    });

    test('Cantonese checks Jyutping as written, with no tone marks', () {
      const yue = CantoneseSupport();
      expect(
        yue
            .checkReading('hok6 saang1', 'hok6 saang1', language: 'yue')
            ?.isRight,
        isTrue,
      );
      expect(
        yue
            .checkReading('hok6 saang2', 'hok6 saang1', language: 'yue')
            ?.isRight,
        isFalse,
      );
      expect(yue.typedReadingPreview('hok6', 'yue'), isNull);
      expect(yue.classifyBracket('hok6 saang1', '學生', 'yue')?.key, 'reading');
      expect(yue.classifyBracket('xuésheng', '學生', 'yue'), isNull);
      expect(yue.classifyBracket('学生', '學生', 'zh-HK')?.key, 'simplified');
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

  group('word identity', () {
    test('a Korean word is compared by its Hangul, its Hanja the form', () {
      const ko = KoreanSupport();
      expect(ko.wordIdentity(word: '사기', reading: '', hanja: '詐欺'), (
        key: '사기',
        form: '詐欺',
        reading: '사기',
      ));
      // A word written in Hanja is its form, and has no reading to go by.
      expect(ko.wordIdentity(word: '學生', reading: '', hanja: ''), (
        key: '學生',
        form: '學生',
        reading: '',
      ));
      expect(ko.wordIdentity(word: '學生', reading: '학생', hanja: ''), (
        key: '학생',
        form: '學生',
        reading: '학생',
      ));
    });

    test('a word of another language is compared by how it is written', () {
      for (final language in ['zh', 'ja', 'es', null]) {
        expect(
          LanguageSupport.of(language)
              .wordIdentity(word: '行', reading: 'xíng', hanja: ''),
          (key: '行', form: '行', reading: 'xíng'),
        );
      }
    });
  });

  group('meanings', () {
    test('English senses drop a leading "to", "be" or article', () {
      expect(LanguageSupport.of('en'), isA<EnglishSupport>());
      const en = EnglishSupport();
      expect(en.senseCore('to be pretty'), 'pretty');
      expect(en.senseCore('the house'), 'house');
      expect(en.senseCore('pretty'), 'pretty');
    });

    test('other languages keep a sense as it is', () {
      for (final language in ['fr', 'ko', 'es', null]) {
        expect(
          LanguageSupport.of(language).senseCore('to be pretty'),
          'to be pretty',
        );
      }
    });

    test('English otherwise has the neutral rules', () {
      const en = EnglishSupport();
      expect(en.formFields, LanguageSupport.neutral.formFields);
      expect(en.readingKey, 'reading');
      expect(en.hasPronunciationLine, isFalse);
    });
  });

  group('search', () {
    test('Korean gives a word its stems; other languages only the word', () {
      expect(
        LanguageSupport.of('ko').searchVariants('학교에서'),
        containsAll(['학교에서', '학교']),
      );
      expect(LanguageSupport.of('ko').searchVariants('すし'), {'すし'});
      expect(LanguageSupport.of('ja').searchVariants('食べる'), {'食べる'});
      expect(LanguageSupport.neutral.searchVariants('houses'), {'houses'});
    });

    test('TextSearch finds a Korean word by its stem, in any lesson', () {
      expect(
        TextSearch.matches(
          query: '먹다',
          targetText: '밥을 먹어요',
          translationText: 'I eat rice',
        ),
        isTrue,
      );
      expect(
        TextSearch.matches(
          query: '学生',
          targetText: '他们是学生们',
          translationText: 'They are students',
        ),
        isTrue,
      );
    });
  });

  group('suggestEmphasis with a target language', () {
    test('a Korean verb is found by its stem and ending', () {
      expect(
        Sentence.suggestEmphasis('밥을 먹어요', '먹다', target: const KoreanSupport()),
        '밥을 **먹어요**',
      );
    });

    test('a word of another language is found whole, without stems', () {
      expect(
        Sentence.suggestEmphasis(
          'Hola, buenas tardes',
          'hola, buenas',
          target: LanguageSupport.of('es'),
        ),
        '**Hola, buenas** tardes',
      );
      expect(
        Sentence.suggestEmphasis(
          '밥을 먹어요',
          '먹다',
          target: LanguageSupport.neutral,
        ),
        '밥을 먹어요',
      );
    });

    test('a translation is still split into its meanings', () {
      expect(
        Sentence.suggestEmphasis('good afternoon, hello', 'hello, afternoon'),
        'good **afternoon**, **hello**',
      );
    });
  });

  group('AI prompt fields', () {
    test('each language describes its own fields', () {
      expect(LanguageSupport.of('ko').aiLessonWordFields, contains('hanja'));
      expect(LanguageSupport.of('zh').aiSectionWordFields, contains('pinyin'));
      expect(LanguageSupport.of('ja').aiLessonWordFields, contains('kana'));
      expect(LanguageSupport.neutral.aiLessonWordFields, isEmpty);
      expect(LanguageSupport.neutral.aiSectionWordFields, isEmpty);
    });

    test('Chinese asks for the characters its region uses', () {
      final zh = LanguageSupport.of('zh');
      expect(
        zh.aiVocabularyYamlFields('zh-TW').instruction,
        contains('traditional'),
      );
      expect(
        zh.aiVocabularyYamlFields('zh-Hant-TW').instruction,
        contains('traditional'),
      );
      expect(
        zh.aiVocabularyYamlFields('zh-CN').instruction,
        contains('simplified'),
      );
      expect(zh.aiVocabularyYamlFields('zh').yaml, contains('pinyin'));
      expect(LanguageSupport.neutral.aiVocabularyYamlFields('es'), (
        instruction: '',
        yaml: '',
      ));
    });

    test('only Korean has a similar-meaning example pair', () {
      expect(LanguageSupport.of('ko').aiSimilarMeaningExample, contains('크다'));
      expect(LanguageSupport.of('zh').aiSimilarMeaningExample, isNull);
    });
  });

  group('AI questions', () {
    test(
      'Korean, Chinese and Japanese have their own questions; others none',
      () {
        expect(LanguageSupport.of('ko').aiQuestions?.name, 'Korean');
        expect(
          LanguageSupport.of('zh-TW').aiQuestions?.name,
          'Mandarin Chinese',
        );
        expect(LanguageSupport.of('ja').aiQuestions?.name, 'Japanese');
        for (final language in ['en', 'es', null]) {
          expect(LanguageSupport.of(language).aiQuestions, isNull);
        }
      },
    );
  });

  group('forms of a word', () {
    test('a Korean word shares its root with its other forms', () {
      const ko = KoreanSupport();
      expect(ko.wordRoots('공부하다'), containsAll([('공부하다', ''), ('공부', '하다')]));
      expect(ko.wordRoots('조용히'), contains(('조용', '히')));
      expect(ko.formsOfEachOther('', '하다'), isTrue);
      expect(ko.formsOfEachOther('', ''), isFalse);
      expect(ko.formsOfEachOther('이', '하다'), isTrue);
      expect(ko.formsOfEachOther('이', ''), isFalse);
    });

    test('other languages have no forms to point out', () {
      for (final language in ['zh', 'ja', 'en', null]) {
        final support = LanguageSupport.of(language);
        expect(support.wordRoots('study'), isEmpty);
        expect(support.formsOfEachOther('', 'ing'), isFalse);
      }
    });
  });

  group('word forms (#517)', () {
    const japanese = JapaneseSupport();
    const chinese = MandarinSupport();
    const korean = KoreanSupport();

    test('a language without rules has none', () {
      for (final support in [LanguageSupport.neutral, const EnglishSupport()]) {
        expect(support.areWordForms('run', 'running'), isFalse);
        expect(support.readingIsWritten, isFalse);
        expect(support.wordFormKeys('running'), ['ru']);
        expect(support.wordFormKeys(''), isEmpty);
      }
    });

    test('Korean: a stem and its conjugations, by first syllable', () {
      expect(korean.areWordForms('아름답다', '아름답고'), isTrue);
      expect(korean.areWordForms('아이', '아'), isFalse);
      // 듣다 and 들어 share 드, the first syllable without its final ㄷ/ㄹ.
      expect(korean.wordFormKeys('듣다'), korean.wordFormKeys('들어'));
      expect(korean.wordFormKeys('water'), ['wa']);
    });

    test('Japanese: conjugations both ways, in kanji or kana', () {
      expect(japanese.areWordForms('食べる', '食べました'), isTrue);
      expect(japanese.areWordForms('食べました', '食べる'), isTrue);
      expect(japanese.areWordForms('たべる', 'たべなかった'), isTrue);
      expect(japanese.areWordForms('飲む', '飲ら'), isFalse);
      expect(japanese.areWordForms('食べる', '食べる'), isFalse);
      expect(japanese.areWordForms('寿司', 'すし'), isFalse);
      expect(japanese.readingIsWritten, isTrue);
      expect(japanese.wordFormKeys('食べる'), containsAll(['食べ', '食']));
      expect(japanese.wordFormKeys('勉強する'), containsAll(['勉強']));
      expect(japanese.wordFormKeys('寿司'), ['寿司']);
    });

    test('Chinese: reduplication, in characters or toneless pinyin', () {
      expect(MandarinSupport.reduplicates('看', '看看'), isTrue);
      expect(MandarinSupport.reduplicates('高兴', '高高兴兴'), isTrue);
      expect(MandarinSupport.reduplicates('研究', '研究研究'), isTrue);
      expect(MandarinSupport.reduplicates('看', '看一看'), isTrue);
      expect(MandarinSupport.reduplicates('看', '看了看'), isTrue);
      expect(MandarinSupport.reduplicates('看', '看了'), isFalse);
      expect(MandarinSupport.reduplicates('看看', '看'), isFalse);
      expect(chinese.areWordForms('kàn', 'kàn kan'), isTrue);
      expect(chinese.areWordForms('kan4', 'kan4 yi5 kan4'), isTrue);
      // Toneless alike is not a form: 拧 níng and nǐng are two words.
      expect(chinese.areWordForms('níng', 'nǐng'), isFalse);
      expect(chinese.wordFormKeys('看看'), contains('看'));
      expect(chinese.wordFormKeys('看一看'), contains('看'));
      expect(chinese.wordFormKeys('高高兴兴'), contains('高兴'));
      expect(chinese.wordFormKeys('研究研究'), contains('研究'));
      expect(chinese.readingIsWritten, isFalse);
    });
  });

  group('known pieces', () {
    test('a Chinese word\'s pieces are the characters of its forms', () {
      final chinese = LanguageSupport.of('zh-TW');
      expect(chinese.hasKnownPieces, isTrue);
      expect(chinese.knownPieces(['学生', '学生', '學生']), {'学', '生', '學'});
      // Letters, digits and punctuation are not pieces.
      expect(chinese.knownPieces(['卡拉OK', '3D', '']), {'卡', '拉'});
    });

    test('a Korean word\'s pieces are its Hanja', () {
      final korean = LanguageSupport.of('ko');
      expect(korean.hasKnownPieces, isTrue);
      expect(korean.knownPiecesName, 'Hanja');
      expect(korean.knownPieces(['학생', '學生']), {'學', '生'});
      expect(korean.knownPieces(['국', '國 / 国']), {'國', '国'});
      // Native words and loanwords have none.
      expect(korean.knownPieces(['나무', '', '커피', 'PC방']), isEmpty);
      // 金 as Korean keyboards type it for 금, and for 김.
      expect(korean.knownPieces(['\u{F90A}']), {'\u{91D1}'});
    });

    test('other languages have none: their new cards are shuffled', () {
      for (final language in ['ja', 'en', null]) {
        final support = LanguageSupport.of(language);
        expect(support.hasKnownPieces, isFalse, reason: '$language');
        expect(support.knownPieces(['学生']), isEmpty, reason: '$language');
      }
    });
  });
}
