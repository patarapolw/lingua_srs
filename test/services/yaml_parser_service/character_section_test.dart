import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// The `character:` section of a lesson, and the sections that held its
/// characters before (#211).
void main() {
  List<VocabItem> parse(String language, String section, String words) =>
      YamlParserService.parseLessonYaml(
        '---\ntarget: $language\nmeaning: en\nvocabulary:\n'
        '  $section:\n$words---\n# Lesson\n',
      ).lesson.vocabularies;

  VocabItem single(String language, String section, String word) => parse(
    language,
    section,
    '    - target: $word\n      meaning: study\n',
  ).single;

  test('`character:` holds characters in Japanese, Chinese and Korean', () {
    for (final (language, word) in [
      ('ja', '学'),
      ('zh-CN', '学'),
      ('zh-TW', '學'),
      ('yue', '學'),
      ('ko', '學'),
    ]) {
      final entry = single(language, 'character', word);
      expect(entry.isCharacter, isTrue, reason: language);
      expect(entry.sectionPath, ['character'], reason: language);
    }
  });

  test('a kanji has its on\'yomi and kun\'yomi there', () {
    final kanji = parse(
      'ja',
      'character',
      '    - target: 食\n      onyomi: ショク\n      kunyomi: [た.べる, く.う]\n'
          '      meaning: eat, food\n',
    ).single;
    expect(kanji.onyomi, 'ショク');
    expect(kanji.kunyomi, 'た.べる / く.う');
  });

  test('in any other language, `character:` is a section of words', () {
    final word = single('es', 'character', 'héroe');
    expect(word.isCharacter, isFalse);
    expect(word.sectionPath, ['character']);
  });

  test('an old section is read as `character`, each by its language', () {
    for (final (language, section) in [
      ('ja', 'kanji'),
      ('ja', '漢字'),
      ('zh-CN', 'hanzi'),
      ('zh-CN', '汉字'),
      ('zh-TW', '漢字'),
      ('ko', 'hanja'),
      ('ko', '한자'),
      ('ko', '漢字'),
    ]) {
      final entry = single(language, section, '学');
      expect(entry.isCharacter, isTrue, reason: '$language $section');
      expect(entry.sectionPath, ['character'], reason: '$language $section');
      // What the file says stays, to tell an edit from the file's own.
      expect(entry.source!.sectionPath, [section]);
    }
    // Another language's name holds words.
    for (final (language, section) in [
      ('zh-CN', 'kanji'),
      ('ko', 'kanji'),
      ('ja', 'hanzi'),
    ]) {
      final entry = single(language, section, '学');
      expect(entry.isCharacter, isFalse, reason: '$language $section');
      expect(entry.sectionPath, [section]);
    }
  });

  test('a character\'s id is never the word\'s', () {
    final character = single('zh-CN', 'character', '学');
    final word = single('zh-CN', 'verbs', '学');
    expect(character.id, isNot(word.id));
    expect(character.id, startsWith('auto-'));
    expect(
      character.id,
      YamlParserService.generatedVocabId(
        'zh-CN',
        '学',
        'study',
        isCharacter: true,
      ),
    );
    expect(word.id, YamlParserService.generatedVocabId('zh-CN', '学', 'study'));
    // The same character, in its old section or the new one, is one entry.
    expect(single('zh-CN', 'hanzi', '学').id, character.id);
  });

  test('an id written in the file stays', () {
    final entry = parse(
      'ja',
      'character',
      '    - target: 食\n      id: shoku\n      meaning: eat\n',
    ).single;
    expect(entry.id, 'shoku');
    expect(entry.isCharacter, isTrue);
  });

  test('is kept when saved and loaded', () {
    final entry = single('ja', 'character', '学');
    final again = VocabItem.fromJson(entry.toJson());
    expect(again.isCharacter, isTrue);
    expect(
      VocabItem.fromJson(single('ja', 'verbs', '学').toJson()).isCharacter,
      isFalse,
    );
  });
}
