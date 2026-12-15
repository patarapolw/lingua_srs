import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/services/ai/word_ai_prompt.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';

String buildPrompt({String? sentence, String? translation}) =>
    WordAiPrompt.systemPrompt(
      targetLanguage: 'ko',
      meaningLanguage: 'en',
      targetWord: '사과',
      translation: 'apple',
      sentenceTarget: sentence,
      sentenceTranslation: translation,
    );

void main() {
  group('WordAiPrompt.systemPrompt', () {
    test('names the word, its meaning and the example sentence', () {
      final prompt = buildPrompt(
        sentence: '사과를 먹어요.',
        translation: 'I eat an apple.',
      );

      expect(prompt, contains('studying ko with en support'));
      expect(prompt, contains('"사과" is saved with the meaning "apple"'));
      expect(
        prompt,
        contains(
          'Example sentence: "사과를 먹어요." (translation: "I eat an apple.")',
        ),
      );
    });

    test('tells the AI the newest question carries the current sentence', () {
      final prompt = buildPrompt(sentence: '사과를 먹어요.');

      expect(prompt, contains('"${WordAiPrompt.contextLabel}" note'));
      expect(prompt, contains('answer about it, not about an earlier one'));
    });

    test('leaves out every sentence line when there is no sentence', () {
      for (final sentence in [null, '', '   ']) {
        final prompt = buildPrompt(sentence: sentence);

        expect(prompt, isNot(contains('Example sentence')));
        expect(prompt, isNot(contains(WordAiPrompt.contextLabel)));
        expect(prompt, isNot(contains('This sentence')));
        expect(prompt, contains('"사과" is saved with the meaning "apple"'));
      }
    });

    test('gives the reading next to the meaning, when there is one', () {
      String prompt(String reading) => WordAiPrompt.systemPrompt(
        targetLanguage: 'ja',
        meaningLanguage: 'en',
        targetWord: '生',
        translation: 'raw',
        reading: reading,
      );

      expect(
        prompt('なま'),
        contains(
          'Vocabulary: "生" (reading: "なま") is saved with the meaning "raw".',
        ),
      );
      for (final blank in ['', '  ']) {
        expect(
          prompt(blank),
          contains('Vocabulary: "生" is saved with the meaning "raw".'),
        );
        expect(prompt(blank), isNot(contains('reading:')));
      }
    });

    test('the first answer mentions other common senses; later ones if '
        'asked', () {
      String prompt({required bool first}) => WordAiPrompt.systemPrompt(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '行',
        translation: 'to walk',
        reading: 'xing2',
        firstAnswer: first,
      );

      final first = prompt(first: true);
      expect(first, contains('first answer about "行"'));
      expect(first, contains('in one short line'));
      expect(first, contains('that "to walk" does not cover'));
      expect(first, contains('Leave out rare, literary and dialect senses'));
      expect(first, isNot(contains('only when the learner asks')));

      final later = prompt(first: false);
      expect(later, contains('only when the learner asks about them'));
      expect(later, isNot(contains('in one short line')));
    });

    test('trusts the example sentence over the saved meaning (#340)', () {
      // 虚拟 imported from Pleco keeps the verb senses, while its sentences
      // use the adjective, "virtual; fictitious".
      final prompt = WordAiPrompt.systemPrompt(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '虚拟',
        translation: 'make up; fabricate; imitate; simulate',
        sentenceTarget: '这个故事是**虚拟**的。',
        sentenceTranslation: 'This is a fictitious story.',
      );

      expect(prompt, contains('The saved meaning may be the wrong sense'));
      expect(
        prompt,
        contains('Trust the example sentence over the saved meaning'),
      );
      expect(prompt, contains('the sense "虚拟" has in that sentence'));
      expect(prompt, contains('in one short line near the start'));
      // A meaning that fits gets no "matches" line (seen on the phone).
      expect(prompt, contains('When the saved meaning fits, say nothing'));
      expect(prompt, isNot(contains('saved example sentences below')));
    });

    test('trusts the sentence over the saved meaning in every language, '
        'however the meaning was saved', () {
      // A meaning typed in or picked from a dictionary can miss the
      // sentence's sense as well as a Pleco import: 掛ける saved as "to
      // hang", 타다 as "to ride", and a language the app has no support for.
      final cases = [
        ('ja', '掛ける', 'to hang', '電話を**掛ける**。', 'Make a phone call.'),
        ('ko', '타다', 'to ride', '커피를 **타다**', 'make coffee'),
        ('xx', 'foo', 'bar', 'a **foo** sentence', 'a baz sentence'),
      ];
      for (final (language, word, meaning, sentence, translation) in cases) {
        final prompt = WordAiPrompt.systemPrompt(
          targetLanguage: language,
          meaningLanguage: 'en',
          targetWord: word,
          translation: meaning,
          sentenceTarget: sentence,
          sentenceTranslation: translation,
        );
        expect(
          prompt,
          contains('The saved meaning may be the wrong sense of "$word"'),
          reason: language,
        );
        expect(prompt, contains('typed by the learner'), reason: language);
        expect(
          prompt,
          contains('the sense "$word" has in that sentence'),
          reason: language,
        );

        final noSentence = WordAiPrompt.systemPrompt(
          targetLanguage: language,
          meaningLanguage: 'en',
          targetWord: word,
          translation: meaning,
          savedExamples: [sentence],
        );
        expect(
          noSentence,
          contains('trust them over the saved meaning'),
          reason: language,
        );
      }
    });

    test('without a sentence, the saved examples decide the sense and are '
        'not "this sentence"', () {
      String prompt(List<String>? saved) => WordAiPrompt.systemPrompt(
        targetLanguage: 'zh-CN',
        meaningLanguage: 'en',
        targetWord: '供',
        translation: 'supply; feed',
        savedExamples: saved,
      );

      final withSaved = prompt(['**供**不起']);
      expect(
        withSaved,
        contains(
          'Answer questions about this vocabulary '
          'clearly.',
        ),
      );
      expect(withSaved, isNot(contains('example sentence clearly')));
      expect(withSaved, contains('none of them is "this sentence"'));
      expect(withSaved, contains('trust them over the saved meaning'));
      expect(
        withSaved,
        contains('When the saved meaning fits them, say nothing'),
      );
      expect(withSaved, isNot(contains('Trust the example sentence')));

      for (final none in [null, <String>[]]) {
        final bare = prompt(none);
        expect(bare, contains('The saved meaning may be the wrong sense'));
        expect(bare, isNot(contains('"this sentence"')));
        expect(bare, isNot(contains('trust them over')));
        expect(bare, isNot(contains('Trust the example sentence')));
      }
    });

    test('leaves out a blank sentence translation', () {
      final prompt = buildPrompt(sentence: '사과를 먹어요.', translation: '  ');

      expect(prompt, contains('Example sentence: "사과를 먹어요."'));
      expect(prompt, isNot(contains('translation:')));
    });
  });

  group('WordAiPrompt.withCurrentSentence', () {
    final createdAt = DateTime.utc(2026, 10, 31, 9);
    final history = [
      AiDiscussionMessage(
        role: 'user',
        content: 'How does this sentence work?',
      ),
      AiDiscussionMessage(role: 'assistant', content: 'It uses the object -를.'),
      AiDiscussionMessage(
        role: 'user',
        content: 'And this sentence?',
        createdAt: createdAt,
      ),
    ];

    test('puts the current sentence in front of the newest question', () {
      final result = WordAiPrompt.withCurrentSentence(
        history,
        sentenceTarget: '사과가 맛있어요.',
        sentenceTranslation: 'The apple is tasty.',
      );

      expect(
        result.last.content,
        '[Current example sentence: "사과가 맛있어요." '
        '(translation: "The apple is tasty.")]\n\nAnd this sentence?',
      );
      expect(result.last.role, 'user');
      expect(result.last.createdAt, createdAt);
    });

    test('keeps earlier messages as they were asked', () {
      final result = WordAiPrompt.withCurrentSentence(
        history,
        sentenceTarget: '사과가 맛있어요.',
      );

      expect(result, hasLength(history.length));
      expect(result[0].content, 'How does this sentence work?');
      expect(result[1].content, 'It uses the object -를.');
      expect(result.map((m) => m.role), ['user', 'assistant', 'user']);
    });

    test('does not change the saved conversation', () {
      WordAiPrompt.withCurrentSentence(history, sentenceTarget: '사과가 맛있어요.');

      expect(history.last.content, 'And this sentence?');
    });

    test('a new sentence replaces the old one on the newest question', () {
      final first = WordAiPrompt.withCurrentSentence([
        history.first,
      ], sentenceTarget: '사과를 먹어요.');
      expect(first.single.content, contains('사과를 먹어요.'));

      // The saved question carries no note, so a later sentence is not mixed
      // up with the one the first question was asked about.
      final second = WordAiPrompt.withCurrentSentence(
        history,
        sentenceTarget: '사과가 맛있어요.',
      );
      expect(second.last.content, contains('사과가 맛있어요.'));
      expect(second.last.content, isNot(contains('사과를 먹어요.')));
      expect(second.first.content, isNot(contains('Current example sentence')));
    });

    test('a note goes on the last user message, not a trailing answer', () {
      final result = WordAiPrompt.withCurrentSentence([
        ...history,
        AiDiscussionMessage(role: 'assistant', content: 'It is tasty.'),
      ], sentenceTarget: '사과가 맛있어요.');

      expect(result.last.content, 'It is tasty.');
      expect(result[2].content, startsWith('[Current example sentence:'));
    });

    test('leaves the conversation alone without a sentence', () {
      for (final sentence in [null, '', '   ']) {
        final result = WordAiPrompt.withCurrentSentence(
          history,
          sentenceTarget: sentence,
        );

        expect(result.map((m) => m.content), history.map((m) => m.content));
      }
    });

    test('leaves a conversation without a question alone', () {
      final answers = [AiDiscussionMessage(role: 'assistant', content: 'Hi')];

      expect(
        WordAiPrompt.withCurrentSentence(answers, sentenceTarget: '사과'),
        answers,
      );
      expect(
        WordAiPrompt.withCurrentSentence(const [], sentenceTarget: '사과'),
        isEmpty,
      );
    });
  });

  group('Example sentences in YAML', () {
    test('the prompt asks for them in an examples block', () {
      final prompt = buildPrompt();

      expect(prompt, contains('sentences that use "사과"'));
      expect(prompt, contains('examples:\n  - target: "... **...** ..."'));
      expect(prompt, contains('    meaning: "... **...** ..."'));
    });

    test('the YAML is a collapsed copy of sentences in the answer', () {
      final prompt = buildPrompt();

      expect(prompt, contains('never only as YAML'));
      expect(prompt, contains(WordAiPrompt.examplesSummaryTag));
      expect(prompt, contains('```\n\n</details>'));
      // Sentences only when called for, and the YAML only repeats them.
      expect(prompt, contains('most answers need none'));
      expect(prompt, contains('never put a sentence in it that is not in'));
      expect(prompt, isNot(contains('YAML</summary>')));
    });

    group('a word with few example sentences', () {
      String promptWith(int? count) => WordAiPrompt.systemPrompt(
        targetLanguage: 'ko',
        meaningLanguage: 'en',
        targetWord: '사과',
        translation: 'apple',
        sentenceCount: count,
      );

      test('asks for new sentences in every answer', () {
        for (final (count, phrase) in [
          (0, 'no example sentences'),
          (1, 'one example sentence'),
          (2, '2 example sentences'),
        ]) {
          final prompt = promptWith(count);

          expect(prompt, contains('"사과" has only $phrase so far'));
          expect(prompt, contains('In every answer'));
          expect(prompt, isNot(contains('most answers need none')));
          // The new sentences still come with the YAML copy.
          expect(prompt, contains(WordAiPrompt.examplesSummaryTag));
        }
      });

      test('gives sentences only when called for with more', () {
        for (final count in [3, null]) {
          final prompt = promptWith(count);

          expect(prompt, contains('most answers need none'));
          expect(prompt, isNot(contains('In every answer')));
        }
      });
    });

    test('reads the sentences out of a collapsed block', () {
      final examples = WordAiPrompt.examplesYaml(
        '1. **사과**가 맛있어요. — The **apple** is tasty.\n\n'
        '${WordAiPrompt.examplesSummaryTag}\n\n'
        '```yaml\n'
        'examples:\n'
        '  - ko: "**사과**가 맛있어요."\n'
        '    en: "The **apple** is tasty."\n'
        '```\n\n'
        '</details>\n',
      );

      expect(examples.single.sentence.targetText, '사과가 맛있어요.');
    });

    test('reads the sentences out of an answer', () {
      final examples = WordAiPrompt.examplesYaml(
        'Here are more:\n\n'
        '```yaml\n'
        'examples:\n'
        '  - ko: "**사과**가 맛있어요."\n'
        '    en: "The **apple** is tasty."\n'
        '    notes: "Casual polite."\n'
        '  - ko: "**사과** 두 개 주세요."\n'
        '    en: "Two apples, please."\n'
        '```\n'
        'Try saying them aloud.',
      );

      expect(examples, hasLength(2));
      final first = examples.first;
      expect(first.sentence.targetText, '사과가 맛있어요.');
      expect(first.sentence.translationText, 'The apple is tasty.');
      expect(first.sentence.notes, 'Casual polite.');
      expect(first.emphasis.target, '**사과**가 맛있어요.');
      expect(first.emphasis.translation, 'The **apple** is tasty.');
      expect(examples.last.emphasis.translation, 'Two apples, please.');
    });

    test('finds nothing in an answer without the block', () {
      expect(WordAiPrompt.examplesYaml('사과 means apple.'), isEmpty);
      // A vocabulary block is for lesson chats.
      expect(
        WordAiPrompt.examplesYaml(
          '```yaml\nvocabulary:\n  nouns:\n    - ko: "배"\n```\n',
        ),
        isEmpty,
      );
      // A block that cannot be read offers nothing rather than failing.
      expect(
        WordAiPrompt.examplesYaml('```yaml\nexamples: "none"\n```\n'),
        isEmpty,
      );
      expect(
        WordAiPrompt.examplesYaml('```yaml\nexamples:\n  - ko: "a\n```\n'),
        isEmpty,
      );
    });

    test('skips an example without a sentence', () {
      final examples = YamlParserService.parseExampleSentences(
        'examples:\n'
        '  - en: "Only a translation."\n'
        '  - "not a map"\n'
        '  - ko: "**사과**예요."\n',
      );

      expect(examples.map((e) => e.sentence.targetText), ['사과예요.']);
      expect(examples.single.sentence.translationText, '');
    });
  });
}
