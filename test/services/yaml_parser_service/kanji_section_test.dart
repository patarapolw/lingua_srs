import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/lesson/vocabulary_section_move.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// Kanji in a `## Vocabulary` section, with their on'yomi and kun'yomi.
void main() {
  VocabItem entry(String line, {String heading = 'Kanji'}) =>
      YamlParserService.parseLessonYaml(
        '# 食事\n\n## Vocabulary\n\n### $heading\n\n$line\n',
        language: 'ja',
      ).lesson.vocabularies.single;
  (String, String, String) readings(VocabItem word) =>
      (word.onyomi, word.kunyomi, word.reading);

  test('readings are told apart by their script, in one bracket or more', () {
    for (final line in [
      '- 食 (ショク, た.べる, く.う) - eat, food',
      '- 食 (ショク) (た.べる / く.う) - eat, food',
      '- 食（ショク、た.べる、く.う） — eat, food',
      '- 食 (た.べる; く.う) [ショク] - eat, food',
    ]) {
      final kanji = entry(line);
      expect(kanji.targetWord, '食', reason: line);
      expect(kanji.translation, 'eat, food', reason: line);
      expect(readings(kanji), ('ショク', 'た.べる / く.う', ''), reason: line);
      expect(kanji.notes, isEmpty, reason: line);
    }
    expect(readings(entry('- 行 (コウ, ギョウ) - go', heading: '漢字')), (
      'コウ / ギョウ',
      '',
      '',
    ));
  });

  test('other brackets stay notes, and words keep their reading', () {
    final kanji = entry('- 食 (ショク) (grade 2) - eat, food');
    expect(readings(kanji), ('ショク', '', ''));
    expect(kanji.notes, 'grade 2');
    expect(readings(entry('- 食堂 (しょくどう) - cafeteria', heading: 'Nouns')), (
      '',
      '',
      'しょくどう',
    ));
  });

  test('a table with columns for them, or one for both', () {
    for (final table in [
      "| Kanji | On'yomi | Kun'yomi | Meaning |\n| --- | --- | --- | --- |\n"
          '| 食 | ショク | た.べる | eat, food |',
      '| 漢字 | 音読み | 訓読み | 意味 |\n| --- | --- | --- | --- |\n'
          '| 食 | ショク | た.べる | eat, food |',
      '| Kanji | On | Kun | Meaning |\n| --- | --- | --- | --- |\n'
          '| 食 | ショク | た.べる | eat, food |',
      '| Kanji | Reading | Meaning |\n| --- | --- | --- |\n'
          '| 食 | ショク、た.べる | eat, food |',
    ]) {
      final kanji = entry(table);
      expect(kanji.targetWord, '食', reason: table);
      expect(kanji.translation, 'eat, food', reason: table);
      expect(readings(kanji), ('ショク', 'た.べる', ''), reason: table);
    }
  });

  test('with readings and no meaning, it is imported without one', () {
    final parsed = YamlParserService.parseLessonYaml(
      '# 食事\n\n## Vocabulary\n\n### Kanji\n\n- 食 (ショク)\n- 飲\n',
      language: 'ja',
      fills: const {},
    );
    expect(readings(parsed.lesson.vocabularies.single), ('ショク', '', ''));
    expect(parsed.skippedWords.single.word, '飲');
  });

  test('moved into the frontmatter, the readings are under their keys', () {
    const text =
        '# 食事\n\n## Vocabulary\n\n### Kanji\n\n'
        '- 食 (ショク, た.べる, く.う) - eat, food\n';
    final move = VocabularySectionMove.apply(
      text,
      YamlParserService.parseVocabularySection(
        YamlParserService.vocabularySectionOf(text)!,
        targetLanguage: 'ja',
      ),
      language: 'ja',
    );
    expect(move.text, contains('onyomi: ショク'));
    expect(
      readings(
        YamlParserService.parseLessonYaml(move.text).lesson.vocabularies.single,
      ),
      ('ショク', 'た.べる / く.う', ''),
    );
  });
}
