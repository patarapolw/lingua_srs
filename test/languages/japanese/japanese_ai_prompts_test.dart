import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/ai/new_word_suggestions.dart';
import 'package:lingua_srs/services/lesson/vocabulary_section_move.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

/// The AI prompts that write Japanese words ask for `kanji` on a word
/// usually written in kana (すし → 寿司), as well as `reading` on a word
/// written in kanji (#357), and what the AI answers is read back.
void main() {
  final ja = LanguageSupport.of('ja');
  Lesson lesson(String language) =>
      Lesson(title: 'Lesson', targetLanguage: language, vocabularies: []);

  group('the prompts', () {
    test('listing a lesson\'s words asks for reading and kanji', () {
      expect(ja.aiLessonWordFields, contains('"reading"'));
      expect(ja.aiLessonWordFields, contains('"kanji"'));
      expect(ja.aiLessonWordFields, contains('most common kanji form'));
      final prompt = VocabularySectionMove.lessonPrompt(
        '# 食事',
        lesson('ja'),
      ).first.content;
      expect(prompt, contains('"kanji": "…"'));
      expect(prompt, contains('usually written in kana, its most common'));
    });

    test('reading a Vocabulary section takes the kanji it gives', () {
      expect(ja.aiSectionWordFields, contains('"kanji"'));
      expect(ja.aiSectionWordFields, contains('when the section gives'));
      expect(
        VocabularySectionMove.prompt('- すし', lesson('ja')).first.content,
        contains('"kanji": "…"'),
      );
    });

    test('the lesson chat\'s word lists ask for reading and kanji', () {
      final instructions = LessonAiPrompt.vocabularyYamlInstructions(
        lesson('ja'),
      );
      expect(instructions, contains('as it is usually written'));
      expect(instructions, contains('most common kanji form as `kanji`'));
      expect(instructions, contains('      reading: "..."\n'));
      expect(instructions, contains('      kanji: "..."\n'));
    });

    test('a suggested new word may have kanji', () {
      final instructions = NewWordSuggestions.instructions(
        targetLanguage: 'ja',
        meaningLanguage: 'English',
        targetWord: '行く',
        translation: 'to go',
      );
      expect(instructions, contains('`kanji` is for a word written in kana'));
      expect(instructions, contains('  kanji: "..."\n'));

      final split = NewWordSuggestions.otherSensesMessages(
        targetLanguage: 'ja',
        meaningLanguage: 'English',
        targetWord: '行く',
        translation: 'to go',
        savedExamples: const [],
      ).first.content;
      expect(split, contains('"kanji":"..."'));
      expect(split, contains('`kanji` is for a word written in kana'));
    });

    test('name no example words, which the AI could copy', () {
      final prompts = [
        ja.aiLessonWordFields,
        ja.aiSectionWordFields,
        LessonAiPrompt.vocabularyYamlInstructions(lesson('ja')),
        NewWordSuggestions.instructions(
          targetLanguage: 'ja',
          meaningLanguage: 'English',
          targetWord: '行く',
          translation: 'to go',
        ),
      ];
      for (final prompt in prompts) {
        for (final word in ['すし', '寿司', '食べる', 'たべる']) {
          expect(prompt, isNot(contains(word)));
        }
      }
    });

    test('other languages are not asked for kanji', () {
      for (final language in ['ko', 'zh-CN', 'es']) {
        final support = LanguageSupport.of(language);
        expect(support.aiLessonWordFields, isNot(contains('kanji')));
        expect(
          LessonAiPrompt.vocabularyYamlInstructions(lesson(language)),
          isNot(contains('kanji')),
          reason: language,
        );
        expect(
          NewWordSuggestions.instructions(
            targetLanguage: language,
            meaningLanguage: 'English',
            targetWord: 'x',
            translation: 'x',
          ),
          isNot(contains('kanji')),
          reason: language,
        );
      }
    });
  });

  group('the answers', () {
    test('a lesson\'s words keep their kanji', () {
      final reply = VocabularySectionMove.parseReply(
        jsonEncode({
          'words': [
            {
              'section': 'nouns',
              'word': 'すし',
              'meaning': 'sushi',
              'kanji': '寿司',
            },
            {
              'section': 'verbs',
              'word': '食べる',
              'meaning': 'to eat',
              'reading': 'たべる',
            },
          ],
          'notes': '',
        }),
      );
      final [sushi, eat] = reply.words;
      expect(sushi.forms, {'kanji': '寿司'});
      expect(eat.reading, 'たべる');
    });

    test('the lesson chat\'s YAML imports with reading and kanji', () {
      final parsed = YamlParserService.parseLessonYaml('''
vocabulary:
  nouns:
    - target: "すし"
      kanji: "寿司"
      meaning: "sushi"
  verbs:
    - target: "食べる"
      reading: "たべる"
      meaning: "to eat"
''', language: 'ja');
      final [sushi, eat] = parsed.lesson.vocabularies;
      expect(sushi.kanji, '寿司');
      expect(eat.reading, 'たべる');
    });

    test('a suggested new word in kana gets its kanji', () {
      final suggestion = NewWordSuggestions.fromAnswer(
        targetLanguage: 'ja',
        '${NewWordSuggestions.summaryTag}\n\n'
        '```yaml\n'
        'new_word:\n'
        '  target: "ゆく"\n'
        '  meaning: "to pass, to go by"\n'
        '  kanji: "逝く"\n'
        '```\n\n'
        '</details>\n',
      )!;
      expect(suggestion.kanji, '逝く');

      final word = NewWordSuggestions.newWord(
        VocabItem(
          targetWord: '行く',
          translation: 'to go',
          pos: 'verbs',
          reading: 'いく',
          kanji: '往く',
        ),
        suggestion,
        savedExamples: const [],
      );
      expect(word.targetWord, 'ゆく');
      // The suggested kanji, not the other word's.
      expect(word.kanji, '逝く');
    });

    test('a split-off sense reads its kanji', () {
      final [sense] = NewWordSuggestions.parseOtherSenses(
        targetLanguage: 'ja',
        jsonEncode({
          'new_words': [
            {'target': 'すし', 'meaning': 'vinegared rice', 'kanji': '鮨'},
          ],
        }),
        translation: 'sushi',
      );
      expect(sense.kanji, '鮨');
    });

    test('a new word without kanji keeps none from another word', () {
      final suggestion = NewWordSuggestions.fromAnswer(
        targetLanguage: 'ja',
        '```yaml\nnew_word:\n  target: "ゆく"\n  meaning: "to go (literary)"\n```',
      )!;
      expect(suggestion.kanji, isNull);
      final word = NewWordSuggestions.newWord(
        VocabItem(
          targetWord: '行く',
          translation: 'to go',
          pos: 'verbs',
          kanji: '往く',
        ),
        suggestion,
        savedExamples: const [],
      );
      expect(word.kanji, '');
    });
  });
}
