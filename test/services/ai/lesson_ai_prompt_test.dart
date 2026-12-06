import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

Lesson buildLesson({String markdown = '## Grammar\n\n-아요 endings'}) => Lesson(
  targetLanguage: 'ko',
  title: 'Unit 1::Lesson 2',
  markdownContent: markdown,
  vocabularies: [
    VocabItem(id: 'v1', targetWord: '사과', translation: 'apple', pos: 'nouns'),
  ],
);

void main() {
  customInstructionsTests();
  group('LessonAiPrompt', () {
    test('discussion ids round-trip and do not clash with vocab ids', () {
      final id = LessonAiPrompt.discussionId('abc:1');

      expect(LessonAiPrompt.isLessonDiscussion(id), isTrue);
      expect(LessonAiPrompt.lessonIdFrom(id), 'abc:1');
      expect(LessonAiPrompt.isLessonDiscussion('vocabId:sentenceId'), isFalse);
    });

    test('prompt includes title, markdown and vocabulary', () {
      final prompt = LessonAiPrompt.systemPrompt(buildLesson());

      expect(prompt, contains('"Lesson 2"'));
      expect(prompt, contains('-아요 endings'));
      expect(prompt, contains('- 사과 — apple'));
      expect(prompt, contains('studying ko with en support'));
    });

    test('prompt works for lessons without Markdown', () {
      final prompt = LessonAiPrompt.systemPrompt(buildLesson(markdown: ''));

      expect(prompt, isNot(contains('Lesson content:')));
      expect(prompt, contains('- 사과 — apple'));
    });

    test('lessons under the limit are sent whole', () {
      final markdown = '## A\n\n${'가나다 ' * 4000}\n\n## B\n\nend';
      final prompt = LessonAiPrompt.systemPrompt(
        buildLesson(markdown: markdown),
      );

      expect(markdown.length, greaterThan(12000));
      expect(prompt, contains(markdown));
      expect(prompt, isNot(contains('omitted')));
    });

    test('long lessons are cut at a line break and list omitted headings', () {
      final markdown =
          '## Intro\n\n${'a\n' * 100}## Late pattern\n\nlast words';
      final clipped = LessonAiPrompt.clipMarkdown(markdown, maxChars: 150);

      expect(clipped, startsWith('## Intro'));
      expect(clipped, contains('is omitted here because it is too long'));
      expect(clipped, contains('Omitted sections: Late pattern'));
      expect(clipped, isNot(contains('last words')));
    });

    test('a long lesson without line breaks is still clipped', () {
      final clipped = LessonAiPrompt.clipMarkdown('a' * 500, maxChars: 100);

      expect(clipped, contains('a' * 100));
      expect(clipped, isNot(contains('a' * 101)));
      expect(clipped, contains('400 characters'));
    });

    test('both question lists offer vocabulary as YAML', () {
      expect(
        LessonAiPrompt.suggestedQuestions(false),
        contains(LessonAiPrompt.vocabularyQuestion),
      );
      expect(
        LessonAiPrompt.suggestedQuestions(true),
        contains(LessonAiPrompt.vocabularyQuestion),
      );
    });

    test('prompt says how to write vocabulary YAML in its languages', () {
      final prompt = LessonAiPrompt.systemPrompt(buildLesson());

      expect(prompt, contains('```yaml'));
      expect(prompt, contains('vocabulary:\n  nouns:\n    - target: "..."'));
      expect(prompt, contains('      meaning: "..."'));
      expect(prompt, contains('`target` is the word'));
      expect(prompt, contains('not in its vocabulary yet'));
      // Not only the fixed question: any request for words to learn.
      expect(prompt, contains('Whenever you give the learner words to learn'));
      expect(LessonAiPrompt.vocabularyQuestion, isNot(contains('YAML')));
      // The translation is asked to emphasize the word too, where it can.
      expect(prompt, contains('          meaning: "... **...** ..."'));
      expect(prompt, contains('In the en translation, also wrap in **bold**'));
      expect(prompt, contains('leave the translation without bold'));
    });

    test('asks to reuse the lesson\'s own sentences as examples', () {
      final prompt = LessonAiPrompt.vocabularyYamlInstructions(buildLesson());
      expect(prompt, contains('look in the lesson content for sentences'));
      expect(prompt, contains('reuse them as its examples'));
      expect(
        prompt,
        contains('only write a new example when the lesson has none'),
      );
    });

    test('finds the vocabulary YAML in an answer', () {
      const answer = '''Here are some words:

```yaml
vocabulary:
  nouns:
    - ko: "배"
      en: "pear"
      examples:
        - ko: "**배**가 달아요."
          en: "The **pear** is sweet."
  verbs:
    - ko: "사다"
      en: "to buy"
```

Edit them as you like.''';
      final yaml = LessonAiPrompt.vocabularyYaml(answer)!;

      expect(yaml, startsWith('vocabulary:\n  nouns:'));
      expect(yaml, endsWith('en: "to buy"\n'));
      expect(yaml, isNot(contains('```')));
      final parsed = YamlParserService.parseLessonYaml(yaml);
      expect(parsed.lesson.vocabularies.map((v) => v.targetWord), ['배', '사다']);
      // The translation's emphasis is kept as the word's own.
      expect(
        parsed
            .lesson
            .vocabularies
            .first
            .sentenceEmphasis
            .values
            .single
            .translation,
        'The **pear** is sweet.',
      );
    });

    test('takes an unlabelled block too, and skips other blocks', () {
      const answer = '''```json
{"vocabulary": []}
```

```
vocabulary:
  nouns:
    - ko: "배"
      en: "pear"
```''';

      expect(
        LessonAiPrompt.vocabularyYaml(answer),
        'vocabulary:\n  nouns:\n    - ko: "배"\n      en: "pear"\n',
      );
    });

    test('an answer without vocabulary YAML has none', () {
      expect(LessonAiPrompt.vocabularyYaml('배 means pear.'), isNull);
      expect(
        LessonAiPrompt.vocabularyYaml('```yaml\nwords:\n  - 배\n```'),
        isNull,
      );
      expect(
        LessonAiPrompt.vocabularyYaml('```dart\nvocabulary: 1\n```'),
        isNull,
      );
    });

    test('AI notes go on every word and on new sentences only', () {
      final parsed = YamlParserService.parseLessonYaml('''vocabulary:
  nouns:
    - ko: "배"
      en: "pear"
      notes: "A fruit."
      examples:
        - ko: "**배**가 달아요."
          en: "The pear is sweet."
        - ko: "**배**를 샀어요."
          en: "I bought a pear."
    - ko: "포도"
      en: "grape"
''');
      LessonAiPrompt.addAiNotes(
        parsed,
        isNew: (sentence) => sentence.targetText != '배가 달아요.',
      );
      final [pear, grape] = parsed.lesson.vocabularies;
      expect(pear.notes, 'A fruit.\n\n${LessonAiPrompt.aiWordNote}');
      expect(grape.notes, LessonAiPrompt.aiWordNote);
      final [sweet, bought] = parsed.sentences;
      // Already in the pool: the learner's own, left as it is.
      expect(sweet.notes, isEmpty);
      expect(bought.notes, LessonAiPrompt.aiSentenceNote);

      // Not added twice.
      LessonAiPrompt.addAiNotes(parsed, isNew: (_) => true);
      expect(pear.notes, 'A fruit.\n\n${LessonAiPrompt.aiWordNote}');
      expect(bought.notes, LessonAiPrompt.aiSentenceNote);
    });

    test('suggested questions differ before and after the first message', () {
      expect(
        LessonAiPrompt.suggestedQuestions(false),
        isNot(equals(LessonAiPrompt.suggestedQuestions(true))),
      );
    });
  });
}

