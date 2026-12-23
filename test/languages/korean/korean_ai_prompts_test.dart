import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/ai/lesson_ai_prompt.dart';
import 'package:lingua_srs/services/ai/new_word_suggestions.dart';
import 'package:lingua_srs/services/lesson/vocabulary_section_move.dart';

import '../../support/shared_vocab_fixtures.dart';
import '../../support/unit_test_storage.dart';

/// Hangul is its own reading: the AI isn't asked for the reading of a Korean
/// word, and a romanization it gives anyway (들다 "deulda") is dropped
/// (#586). Other languages keep theirs.
void main() {
  setUpUnitTestStorage();

  String splitPrompt(String language, String word) =>
      NewWordSuggestions.otherSensesMessages(
        targetLanguage: language,
        meaningLanguage: 'en',
        targetWord: word,
        translation: 'x',
        savedExamples: const [],
      ).first.content;
  String chatPrompt(String language, String word) =>
      NewWordSuggestions.instructions(
        targetLanguage: language,
        meaningLanguage: 'en',
        targetWord: word,
        translation: 'x',
      );
  Lesson lesson(String language) =>
      Lesson(title: 'L', targetLanguage: language, meaningLanguage: 'en');

  // A language, a word of it, and the reading an AI gives a sense of it.
  const withReading = [
    ('ja', '辛い', 'つらい'),
    ('zh-CN', '行', 'hang2'),
    ('yue', '行', 'hong4'),
    // Hanja has a reading in Hangul.
    ('ko', '學生', '학생'),
    ('ko', '3개', '세 개'),
  ];

  String splitReply(String word, String reading) => jsonEncode({
    'new_words': [
      {'target': word, 'meaning': 'to enter', 'reading': reading},
    ],
  });
  String chatAnswer(String word, String reading) =>
      '${NewWordSuggestions.summaryTag}\n\n'
      '```yaml\n'
      'new_word:\n'
      '  target: "$word"\n'
      '  meaning: "to enter"\n'
      '  reading: "$reading"\n'
      '```\n\n'
      '</details>\n';

  test('a Korean word in Hangul has no reading', () {
    final ko = LanguageSupport.of('ko');
    expect(ko.hasReading('들다'), isFalse);
    for (final word in ['學生', '3개', 'PC방']) {
      expect(ko.hasReading(word), isTrue, reason: word);
    }
    for (final language in ['ja', 'zh-TW', 'yue', 'th', '']) {
      expect(LanguageSupport.of(language).hasReading('x'), isTrue);
    }
  });

  group('the prompts', () {
    test('ask for no reading of a word in Hangul', () {
      expect(splitPrompt('ko', '들다'), isNot(contains('"reading"')));
      expect(splitPrompt('ko', '들다'), isNot(contains('`reading`')));
      expect(chatPrompt('ko', '들다'), isNot(contains('  reading:')));
      expect(chatPrompt('ko', '들다'), isNot(contains('`reading`')));
      expect(
        VocabularySectionMove.lessonPrompt('# 인사', lesson('ko')).first.content,
        isNot(contains('"reading"')),
      );
      expect(
        LessonAiPrompt.vocabularyYamlInstructions(lesson('ko')),
        isNot(contains('reading:')),
      );
    });

    test('ask for the reading of a word that has one', () {
      for (final (language, word, _) in withReading) {
        expect(splitPrompt(language, word), contains('"reading":"..."'));
        expect(splitPrompt(language, word), contains('`reading` only when'));
        expect(chatPrompt(language, word), contains('  reading: "..."\n'));
        expect(chatPrompt(language, word), contains('`reading` only when'));
      }
      for (final language in ['ja', 'zh-CN', 'yue']) {
        expect(
          VocabularySectionMove.lessonPrompt(
            'x',
            lesson(language),
          ).first.content,
          contains('"reading": "…"'),
        );
      }
    });
  });

  group('the answers', () {
    // [saved] is the reading of the word split from.
    void check(
      String language,
      String word,
      String given,
      String expected, {
      String saved = '',
    }) {
      final [sense] = NewWordSuggestions.parseOtherSenses(
        splitReply(word, given),
        targetLanguage: language,
        translation: 'to lift',
      );
      final fromChat = NewWordSuggestions.fromAnswer(
        chatAnswer(word, given),
        targetLanguage: language,
      )!;
      for (final suggestion in [sense, fromChat]) {
        final made = NewWordSuggestions.newWord(
          VocabItem(
            targetWord: word,
            translation: 'to lift',
            pos: 'verbs',
            reading: saved,
          ),
          suggestion,
          savedExamples: const [],
        );
        expect(made.reading, expected, reason: '$language $word');
        expect(made.translation, 'to enter');
      }
    }

    test('a new word in Hangul gets no reading', () {
      check('ko', '들다', 'deulda', '');
      // Nor one saved before this was fixed.
      check('ko', '들다', 'deulda', '', saved: 'deulda');
    });

    test('a romanization of a word in Hanja is not its reading', () {
      check('ko', '學生', 'haksaeng', '');
      check('ko', '學生', 'haksaeng', '학생', saved: '학생');
    });

    test('a new word that has a reading keeps it', () {
      for (final (language, word, reading) in withReading) {
        // Both for a word with a reading and for one that lacks its own.
        check(language, word, reading, reading);
        check(language, word, reading, reading, saved: 'other');
      }
    });

    http.Client answering(String content) => MockClient(
      (_) async => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': content},
              },
            ],
          }),
        ),
        200,
      ),
    );

    test('words listed from a lesson get a reading only if they have '
        'one', () async {
      final provider = await newProvider();
      addTearDown(provider.dispose);
      await provider.setDeepSeekApiKey('sk-test');
      Future<String> readingOf(
        String language,
        String word,
        String given,
      ) async {
        final reading = await provider.generateLessonVocabulary(
          'x',
          lesson(language),
          client: answering(
            jsonEncode({
              'words': [
                {'word': word, 'meaning': 'x', 'reading': given},
              ],
            }),
          ),
        );
        return reading.words.single.reading;
      }

      expect(await readingOf('ko', '들다', 'deulda'), '');
      expect(await readingOf('ko', '學生', 'haksaeng'), '');
      for (final (language, word, reading) in withReading) {
        expect(await readingOf(language, word, reading), reading);
      }
    });

    test('a split asks and reads by the language of the word\'s '
        'lesson', () async {
      final provider = await newProvider();
      addTearDown(provider.dispose);
      await provider.setDeepSeekApiKey('sk-test');
      final saved = await provider.importYaml(
        vocabYamlFor('L', '들다', 'to lift', language: 'ko'),
      );
      final [sense] = await provider.suggestOtherSenses(
        saved.vocabularies.single,
        savedExamples: const [],
        client: answering(splitReply('들다', 'deulda')),
      );
      expect(sense.reading, isEmpty);
    });

    test('a reading that a Vocabulary section gives is kept', () {
      final reply = VocabularySectionMove.parseReply(
        '{"words": [{"word": "들다", "meaning": "to lift", '
        '"reading": "deulda"}]}',
      );
      expect(reply.words.single.reading, 'deulda');
    });
  });
}
