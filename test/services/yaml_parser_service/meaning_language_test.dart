import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// `target:` and `meaning:` name a lesson's languages, and the keys of its
/// words and examples are read by them, for any pair of languages (#352).
void main() {
  YamlParseResult parse(String frontmatter) =>
      YamlParserService.parseLessonYaml('---\n$frontmatter---\n# L\n');

  test('reads target and meaning, at the top and in entries', () {
    final parsed = parse(
      'target: nl\nmeaning: fr\nvocabulary:\n  nouns:\n'
      '    - target: brood\n      meaning: pain\n      examples:\n'
      '        - target: Ik eet **brood**.\n'
      '          meaning: Je mange du **pain**.\n',
    );
    final word = parsed.lesson.vocabularies.single;
    expect(parsed.lesson.targetLanguage, 'nl');
    expect(parsed.lesson.meaningLanguage, 'fr');
    expect(word.targetWord, 'brood');
    expect(word.translation, 'pain');
    expect(parsed.sentences.single.targetText, 'Ik eet brood.');
    expect(parsed.sentences.single.translationText, 'Je mange du pain.');
  });

  test('reads the codes the lesson names, even ones it does not know', () {
    final parsed = parse(
      'target: nl\nmeaning: fr-CA\nvocabulary:\n  nouns:\n'
      '    - nl: brood\n      fr: pain\n      examples:\n'
      '        - nl: Ik eet **brood**.\n'
      '          fr: Je mange du **pain**.\n',
    );
    final word = parsed.lesson.vocabularies.single;
    expect(parsed.lesson.meaningLanguage, 'fr-CA');
    expect(word.targetWord, 'brood');
    expect(word.translation, 'pain');
    expect(parsed.sentences.single.translationText, 'Je mange du pain.');
  });

  test('an en: key is not the meaning of a lesson whose meanings are in '
      'French', () {
    final parsed = parse(
      'target: ko\nmeaning: fr\nvocabulary:\n  nouns:\n'
      '    - ko: 빵\n      en: bread\n',
    );
    expect(parsed.lesson.meaningLanguage, 'fr');
    expect(parsed.lesson.vocabularies.single.targetWord, '빵');
    expect(parsed.lesson.vocabularies.single.translation, '');
  });

  test('without meaning:, a code meaning key names the meaning language', () {
    expect(
      parse('vocabulary:\n  nouns:\n    - ko: 빵\n      en: bread\n')
          .lesson
          .meaningLanguage,
      'en',
    );
    // An English lesson with its meanings in Japanese.
    final english = parse(
      'target: en\nvocabulary:\n  nouns:\n'
      '    - en: bread\n      ja: パン\n',
    );
    expect(english.lesson.meaningLanguage, 'ja');
    expect(english.lesson.vocabularies.single.targetWord, 'bread');
    expect(english.lesson.vocabularies.single.translation, 'パン');
  });

  test('without meaning: or a code key, there is no meaning language', () {
    final lesson = parse(
      'target: ko\nvocabulary:\n  nouns:\n'
      '    - target: 빵\n      meaning: bread\n',
    ).lesson;
    expect(lesson.meaningLanguage, '');
    expect(lesson.hasMeaningLanguage, isFalse);
    expect(lesson.aiMeaningLanguage, 'en');
  });

  test('native: is still read as the meaning language', () {
    expect(
      parse(
        'target: nl\nnative: fr\nvocabulary:\n  nouns:\n'
        '    - target: brood\n      meaning: pain\n',
      ).lesson.meaningLanguage,
      'fr',
    );
  });

  test('a code that is also a field stays the field: id with meaning: id', () {
    final word = parse(
      'target: nl\nmeaning: id\nvocabulary:\n  nouns:\n'
      '    - id: roti\n      target: brood\n      meaning: roti\n',
    ).lesson.vocabularies.single;
    expect(word.id, 'roti');
    expect(word.idIsExplicit, isTrue);
    expect(word.translation, 'roti');
  });

  test('a word gets the same id under zh: and target: in a zh-TW lesson', () {
    String idOf(String key) => parse(
      'target: zh-TW\nvocabulary:\n  nouns:\n'
      '    - $key: 學生\n      meaning: student\n',
    ).lesson.vocabularies.single.id;
    expect(idOf('target'), idOf('zh'));
  });

  test('a lesson keeps its region whatever its keys', () {
    expect(
      parse(
        'target: zh-TW\nvocabulary:\n  nouns:\n'
        '    - target: 學生\n      meaning: student\n',
      ).lesson.targetLanguage,
      'zh-TW',
    );
  });

  test('AI examples are read with target: and meaning:, or older keys', () {
    final examples = YamlParserService.parseExampleSentences(
      'examples:\n'
      '  - target: Ik eet **brood**.\n    meaning: Je mange du **pain**.\n'
      '  - ko: 빵을 **먹어요**.\n    en: I **eat** bread.\n',
    );
    expect(examples.map((e) => e.sentence.targetText), [
      'Ik eet brood.',
      '빵을 먹어요.',
    ]);
    expect(examples.map((e) => e.sentence.translationText), [
      'Je mange du pain.',
      'I eat bread.',
    ]);
  });
}
