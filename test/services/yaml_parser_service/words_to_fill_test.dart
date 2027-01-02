import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/services/dictionary/word_fill.dart';
import 'package:lingua_srs/services/lesson/vocabulary_section_move.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// Words a lesson lists without a meaning, and what a dictionary fills in.
void main() {
  const eat = WordFill(
    entry: {
      'id': 'jmdict-1-1',
      'reading': 'たべる',
      'meaning': 'to eat',
      'notes': 'JMdict: Ichidan verb',
      'examples': [
        {'target': '何を**食べる**？', 'meaning': 'What will you eat?'},
      ],
    },
    section: 'verbs',
  );
  const eatKey = '食べる\u0000';
  List<String> askedIn(YamlParseResult parsed) => [
    for (final word in parsed.wordsToFill)
      [
        word.word,
        if (word.reading.isNotEmpty) word.reading,
        ...word.forms.entries.map((form) => '${form.key}=${form.value}'),
      ].join(' '),
  ];
  Map<String, WordFill> fills([WordFill fill = eat]) => {eatKey: fill};

  group('a ## Vocabulary section', () {
    const text = '''
# Eating

## Vocabulary

- 食べる
- すし (寿司)
- 学校（がっこう）—
- Practise these every day.
- 水 - water
''';

    test('asks for the words listed alone, and reads the rest', () {
      final parsed = YamlParserService.parseLessonYaml(text);
      expect(askedIn(parsed), ['食べる', 'すし kanji=寿司', '学校 がっこう']);
      expect(parsed.lesson.vocabularies.single.targetWord, '水');
    });

    test('fills in a word, and keeps the ones left out in the text', () {
      final parsed = YamlParserService.parseLessonYaml(text, fills: fills());
      final word = parsed.lesson.vocabularies.first;
      expect(word.targetWord, '食べる');
      expect(word.id, 'jmdict-1-1');
      expect(word.reading, 'たべる');
      expect(word.translation, 'to eat');
      expect(word.pos, 'verbs');
      expect(word.sentenceIds, hasLength(1));
      expect(word.source!.fromDictionary, isTrue);
      expect(parsed.filledWords, {'jmdict-1-1': eatKey});
      expect(parsed.skippedWords.map((word) => word.word), ['すし', '学校']);
      expect(parsed.lesson.markdownContent, contains('- すし (寿司)'));
      expect(parsed.lesson.markdownContent, isNot(contains('- 食べる')));
    });

    test('what the lesson writes wins, and its notes come first', () {
      final parsed = YamlParserService.parseLessonYaml('''
# Eating

## Vocabulary

### Favourites

- 食べる
  - Note: my note
  - 寿司を食べた。 — I ate sushi.
''', fills: fills());
      final word = parsed.lesson.vocabularies.single;
      expect(word.pos, 'favourites');
      expect(word.notes, 'my note\n\nJMdict: Ichidan verb');
      expect(parsed.sentences.map((s) => s.targetText), ['寿司を食べた。', '何を食べる？']);
    });

    test('lines under a word left out stay with it, not words themselves', () {
      final parsed = YamlParserService.parseLessonYaml('''
# Eating

## Vocabulary

- 食べる
  - 寿司を食べた。 — I ate sushi.
- 食べ物
  - りんご — apple
''', fills: const {});
      expect(parsed.lesson.vocabularies.map((v) => v.targetWord), ['りんご']);
      expect(
        parsed.lesson.markdownContent,
        contains('- 食べる\n  - 寿司を食べた。 — I ate sushi.'),
      );
    });

    test('a table row without a meaning', () {
      const table = '''
# Eating

## Vocabulary

| Word | Meaning |
| --- | --- |
| 食べる | |
| 水 | water |
''';
      expect(askedIn(YamlParserService.parseLessonYaml(table)), ['食べる']);
      final parsed = YamlParserService.parseLessonYaml(table, fills: fills());
      expect(parsed.lesson.vocabularies.map((v) => v.translation), [
        'to eat',
        'water',
      ]);
    });

    test('names the words of a language with no script of its own', () {
      final parsed = YamlParserService.parseLessonYaml(
        '# Animales\n\n## Vocabulary\n\n- gato\n- perro — dog\n',
        language: 'es',
        fills: const {},
      );
      expect(parsed.skippedWords.single.word, 'gato');
      expect(parsed.lesson.vocabularies.single.targetWord, 'perro');
    });
  });

  group('frontmatter', () {
    const text = '''
---
target: ja
vocabulary:
  words:
    - 食べる
    - target: 飲む
  verbs:
    - target: 行く
      meaning: to go
    - id: saved-1
      target: 走る
  kanji:
    - target: 食
      onyomi: ショク
---
# Verbs
''';

    test('asks for entries with neither a meaning nor an id', () {
      final parsed = YamlParserService.parseLessonYaml(text);
      expect(askedIn(parsed), ['食べる', '飲む']);
      // Read as they always were without a dictionary's answer.
      expect(parsed.lesson.vocabularies.map((v) => v.targetWord), [
        '飲む',
        '行く',
        '走る',
        '食',
      ]);
      expect(parsed.skippedWords, isEmpty);
    });

    test('fills in what it can and leaves the others out', () {
      final parsed = YamlParserService.parseLessonYaml(text, fills: fills());
      expect(parsed.lesson.vocabularies.map((v) => (v.targetWord, v.pos)), [
        ('食べる', 'verbs'),
        ('行く', 'verbs'),
        ('走る', 'verbs'),
        // The section of kanji is `character` (#211).
        ('食', 'character'),
      ]);
      expect(parsed.skippedWords.single.word, '飲む');
      expect(parsed.lesson.meaningLanguage, '');
    });

    test('a lesson of filled words alone has English meanings', () {
      final parsed = YamlParserService.parseLessonYaml(
        '---\ntarget: ja\nvocabulary:\n  words:\n    - 食べる\n---\n# Verbs\n',
        fills: fills(),
      );
      expect(parsed.lesson.meaningLanguage, 'en');
    });
  });

  group('kanji', () {
    test('listed alone are asked for as kanji, in both places', () {
      for (final text in [
        '# Kanji\n\n## Vocabulary\n\n### Kanji\n\n- 食\n\n### Verbs\n\n- 食べる\n',
        '---\ntarget: ja\nvocabulary:\n  kanji:\n    - 食\n  verbs:\n'
            '    - 食べる\n---\n# Kanji\n',
      ]) {
        final parsed = YamlParserService.parseLessonYaml(text, fills: fills());
        final kanji = parsed.wordsToFill.where((w) => w.isKanji).single;
        expect(kanji.word, '食');
        // A word's entry for 食 is not the kanji's.
        expect(kanji.key, isNot(const WordToFill('食').key));
        expect(parsed.skippedWords.single.word, '食');
        expect(parsed.lesson.vocabularies.single.targetWord, '食べる');
      }
    });

    test('an on\'yomi outside a kanji section is a word\'s, filled in', () {
      final parsed = YamlParserService.parseLessonYaml(
        '---\ntarget: ja\nvocabulary:\n  verbs:\n    - target: 食べる\n'
        '      onyomi: ショク\n---\n# Verbs\n',
        fills: fills(),
      );
      final word = parsed.lesson.vocabularies.single;
      expect(word.translation, 'to eat');
      expect(word.reading, 'たべる');
      expect(word.onyomi, 'ショク');
      expect(word.isKanjiEntryIn(LanguageSupport.of('ja')), isFalse);
    });
  });

  test('moved into the frontmatter, a word stays as short as it was', () {
    const text = '# Eating\n\n## Vocabulary\n\n- 食べる\n- 水 - water\n';
    final move = VocabularySectionMove.apply(
      text,
      YamlParserService.parseVocabularySection(
        YamlParserService.vocabularySectionOf(text)!,
        targetLanguage: 'ja',
        takeBare: (_) => true,
      ),
    );
    expect(move.added, 2);
    expect(move.text, contains('- target: 食べる\n    - target: 水'));
    expect(askedIn(YamlParserService.parseLessonYaml(move.text)), ['食べる']);
  });
}
