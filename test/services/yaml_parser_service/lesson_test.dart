import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Lesson YAML and Markdown parsing', () {
    const sampleYaml = '''
Lesson: Unit 2::Lesson 1

nouns:
  - ko: 아줌마
    audio: https://example.com/audio1.mp3
    en: middle aged/older woman
    notes: |
      <p>The word "아주머니" is commonly used as well</p>
    examples:
      - ko: 저는 **아줌마**를 위해 문을 열었어요
        en: I opened the door for **an older lady**

verbs:
  - ko: 도착하다
    en: to arrive
    notes: Regular verb
''';

    test('notes may be a string or a list of strings', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
      notes:
        - First paragraph.
        - Second **paragraph**.
      examples:
        - ko: 저는 **배**를 먹었어요
          en: I ate a **pear**
          notes: [One, Two]
    - ko: 사과
      en: apple
      notes: Single note.
---
# Lesson 1
''');
      expect(
        parsed.lesson.vocabularies[0].notes,
        'First paragraph.\n\nSecond **paragraph**.',
      );
      expect(parsed.sentences.single.notes, 'One\n\nTwo');
      expect(parsed.lesson.vocabularies[1].notes, 'Single note.');
    });

    test(
      'an empty Vocabulary section after the title is no lesson content',
      () {
        final parsed = YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
---
# Title

## Vocabulary
''');

        expect(parsed.lesson.title, 'Title');
        expect(parsed.lesson.markdownContent, isEmpty);
      },
    );

    test('filters a final Vocabulary section out of lesson content', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
---
# Title

## Vocabulary

Preview text.
''');

      expect(parsed.lesson.markdownContent, isEmpty);
    });

    test('keeps lesson content after a Vocabulary section', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
---
# Title

## Vocabulary

Preview text.

## Notes

Lesson text.
''');

      expect(parsed.lesson.markdownContent, isNot(contains('Preview text.')));
      expect(parsed.lesson.markdownContent, contains('## Notes'));
      expect(parsed.lesson.markdownContent, contains('Lesson text.'));
    });

    test('keeps a footer after the Vocabulary closing comment', () {
      const source = '''
---
target: ko
vocabulary:
---
# Title

## Vocabulary
Preview text.
<!-- /Vocabulary -->

Footer text.
''';
      for (final markdown in [source, source.replaceAll('\n', '\r\n')]) {
        final parsed = YamlParserService.parseLessonYaml(markdown);
        expect(
          parsed.lesson.markdownContent.replaceAll('\r\n', '\n'),
          '# Title\n\n\nFooter text.',
        );
      }
    });

    test('a Vocabulary closing comment alone leaves no lesson content', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
---
# Title
## Vocabulary
<!-- /Vocabulary -->
''');

      expect(parsed.lesson.markdownContent, isEmpty);
    });

    test('keeps a heading immediately after an empty Vocabulary section', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
---
# Title
## Vocabulary
## Notes
Lesson text.
''');

      expect(parsed.lesson.markdownContent, '# Title\n## Notes\nLesson text.');
    });

    test('ignores a Vocabulary closing comment outside the section', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
---
# Title

<!-- /Vocabulary -->

Lesson text.
''');

      expect(parsed.lesson.markdownContent, contains('<!-- /Vocabulary -->'));
    });

    test('tts is alternate TTS text for vocabulary and examples', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
vocabulary:
  nouns:
    - ko: 3개
      tts: 세 개
      en: three items
      examples:
        - ko: "**3개** 주세요"
          tts: 세 개 주세요
          en: Three, please
---
# Lesson 1
''');
      final three = parsed.lesson.vocabularies.single;
      expect(three.ttsText, '세 개');
      expect(three.speechText, '세 개');
      expect(parsed.sentences.single.ttsText, '세 개 주세요');
      expect(parsed.sentences.single.speechText, '세 개 주세요');
    });

    test('target_text from older exports is still read as TTS text', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
vocabulary:
  nouns:
    - target: 3개
      target_text: 세 개
      meaning: three items
      examples:
        - target: "**3개** 주세요"
          target_text: 세 개 주세요
          translation: Three, please
---
# Lesson 1
''');
      expect(parsed.lesson.vocabularies.single.ttsText, '세 개');
      expect(parsed.sentences.single.ttsText, '세 개 주세요');
    });

    test('ko_text (old name) is TTS text for vocabulary and examples', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
vocabulary:
  nouns:
    - ko: 3개
      ko_text: 세 개
      en: three items
      examples:
        - ko: "**3개** 주세요"
          ko_text: 세 개 주세요
          en: Three, please
    - ko: 배
      en: pear
---
# Lesson 1
''');
      final three = parsed.lesson.vocabularies[0];
      expect(three.targetWord, '3개');
      expect(three.ttsText, '세 개');
      expect(three.speechText, '세 개');
      expect(parsed.sentences.single.targetText, '3개 주세요');
      expect(parsed.sentences.single.speechText, '세 개 주세요');

      final pear = parsed.lesson.vocabularies[1];
      expect(pear.ttsText, isNull);
      expect(pear.speechText, '배');
    });

    test('TTS text survives a JSON round trip under the tts key', () {
      final vocab = VocabItem(
        targetWord: '3개',
        translation: 'three items',
        pos: 'nouns',
        ttsText: '세 개',
      );
      final vocabJson = vocab.toJson();
      expect(vocabJson['tts'], '세 개');
      expect(vocabJson.containsKey('ttsText'), isFalse);
      expect(VocabItem.fromJson(vocabJson).ttsText, '세 개');

      final sentence = Sentence(
        targetText: '3개 주세요',
        translationText: 'Three, please',
        ttsText: '세 개 주세요',
      );
      final sentenceJson = sentence.toJson();
      expect(sentenceJson['tts'], '세 개 주세요');
      expect(sentenceJson.containsKey('ttsText'), isFalse);
      expect(Sentence.fromJson(sentenceJson).speechText, '세 개 주세요');
    });

    test('TTS text saved under the old ttsText key is still read', () {
      final vocabJson = VocabItem(
        targetWord: '3개',
        translation: 'three items',
        pos: 'nouns',
      ).toJson()..remove('tts');
      vocabJson['ttsText'] = '세 개';
      expect(VocabItem.fromJson(vocabJson).ttsText, '세 개');

      final sentenceJson = Sentence(
        targetText: '3개 주세요',
        translationText: 'Three, please',
      ).toJson()..remove('tts');
      sentenceJson['ttsText'] = '세 개 주세요';
      expect(Sentence.fromJson(sentenceJson).ttsText, '세 개 주세요');

      // A tts key written after the rename wins, even when it is empty.
      final both = {...sentenceJson, 'tts': null};
      expect(Sentence.fromJson(both).ttsText, isNull);
    });

    test('Parses lesson title, categories and cards', () {
      final res = YamlParserService.parseLessonYaml(sampleYaml);
      expect(res.lesson.title, 'Unit 2::Lesson 1');
      expect(res.lesson.vocabularies.length, 2);

      final noun = res.lesson.vocabularies[0];
      expect(noun.targetWord, '아줌마');
      expect(noun.translation, 'middle aged/older woman');
      expect(noun.pos, 'nouns');
      expect(noun.effectiveSectionPath, ['nouns']);
      // For nouns: KO -> EN is enabled, EN -> KO is hidden by default
      expect(noun.cardTargetToNative.isEnabled, isTrue);
      expect(noun.cardNativeToTarget.isEnabled, isFalse);

      final verb = res.lesson.vocabularies[1];
      expect(verb.targetWord, '도착하다');
      expect(verb.pos, 'verbs');
      // For verbs: KO -> EN is hidden by default, EN -> KO is enabled
      expect(verb.cardTargetToNative.isEnabled, isFalse);
      expect(verb.cardNativeToTarget.isEnabled, isTrue);
    });

    test('Parses and serializes disambiguation and sentence/card notes', () {
      final parsed = YamlParserService.parseLessonYaml('''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
      disambiguation: fruit
      examples:
        - ko: 저는 **배**를 먹었어요
          en: I ate a **pear**
          notes: Note about this example.
---
# Lesson 1: Notes
''');
      final vocab = parsed.lesson.vocabularies.single;
      final sentence = parsed.sentences.single;
      vocab.cardTargetToNative.backNotes = 'Back note';

      final restoredVocab = VocabItem.fromJson(
        Map<String, dynamic>.from(vocab.toJson()),
      );
      final restoredSentence = Sentence.fromJson(
        Map<String, dynamic>.from(sentence.toJson()),
      );

      expect(restoredVocab.disambiguation, 'fruit');
      expect(restoredVocab.cardTargetToNative.backNotes, 'Back note');
      expect(restoredSentence.notes, 'Note about this example.');
    });

    test(
      'Stores Markdown body while parsing vocabulary and sentence notes',
      () {
        const markdown = '''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
      examples:
        - ko: 저는 **배**를 먹었어요
          en: I ate a **pear**
          notes: This sentence note is imported.
---
# Lesson 1: Pears

## Introduction

The full lesson text remains available to render.
''';
        final parsed = YamlParserService.parseLessonYaml(markdown);

        expect(parsed.lesson.markdownContent, contains('## Introduction'));
        expect(
          parsed.lesson.markdownContent,
          contains('The full lesson text remains available to render.'),
        );
        expect(parsed.lesson.markdownContent, isNot(contains('vocabulary:')));
        expect(
          parsed.sentences.single.notes,
          'This sentence note is imported.',
        );
      },
    );

    test('Accepts empty Markdown vocabulary frontmatter without a body', () {
      const markdown = '---\ntarget: ko\nvocabulary:\n---';

      final parsed = YamlParserService.parseLessonYaml(markdown);

      expect(parsed.lesson.vocabularies, isEmpty);
      expect(parsed.sentences, isEmpty);
      expect(parsed.lesson.markdownContent, isEmpty);
      expect(YamlParserService.hasVocabularyFrontmatter(markdown), isTrue);
    });

    test('Parses Markdown vocabulary frontmatter and lesson hierarchy', () {
      const markdown = r'''
---
lesson: "Lesson 99: This root-level label should not override the heading"
extra:
  - ko: must-not-import
    en: not vocabulary
vocabulary:
  nouns:
    - ko: 목적지
      audio: https://example.com/Lesson1v6.mp3
      en: destination
      examples:
        - ko: 우리가 **목적지**에 거의 도착했어요
          en: We have almost arrived at our **destination**
---
# Lesson 1: \~는 것 Describing Nouns with Verbs

Lesson content is not part of the vocabulary data.
''';

      final result = YamlParserService.parseLessonYaml(
        markdown,
        defaultUnitTitle: 'Unit 2',
      );

      expect(result.lesson.unitTitle, 'Unit 2');
      expect(result.lesson.title, 'Lesson 1: ~는 것 Describing Nouns with Verbs');
      expect(result.lesson.displayTitle, result.lesson.title);
      expect(result.lesson.vocabularies, hasLength(1));
      expect(result.lesson.vocabularies.single.targetWord, '목적지');
      expect(
        result.lesson.vocabularies.any(
          (vocab) => vocab.targetWord == 'must-not-import',
        ),
        isFalse,
      );
      expect(
        result.lesson.vocabularies.single.audioUrl,
        'https://example.com/Lesson1v6.mp3',
      );
      expect(result.sentences, hasLength(1));
      expect(result.lesson.vocabularies.single.sentenceIds, [
        result.sentences.single.id,
      ]);
    });

    test('Markdown can be refused, for adding vocabulary only', () {
      const yaml = 'vocabulary:\n  nouns:\n    - ko: 배\n      en: pear\n';

      expect(
        YamlParserService.parseLessonYaml(
          yaml,
          allowMarkdown: false,
        ).lesson.vocabularies.single.targetWord,
        '배',
      );
      for (final markdown in ['---\n$yaml---\n', '---\n$yaml---\n# Text\n']) {
        expect(
          () =>
              YamlParserService.parseLessonYaml(markdown, allowMarkdown: false),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              YamlParserService.markdownNotAllowed,
            ),
          ),
        );
      }
    });

    test('frontmatter-only Markdown is equivalent to plain YAML', () {
      const yaml = '''
vocabulary:
  nouns:
    - ko: 배
      en: pear
      examples:
        - ko: "**배**를 먹었어요."
          en: I ate a pear.
''';
      final plainYaml = YamlParserService.parseLessonYaml(yaml);
      final markdownFrontmatter = YamlParserService.parseLessonYaml(
        '---\n$yaml---\n',
      );

      expect(markdownFrontmatter.lesson.title, plainYaml.lesson.title);
      expect(
        markdownFrontmatter.lesson.vocabularies.map(
          (vocab) => (vocab.targetWord, vocab.translation, vocab.pos),
        ),
        plainYaml.lesson.vocabularies.map(
          (vocab) => (vocab.targetWord, vocab.translation, vocab.pos),
        ),
      );
      expect(markdownFrontmatter.sentences.length, plainYaml.sentences.length);
      expect(markdownFrontmatter.lesson.markdownContent, isEmpty);
    });

    test('Parses nested sections and creates sense-aware vocabulary IDs', () {
      const frontmatter = '''
---
vocabulary:
  nouns:
    Local:
      - ko: 배
        en: pear
      - ko: 배
        en: boat
    Global:
      - ko: 배
        en: pear
  verbs:
    - id: custom-shared-sense
      ko: 보다
      en: to see
  wildlife:
    animals:
      marine:
        - ko: 고래
          en: whale
---
# Lesson 1: Senses
''';
      final parsed = YamlParserService.parseLessonYaml(frontmatter);
      final pears = parsed.lesson.vocabularies
          .where((vocab) => vocab.translation == 'pear')
          .toList();
      final boat = parsed.lesson.vocabularies.singleWhere(
        (vocab) => vocab.translation == 'boat',
      );
      final explicitlyIdentified = parsed.lesson.vocabularies.singleWhere(
        (vocab) => vocab.targetWord == '보다',
      );
      final deeplyNested = parsed.lesson.vocabularies.singleWhere(
        (vocab) => vocab.targetWord == '고래',
      );

      expect(pears, hasLength(2));
      expect(pears[0].id, pears[1].id);
      expect(pears[0].effectiveSectionPath, ['nouns', 'Local']);
      expect(pears[1].effectiveSectionPath, ['nouns', 'Global']);
      expect(boat.id, isNot(pears[0].id));
      expect(explicitlyIdentified.id, 'custom-shared-sense');
      expect(explicitlyIdentified.idIsExplicit, isTrue);
      expect(deeplyNested.effectiveSectionPath, [
        'wildlife',
        'animals',
        'marine',
      ]);
    });

    test('Splits Unit::Lesson title into hierarchy display fields', () {
      final lesson = YamlParserService.parseLessonYaml(sampleYaml).lesson;

      expect(lesson.title, 'Unit 2::Lesson 1');
      expect(lesson.folderPath, ['Unit 2']);
      expect(lesson.displayTitle, 'Lesson 1');
    });

    test('Uses :: separated lesson paths and keeps slashes literal', () {
      final lesson = Lesson(
        targetLanguage: 'ko',
        title: 'Topic::Subtopic::Lesson A',
      );
      final lessonWithParent = Lesson(
        targetLanguage: 'ko',
        title: 'Subtopic::Lesson B',
        unitTitle: 'Topic',
      );
      final slashed = Lesson(
        targetLanguage: 'ko',
        title: 'Verbs / Adjectives::Lesson C',
      );

      expect(lesson.folderPath, ['Topic', 'Subtopic']);
      expect(lesson.displayTitle, 'Lesson A');
      expect(lessonWithParent.folderPath, ['Topic', 'Subtopic']);
      expect(lessonWithParent.displayTitle, 'Lesson B');
      expect(slashed.folderPath, ['Verbs / Adjectives']);
      expect(slashed.displayTitle, 'Lesson C');
    });

    test('Markdown imports require and read only vocabulary frontmatter', () {
      expect(
        YamlParserService.hasVocabularyFrontmatter(
          '---\ntitle: index\n---\n# Index',
        ),
        isFalse,
      );
      expect(
        () => YamlParserService.parseLessonYaml(
          '---\ntitle: index\n---\n# Index',
        ),
        throwsFormatException,
      );
    });
  });
}