void customInstructionsTests() {
  group('LessonAiPrompt.withInstructions', () {
    test('leaves the prompt alone without instructions', () {
      expect(LessonAiPrompt.withInstructions('base', null), 'base');
      expect(LessonAiPrompt.withInstructions('base', '  \n '), 'base');
    });

    test('adds trimmed instructions after the prompt', () {
      final out = LessonAiPrompt.withInstructions('base', '  Explain as ESL ');
      expect(out, startsWith('base\n\n'));
      expect(out, contains('Explain as ESL'));
    });

    test('persists instructions and clears them when empty', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.saveAiInstructions('  Compare with Japanese ');
      expect(
        await StorageService.loadAiInstructions(),
        'Compare with Japanese',
      );
      await StorageService.saveAiInstructions('   ');
      expect(await StorageService.loadAiInstructions(), '');
    });

    test('adds the language instructions after the general ones', () {
      final out = LessonAiPrompt.withInstructions(
        'base',
        'Explain as ESL',
        languageInstructions: ' Give the meaning of each character ',
        languageName: 'Mandarin Chinese',
      );
      expect(
        out,
        'base\n\n'
        'The learner gave these instructions for how to teach them. Follow '
        'them when they fit the question, but keep the Markdown and YAML '
        'formats above:\n'
        '"""\nExplain as ESL\n"""\n'
        'And these for Mandarin Chinese:\n'
        '"""\nGive the meaning of each character\n"""',
      );
    });

    test('sends the language instructions alone when there are no general '
        'ones', () {
      final out = LessonAiPrompt.withInstructions(
        'base',
        ' ',
        languageInstructions: 'Give Hanja readings',
        languageName: 'Korean',
      );
      expect(out, contains('formats above:\n"""\nGive Hanja readings\n"""'));
      expect(out, isNot(contains('And these for')));
      expect(
        LessonAiPrompt.withInstructions('base', '', languageInstructions: ' '),
        'base',
      );
    });

    test('persists language instructions and drops empty ones', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.saveLanguageAiInstructions({
        'ko': 'Give Hanja readings',
        'zh': 'Explain each character',
      });
      expect(await StorageService.loadLanguageAiInstructions(), {
        'ko': 'Give Hanja readings',
        'zh': 'Explain each character',
      });
      await StorageService.saveLanguageAiInstructions({});
      expect(await StorageService.loadLanguageAiInstructions(), isEmpty);
    });

    test('clips very long instructions', () {
      final out = LessonAiPrompt.withInstructions(
        'base',
        'x' * (LessonAiPrompt.maxInstructionsChars + 50),
      );
      expect(
        out,
        isNot(contains('x' * (LessonAiPrompt.maxInstructionsChars + 1))),
      );
    });
  });
}
