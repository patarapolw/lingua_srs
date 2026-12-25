import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/pleco_flashcards.dart';
import 'package:lingua_srs/languages/mandarin/pleco_text.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// The entries of [file]'s frontmatter, by section.
Map<String, dynamic> _vocabulary(PlecoLessonFile file) {
  final json = file.contents.split('\n---\n').first.substring(4);
  return (jsonDecode(json) as Map)['vocabulary'] as Map<String, dynamic>;
}

void main() {
  const export =
      '刺猬[刺蝟]\tci4wei5\tnoun hedgehog\r\n'
      '// HSK/Level 1\r\n'
      '看见[看見]\tkan4//jian5\tverb see\r\n'
      '爱[愛]\tai4\tverb love\r\n'
      '// HSK/Level 2\r\n'
      '冷静[冷靜]\tleng3jing4\tadjective calm\r\n'
      '爱[愛]\tai4\tverb love\r\n'
      '蚕丝[蠶絲]\tcan2si1\r\n';

  group('isExport', () {
    test('tells a Pleco text export', () {
      expect(PlecoText.isExport(export), isTrue);
      // Written by hand: one form of the word, and no definition.
      expect(PlecoText.isExport('// Mine\n\n学生\txue2sheng5\n'), isTrue);
      expect(PlecoText.isExport('学生\txuésheng\tstudent\n'), isTrue);
    });

    test('takes what Pleco\'s manual allows: pinyin or a definition left out, '
        'and English to Chinese cards', () {
      const text =
          '//My Flashcards\n你好\tni3hao3\tHello!\n再见\tzai4jian4\n'
          'cat\t猫\n'
          '//My Other Flashcards\n我们[我們]\two3men3\n早上好\t\tGood morning!\n'
          '晚上好\n';
      expect(PlecoText.isExport(text), isTrue);
      expect(
        PlecoText.cards(text)
            .map((card) => (card.simplified, card.pinyin, card.definition)),
        [
          ('你好', 'ni3hao3', 'Hello!'),
          ('再见', 'zai4jian4', ''),
          ('我们', 'wo3men3', ''),
          ('早上好', '', 'Good morning!'),
          ('晚上好', '', ''),
        ],
      );
    });

    test('from YAML, other lists and text', () {
      for (final text in [
        '',
        '// Only a category\n',
        'vocabulary:\n  words:\n    - zh: 学生\n      en: student\n',
        '食べる\tたべる\tto eat\n',
        '학교\thak1gyo\tschool\n',
        '学生 xue2sheng5 student\n',
        '学校\tgakkō\tschool\n',
        '学生\n学校\n',
        '学生\txue2sheng5\tstudent\nand some text\n',
      ]) {
        expect(PlecoText.isExport(text), isFalse, reason: text);
      }
    });
  });

  test('cards are listed once, with every category they are in', () {
    final cards = PlecoText.cards(export);
    expect(cards.map((card) => (card.simplified, card.categories.join(','))), [
      ('刺猬', ''),
      ('看见', 'HSK/Level 1'),
      ('爱', 'HSK/Level 1,HSK/Level 2'),
      ('冷静', 'HSK/Level 2'),
      ('蚕丝', 'HSK/Level 2'),
    ]);
    expect(cards.first.traditional, '刺蝟');
    expect(cards.last.definition, isEmpty);
  });

  test('makes the lessons the XML of the same cards makes', () {
    String card(
      String sc,
      String tc,
      String pinyin,
      String? defn,
      List<String> categories,
    ) =>
        '<card><entry><headword charset="sc">$sc</headword>'
        '<headword charset="tc">$tc</headword><pron>$pinyin</pron>'
        '${defn == null ? '' : '<defn>$defn</defn>'}</entry>'
        '${categories.map((c) => '<catassign category="$c"/>').join()}</card>';
    final xml =
        '<plecoflash><cards>'
        '${card('看见', '看見', 'kan4//jian5', 'verb see', ['HSK/Level 1'])}'
        '${card('爱', '愛', 'ai4', 'verb love', ['HSK/Level 1', 'HSK/Level 2'])}'
        '${card('冷静', '冷靜', 'leng3jing4', 'adjective calm', ['HSK/Level 2'])}'
        '${card('蚕丝', '蠶絲', 'can2si1', null, ['HSK/Level 2'])}'
        '${card('刺猬', '刺蝟', 'ci4wei5', 'noun hedgehog', [])}'
        '</cards></plecoflash>';
    for (final language in ['zh-CN', 'zh-TW']) {
      // These cards have no dictionary entry, so even their ids are alike.
      Map<String, String> contents(List<PlecoLessonFile> files) => {
        for (final file in files) file.path: file.contents,
      };
      final fromText = PlecoFlashcards.readText(export, language: language);
      expect(
        contents(fromText),
        contents(PlecoFlashcards.read(xml, language: language)),
      );
      expect(fromText.expand((file) => file.reviews), isEmpty);
    }
  });

  group('a card with a Cantonese reading', () {
    // Pleco writes it as Jyutping, in braces after the pinyin.
    const withCantonese =
        '学校[學校]\txue2xiao4{hok6 haau6}\tnoun made-up school\n'
        '去街[去街]\tqu4 jie1{heoi3 gaai1}\t(verb) made-up outing\n'
        '老师[老師]\tlao3shi1\tnoun made-up teacher\n';
    final without = withCantonese.replaceAll(RegExp(r'\{.*?\}'), '');

    test('keeps its pinyin and its Jyutping apart', () {
      expect(
        PlecoText.cards(withCantonese)
            .map((card) => (card.pinyin, card.jyutping)),
        [
          ('xue2xiao4', 'hok6 haau6'),
          ('qu4 jie1', 'heoi3 gaai1'),
          ('lao3shi1', ''),
        ],
      );
    });

    test('makes the same word, with the same id, as without it', () {
      for (final language in ['zh-CN', 'zh-TW']) {
        String contents(String text) => PlecoFlashcards.readText(
          text,
          language: language,
        ).single.contents.replaceAll(RegExp(r'\n *"jyutping": .*'), '');
        expect(contents(withCantonese), contents(without));
      }
    });

    test('is told as an export, with tone numbers or tone marks', () {
      expect(PlecoText.isExport(withCantonese), isTrue);
      expect(
        PlecoText.isExport('学校\txuéxiào{hok6 haau6}\tmade-up school\n'),
        isTrue,
      );
    });
  });

  test('the XML of a card with a Cantonese reading keeps its pinyin', () {
    final file = PlecoFlashcards.read(
      '<plecoflash><cards><card><entry>'
      '<headword charset="sc">学校</headword>'
      '<headword charset="tc">學校</headword>'
      '<pron type="hypy" tones="numbers">xue2xiao4</pron>'
      '<cantopron type="yyjp" tones="numbers">hok6 haau6</cantopron>'
      '<defn>noun made-up school</defn>'
      '</entry></card></cards></plecoflash>',
    ).single;
    final word = (_vocabulary(file)['nouns'] as List).single as Map;
    expect(word['id'], 'pleco-学校-xue2xiao4');
    expect(word['pinyin'], 'xuéxiào');
    expect(word['jyutping'], 'hok6 haau6');
  });

  test('for Taiwan, the word is the traditional headword', () {
    final file = PlecoFlashcards.readText(
      '刺猬[刺蝟]\tci4wei5\tnoun hedgehog\n',
      language: 'zh-TW',
    ).single;
    final lesson = YamlParserService.parseLessonYaml(file.contents).lesson;
    expect(file.path, 'Pleco (Taiwan)/Uncategorized.md');
    expect(lesson.languageKey, 'zh-tw');
    expect(lesson.vocabularies.single.targetWord, '刺蝟');
    expect(lesson.vocabularies.single.simplified, '刺猬');
    expect(lesson.vocabularies.single.reading, 'cìwei');
  });

  test('one word with two definitions is two words', () {
    final words = _vocabulary(
      PlecoFlashcards.readText(
        '行[行]\txing2\tverb go\n行[行]\txing2\tadjective capable\n',
      ).single,
    ).values.expand((entries) => entries as List);
    expect(words.map((word) => (word as Map)['id']), [
      'pleco-行-xing2',
      'pleco-行-xing2-2',
    ]);
  });

  test('gives a definition back the lines the export wrote as spaces', () {
    // As the XML of the same card has it.
    expect(
      PlecoDefinition.withLineBreaks(
        'noun bodyguard  verb (of guards) escort  literary noun shield  '
        'VARIANT OF 保鏢',
      ),
      'noun bodyguard \nverb (of guards) escort \nliterary noun shield \n'
      'VARIANT OF 保鏢',
    );
    // Two spaces in an example's pinyin, or before any other word, stay.
    for (final text in [
      'particle 你啊,  我啊 nǐ a,  wǒ a you and me',
      'noun a word,  verb or not',
      'noun one  two',
      'noun a  verbal thing',
    ]) {
      expect(PlecoDefinition.withLineBreaks(text), text);
    }
    final entries = _vocabulary(
      PlecoFlashcards.readText(
        '保镖[保鏢]\tbao3biao1\tnoun bodyguard  verb protect and escort\n',
      ).single,
    );
    expect((entries['nouns'] as List).single['meaning'], 'bodyguard');
  });

  test('senses on lines of their own are told apart', () {
    // CC-CEDICT's, numbered in Pleco's private-use marks.
    final parsed = PlecoDefinition.parse(
      '\uEAB21\uEAB3 side; edge\uEAB1\uEAB22\uEAB3 border',
      headwords: {'边', '邊'},
    );
    expect(parsed.meaning, 'side; edge; border');
  });
}
