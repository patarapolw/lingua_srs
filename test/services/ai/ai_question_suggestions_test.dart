import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/suggested_question_tap.dart';
import 'package:lingua_srs/models/typed_question.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';
import 'package:lingua_srs/services/ai/suggested_question_taps.dart';

List<String> fixedQuestions(int count) => [
  for (var i = 1; i <= count; i++) 'Fixed question $i?',
];

List<String> aiQuestions(int count) => [
  for (var i = 1; i <= count; i++) 'AI question $i?',
];

void main() {
  List<String> first({
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => AiQuestionSuggestions.wordFirstQuestions(
    language: 'ko',
    word: verbOrAdjective ? '먹다' : '사과',
    hasSentence: hasSentence,
    verbOrAdjective: verbOrAdjective,
  );

  List<String> followUps({
    required bool hasSentence,
    required bool verbOrAdjective,
  }) => AiQuestionSuggestions.wordFollowUps(
    language: 'ko',
    word: verbOrAdjective ? '먹다' : '사과',
    hasSentence: hasSentence,
    verbOrAdjective: verbOrAdjective,
  );

  const sentenceGrammar = "Break down this sentence's grammar and particles.";
  const sentenceSpeechLevel =
      'What speech level is this sentence in? Show the other levels.';
  const phrases = 'Which useful phrases from this sentence can I reuse?';
  const similarIdea = 'Which other words express a similar idea?';
  String mnemonic(String word) =>
      'Give me a mnemonic for "$word" based on its etymology.';
  String soundAlike(String word) =>
      'Which words sound like "$word", and how do I tell them apart?';
  String otherUses(String word) => 'What other ways can I use "$word"?';

  group('AiQuestionSuggestions.learnerKey', () {
    test("Mandarin's regions share zh; Cantonese keeps yue (#340)", () {
      for (final language in ['zh', 'zh-TW', 'zh-CN', 'zh-SG', 'zh-tw']) {
        expect(
          AiQuestionSuggestions.learnerKey(language),
          'zh',
          reason: language,
        );
      }
      for (final language in ['yue', 'zh-HK']) {
        expect(
          AiQuestionSuggestions.learnerKey(language),
          'yue',
          reason: language,
        );
      }
    });

    test('other languages keep their key in the language switch', () {
      expect(AiQuestionSuggestions.learnerKey('ko-KR'), 'ko');
      expect(AiQuestionSuggestions.learnerKey('en-GB'), 'en-gb');
      expect(AiQuestionSuggestions.learnerKey('en-US'), 'en-us');
    });

    test('takes an English name as its code', () {
      expect(AiQuestionSuggestions.learnerKey('Korean'), 'ko');
    });
  });

  group('AiQuestionSuggestions.wordFirstQuestions', () {
    test('a Korean word with a sentence starts with a mnemonic and the '
        'sentence', () {
      for (final verb in [true, false]) {
        final word = verb ? '먹다' : '사과';
        expect(first(hasSentence: true, verbOrAdjective: verb), [
          mnemonic(word),
          sentenceGrammar,
          phrases,
          similarIdea,
        ]);
      }
    });

    test('a Korean word without a sentence gets the questions every '
        'language has', () {
      for (final verb in [true, false]) {
        final word = verb ? '먹다' : '사과';
        expect(first(hasSentence: false, verbOrAdjective: verb), [
          mnemonic(word),
          similarIdea,
          soundAlike(word),
          otherUses(word),
        ]);
      }
    });

    test('the questions tapped most in the language come first (#481)', () {
      // As on the phone of #481: in Chinese, "similar idea" is tapped far
      // more than the rest, but came after the sentence's two questions.
      var taps = <String, SuggestedQuestionTap>{};
      for (final (question, word, times) in [
        (similarIdea, '苹果', 3),
        (AiQuestionSuggestions.mnemonic('学习'), '学习', 2),
        (otherUses('苹果'), '苹果', 1),
      ]) {
        for (var i = 0; i < times; i++) {
          taps = SuggestedQuestionTaps.recordTap(
            taps,
            question: question,
            subject: word,
            language: 'zh-CN',
            scope: TypedQuestionScope.word,
            source: SuggestedQuestionSource.fixed,
            turn: SuggestedQuestionTurn.first,
            now: DateTime.utc(2026, 12, 1, i),
          );
        }
      }

      List<String> chinese({
        Map<String, SuggestedQuestionTap> taps = const {},
      }) => AiQuestionSuggestions.wordFirstQuestions(
        language: 'zh-TW',
        word: '一举',
        hasSentence: true,
        verbOrAdjective: false,
        taps: taps,
      );

      // Without counts, "other uses" doesn't make the 4.
      expect(chinese(), isNot(contains(otherUses('一举'))));
      final ranked = chinese(taps: taps);
      expect(ranked.take(3), [similarIdea, mnemonic('一举'), otherUses('一举')]);
      expect(ranked, hasLength(AiQuestionSuggestions.maxQuestions));
      // The sentence's questions were never tapped: their order is kept.
      expect(ranked.last, chinese().elementAt(1));
      // Korean has no counts, so its order stays.
      expect(
        AiQuestionSuggestions.wordFirstQuestions(
          language: 'ko',
          word: '사과',
          hasSentence: false,
          verbOrAdjective: false,
          taps: taps,
        ),
        first(hasSentence: false, verbOrAdjective: false),
      );
      // The More… list starts in the same order.
      expect(
        AiQuestionSuggestions.wordQuestions(
          language: 'zh-TW',
          word: '一举',
          hasSentence: true,
          verbOrAdjective: false,
          taps: taps,
        ).take(4),
        ranked,
      );
    });

    test('Japanese and Spanish words get the same questions', () {
      for (final (language, word) in [('ja', '食べる'), ('es-MX', 'comer')]) {
        expect(
          AiQuestionSuggestions.wordFirstQuestions(
            language: language,
            word: word,
            hasSentence: false,
            verbOrAdjective: false,
          ),
          [mnemonic(word), similarIdea, soundAlike(word), otherUses(word)],
          reason: language,
        );
        expect(
          AiQuestionSuggestions.wordFirstQuestions(
            language: language,
            word: word,
            hasSentence: true,
            verbOrAdjective: true,
          ),
          [
            mnemonic(word),
            "Break down this sentence's grammar.",
            phrases,
            similarIdea,
          ],
          reason: language,
        );
      }
    });

    test('a Mandarin sentence is broken down by its word order', () {
      expect(
        AiQuestionSuggestions.wordFirstQuestions(
          language: 'zh-TW',
          word: '學生',
          hasSentence: true,
          verbOrAdjective: false,
        ),
        [
          mnemonic('學生'),
          "Break down this sentence's word order and grammar.",
          phrases,
          similarIdea,
        ],
      );
    });

    test('never asks for more example sentences', () {
      for (final language in ['ko', 'zh', 'ja']) {
        for (final hasSentence in [true, false]) {
          for (final verb in [true, false]) {
            final questions = [
              ...AiQuestionSuggestions.wordFirstQuestions(
                language: language,
                word: 'w',
                hasSentence: hasSentence,
                verbOrAdjective: verb,
              ),
              ...AiQuestionSuggestions.wordFollowUps(
                language: language,
                word: 'w',
                hasSentence: hasSentence,
                verbOrAdjective: verb,
              ),
            ];
            expect(
              questions.join('\n'),
              isNot(contains('example sentences')),
              reason: language,
            );
          }
        }
      }
    });

    test('a word without a sentence is not asked about the sentence', () {
      for (final verb in [true, false]) {
        final questions = first(hasSentence: false, verbOrAdjective: verb);

        expect(questions.join('\n'), isNot(contains('this sentence')));
      }
    });

    test('is never longer than the most that is shown at once', () {
      for (final hasSentence in [true, false]) {
        for (final verb in [true, false]) {
          final questions = first(
            hasSentence: hasSentence,
            verbOrAdjective: verb,
          );

          expect(
            questions.length <= AiQuestionSuggestions.maxQuestions,
            isTrue,
          );
        }
      }
    });
  });

  group('AiQuestionSuggestions.wordFollowUps', () {
    test('a Korean noun with a sentence: the shared questions, then '
        'Korean ones', () {
      expect(followUps(hasSentence: true, verbOrAdjective: false), [
        phrases,
        similarIdea,
        soundAlike('사과'),
        otherUses('사과'),
        mnemonic('사과'),
        sentenceSpeechLevel,
        'Is "사과" Sino-Korean (Hanja) or native Korean?',
        'What register is "사과"? Is there a more polite word for it?',
        'How is "사과" pronounced? Which sound rules apply?',
        'Quiz me on "사과" with 3 short questions.',
      ]);
    });

    test('a Korean verb is asked about its forms and sounds', () {
      expect(followUps(hasSentence: false, verbOrAdjective: true), [
        similarIdea,
        soundAlike('먹다'),
        otherUses('먹다'),
        mnemonic('먹다'),
        'Is "먹다" Sino-Korean (Hanja) or native Korean?',
        'Is "먹다" irregular? If so, how does it change?',
        'Which sound rules affect "먹다" when it conjugates?',
        'Show "먹다" in the different speech levels.',
        'Quiz me on "먹다" in sentences, 3 questions.',
      ]);
    });

    test('only a Korean verb or adjective is asked about forms and '
        'endings, and only a noun its register', () {
      for (final hasSentence in [true, false]) {
        final noun = followUps(
          hasSentence: hasSentence,
          verbOrAdjective: false,
        ).join('\n');
        final verb = followUps(
          hasSentence: hasSentence,
          verbOrAdjective: true,
        ).join('\n');

        expect(noun, isNot(contains('irregular')));
        expect(noun, isNot(contains('conjugates')));
        expect(noun, isNot(contains('different speech levels')));
        expect(verb, isNot(contains('register')));
      }
    });

    test('a Korean sentence has a speech level whatever the word is', () {
      for (final verb in [true, false]) {
        expect(
          followUps(hasSentence: true, verbOrAdjective: verb),
          contains(sentenceSpeechLevel),
        );
        expect(
          followUps(hasSentence: false, verbOrAdjective: verb),
          isNot(contains(sentenceSpeechLevel)),
        );
      }
    });

    test('a word without a sentence has nothing about a sentence', () {
      for (final language in ['ko', 'zh', 'ja']) {
        for (final verb in [true, false]) {
          final questions = AiQuestionSuggestions.wordFollowUps(
            language: language,
            word: 'w',
            hasSentence: false,
            verbOrAdjective: verb,
          );
          expect(
            questions.join('\n'),
            isNot(contains('this sentence')),
            reason: language,
          );
        }
      }
    });

    test('a French or Spanish word gets only the shared questions', () {
      for (final language in ['fr', 'es']) {
        expect(
          AiQuestionSuggestions.wordFollowUps(
            language: language,
            word: 'w',
            hasSentence: true,
            verbOrAdjective: true,
          ),
          [
            phrases,
            similarIdea,
            soundAlike('w'),
            otherUses('w'),
            mnemonic('w'),
          ],
          reason: language,
        );
      }
    });

    test('leaves the sound rules to the AI to name', () {
      for (final hasSentence in [true, false]) {
        for (final verb in [true, false]) {
          final questions = followUps(
            hasSentence: hasSentence,
            verbOrAdjective: verb,
          ).join('\n');

          expect(questions, isNot(contains('linking')));
          expect(questions, isNot(contains('nasalization')));
        }
      }
    });

    test('has no repeated question', () {
      for (final language in ['ko', 'zh', 'ja']) {
        for (final hasSentence in [true, false]) {
          for (final verb in [true, false]) {
            final questions = AiQuestionSuggestions.wordFollowUps(
              language: language,
              word: 'w',
              hasSentence: hasSentence,
              verbOrAdjective: verb,
            );

            expect(questions.toSet(), hasLength(questions.length));
          }
        }
      }
    });

    test('offers a first question again if it was skipped', () {
      for (final language in ['ko', 'zh', 'ja']) {
        for (final hasSentence in [true, false]) {
          for (final verb in [true, false]) {
            List<String> questions(
              List<String> Function({
                required String language,
                required String word,
                required bool hasSentence,
                required bool verbOrAdjective,
              })
              get,
            ) => get(
              language: language,
              word: 'w',
              hasSentence: hasSentence,
              verbOrAdjective: verb,
            );
            final later = questions(AiQuestionSuggestions.wordFollowUps);

            // The grammar of the sentence is asked once, at the start. All the
            // others can be asked again if they were skipped.
            for (final question in questions(
              AiQuestionSuggestions.wordFirstQuestions,
            )) {
              if (question.contains('Break down')) continue;
              expect(later, contains(question), reason: question);
            }
          }
        }
      }
    });
  });

  group('AiQuestionSuggestions.wordQuestions', () {
    test('a Korean noun with a sentence: every first question, none cut, '
        'then the Korean ones', () {
      expect(
        AiQuestionSuggestions.wordQuestions(
          language: 'ko',
          word: '사과',
          hasSentence: true,
          verbOrAdjective: false,
        ),
        [
          mnemonic('사과'),
          sentenceGrammar,
          phrases,
          similarIdea,
          soundAlike('사과'),
          otherUses('사과'),
          sentenceSpeechLevel,
          'Is "사과" Sino-Korean (Hanja) or native Korean?',
          'What register is "사과"? Is there a more polite word for it?',
          'How is "사과" pronounced? Which sound rules apply?',
          'Quiz me on "사과" with 3 short questions.',
        ],
      );
    });

    test('has every first question and follow-up', () {
      for (final hasSentence in [false, true]) {
        for (final verbOrAdjective in [false, true]) {
          final all = AiQuestionSuggestions.wordQuestions(
            language: 'zh',
            word: '学习',
            hasSentence: hasSentence,
            verbOrAdjective: verbOrAdjective,
          );
          final shown = [
            ...AiQuestionSuggestions.wordFirstQuestions(
              language: 'zh',
              word: '学习',
              hasSentence: hasSentence,
              verbOrAdjective: verbOrAdjective,
            ),
            ...AiQuestionSuggestions.wordFollowUps(
              language: 'zh',
              word: '学习',
              hasSentence: hasSentence,
              verbOrAdjective: verbOrAdjective,
            ),
          ];
          expect(all.toSet(), shown.toSet());
        }
      }
    });

    test("a language's own question tapped often comes before shared ones "
        'not tapped, in the list only (#481)', () {
      const origin = 'Is "사과" Sino-Korean (Hanja) or native Korean?';
      var taps = <String, SuggestedQuestionTap>{};
      for (final (question, word) in [
        ('Is "학교" Sino-Korean (Hanja) or native Korean?', '학교'),
        ('Is "학교" Sino-Korean (Hanja) or native Korean?', '학교'),
        (similarIdea, '학교'),
      ]) {
        taps = SuggestedQuestionTaps.recordTap(
          taps,
          question: question,
          subject: word,
          language: 'ko',
          scope: TypedQuestionScope.word,
          source: SuggestedQuestionSource.fixed,
          turn: SuggestedQuestionTurn.first,
          now: DateTime(2026, 12, 1, 9),
        );
      }

      final all = AiQuestionSuggestions.wordQuestions(
        language: 'ko',
        word: '사과',
        hasSentence: false,
        verbOrAdjective: false,
        taps: taps,
      );
      expect(all.take(3), [origin, similarIdea, mnemonic('사과')]);
      // The chips of a new chat are still the shared questions.
      expect(
        AiQuestionSuggestions.wordFirstQuestions(
          language: 'ko',
          word: '사과',
          hasSentence: false,
          verbOrAdjective: false,
          taps: taps,
        ),
        [similarIdea, mnemonic('사과'), soundAlike('사과'), otherUses('사과')],
      );
    });

    test('none for a lesson with no language', () {
      expect(
        AiQuestionSuggestions.wordQuestions(
          language: '',
          word: '사과',
          hasSentence: false,
          verbOrAdjective: false,
        ),
        isEmpty,
      );
    });
  });

  group('AiQuestionSuggestions.allQuestions', () {
    test("typed ones first, then fixed, then the AI's, each once", () {
      expect(
        AiQuestionSuggestions.allQuestions(
          typed: ['Typed 1?', 'Typed 2?', 'Typed 3?'],
          fixed: [...fixedQuestions(6), 'typed 1'],
          ai: [...aiQuestions(3), 'Fixed question 2'],
        ),
        [
          'Typed 1?',
          'Typed 2?',
          'Typed 3?',
          ...fixedQuestions(6),
          ...aiQuestions(3),
        ],
      );
    });

    test('leaves out questions asked already', () {
      expect(
        AiQuestionSuggestions.allQuestions(
          typed: ['Typed 1?'],
          fixed: fixedQuestions(3),
          asked: ['typed 1', 'Fixed question 2?'],
        ),
        ['Fixed question 1?', 'Fixed question 3?'],
      );
    });

    test('hasMore: only when a question is not shown', () {
      final all = fixedQuestions(5);
      expect(
        AiQuestionSuggestions.hasMore(all: all, shown: fixedQuestions(4)),
        isTrue,
      );
      expect(
        AiQuestionSuggestions.hasMore(
          all: all,
          shown: [...fixedQuestions(5).map((q) => q.toLowerCase())],
        ),
        isFalse,
      );
    });
  });

  group('AiQuestionSuggestions.isVerbOrAdjective', () {
    bool check(
      String word,
      List<String> categories, {
      String language = 'ko',
    }) => AiQuestionSuggestions.isVerbOrAdjective(
      language: language,
      word: word,
      categories: categories,
    );

    test('a category that says verb or adjective settles it', () {
      for (final category in [
        'verbs',
        'Verbs',
        'adjectives',
        'passive verbs',
        'irregular verbs',
      ]) {
        // Whatever the word looks like.
        expect(check('사과', [category]), isTrue, reason: category);
        expect(check('먹다', [category]), isTrue, reason: category);
      }
    });

    test('any of the labels can say it, such as a section', () {
      expect(check('먹히다', ['general', 'verbs', 'passive verbs']), isTrue);
      expect(check('사과', ['food', 'Verbs']), isTrue);
    });

    test('a part of speech that is not a verb settles that too', () {
      for (final category in [
        'nouns',
        'Nouns',
        'adverbs',
        'verbal nouns',
        'numbers',
        'pronouns',
        'particles',
      ]) {
        expect(check('사과', [category]), isFalse, reason: category);
        // Not even a word that ends like a verb.
        expect(check('바다', [category]), isFalse, reason: category);
        expect(check('먹다', [category]), isFalse, reason: category);
      }
    });

    test('verbs win over another label when they disagree', () {
      expect(check('먹다', ['nouns', 'verbs']), isTrue);
    });

    test('a category that is no part of speech leaves it to the word', () {
      for (final category in [
        'food',
        'daily life',
        'general',
        'announcements',
      ]) {
        expect(check('먹다', [category]), isTrue, reason: category);
        expect(check('예쁘다', [category]), isTrue, reason: category);
        expect(check('열심히 하다', [category]), isTrue, reason: category);
        expect(check('사과', [category]), isFalse, reason: category);
      }
    });

    test('a word without any label is told by the word', () {
      expect(check('먹다', const []), isTrue);
      expect(check(' 먹다 ', ['', '  ']), isTrue);
      expect(check('사과', const []), isFalse);
      expect(check('', const []), isFalse);
    });

    test('a noun that ends in 다 is taken for a verb under a category', () {
      // A known mistake of going by the word, which a part of speech avoids.
      expect(check('바다', ['nature']), isTrue);
      expect(check('바다', ['nouns']), isFalse);
    });

    test('in a language with no questions of its own, only a category '
        'tells', () {
      expect(check('comer', ['verbs'], language: 'es'), isTrue);
      expect(check('comer', const [], language: 'es'), isFalse);
      expect(check('먹다', ['verbs'], language: ''), isFalse);
    });
  });

  group('AiQuestionSuggestions language check', () {
    List<String> first(String language) =>
        AiQuestionSuggestions.wordFirstQuestions(
          language: language,
          word: '사과',
          hasSentence: true,
          verbOrAdjective: true,
        );

    test('supports Korean by code, region and name', () {
      for (final language in ['ko', 'KO', ' ko ', 'ko-KR', 'ko_KR', 'Korean']) {
        expect(
          AiQuestionSuggestions.supports(language),
          isTrue,
          reason: language,
        );
        expect(first(language), isNotEmpty, reason: language);
      }
    });

    test('supports Mandarin by code, region and name', () {
      for (final language in [
        'zh',
        'zh-CN',
        'zh-TW',
        'zh_Hant',
        'Chinese',
        'Mandarin',
        'Mandarin Chinese',
      ]) {
        expect(
          AiQuestionSuggestions.supports(language),
          isTrue,
          reason: language,
        );
        expect(
          AiQuestionSuggestions.languageCode(language),
          'zh',
          reason: language,
        );
      }
    });

    test('Mandarin words are asked about characters, pinyin and measure '
        'words, not Korean speech levels', () {
      final noun = AiQuestionSuggestions.wordFollowUps(
        language: 'zh-TW',
        word: '學生',
        hasSentence: false,
        verbOrAdjective: false,
      );
      expect(noun, contains('What does each character in "學生" mean?'));
      expect(noun, contains('Which measure word goes with "學生"?'));
      expect(noun.join(' '), contains('pinyin'));

      final verb = AiQuestionSuggestions.wordFollowUps(
        language: 'zh',
        word: '吃',
        hasSentence: true,
        verbOrAdjective: true,
      );
      expect(verb, contains('How is "吃" used with 了, 过 and complements?'));
      expect(verb.join(' '), isNot(contains('measure word')));
      for (final question in [...noun, ...verb]) {
        expect(question, isNot(contains('speech level')), reason: question);
        expect(question, isNot(contains('Hanja')), reason: question);
      }
    });

    test('a Mandarin word is not guessed to be a verb from how it is '
        'written', () {
      expect(
        AiQuestionSuggestions.isVerbOrAdjective(
          language: 'zh',
          word: '吃',
          categories: const ['food'],
        ),
        isFalse,
      );
      expect(
        AiQuestionSuggestions.isVerbOrAdjective(
          language: 'zh',
          word: '吃',
          categories: const ['verbs'],
        ),
        isTrue,
      );
    });

    test('Han characters are Mandarin text, and Hangul is not', () {
      expect(
        AiQuestionSuggestions.hasTargetText(language: 'zh', text: 'Is 學 used?'),
        isTrue,
      );
      expect(
        AiQuestionSuggestions.hasTargetText(language: 'zh', text: '먹다'),
        isFalse,
      );
    });

    test('supports every language, but not a lesson with none', () {
      for (final language in ['ja', 'es', 'fr', 'en-GB', 'kor']) {
        expect(
          AiQuestionSuggestions.supports(language),
          isTrue,
          reason: language,
        );
        expect(first(language), isNotEmpty, reason: language);
      }
      expect(AiQuestionSuggestions.supports(''), isFalse);
      expect(first(''), isEmpty);
      expect(
        AiQuestionSuggestions.wordFollowUps(
          language: ' ',
          word: '사과',
          hasSentence: true,
          verbOrAdjective: true,
        ),
        isEmpty,
      );
    });

    test('names the subject in the language', () {
      expect(
        AiQuestionSuggestions.wordSubject(
          language: 'ko',
          word: '사과',
          translation: 'apple',
        ),
        'the Korean word "사과" (apple)',
      );
      expect(
        AiQuestionSuggestions.wordSubject(
          language: 'ko',
          word: '사과',
          translation: ' ',
        ),
        'the Korean word "사과"',
      );
      expect(
        AiQuestionSuggestions.lessonSubject(language: 'ko-KR', title: 'Food'),
        'the Korean lesson "Food"',
      );
    });

    test('tells the AI a verb or adjective is in its dictionary form', () {
      expect(
        AiQuestionSuggestions.wordSubject(
          language: 'ko',
          word: '먹다',
          translation: 'to eat',
          verbOrAdjective: true,
        ),
        'the Korean verb or adjective "먹다" (to eat), '
        'given in its dictionary form',
      );
      expect(
        AiQuestionSuggestions.wordSubject(
          language: 'ko',
          word: '먹다',
          translation: '',
          verbOrAdjective: true,
        ),
        'the Korean verb or adjective "먹다", given in its dictionary form',
      );
    });

    test('names another language from its code', () {
      expect(
        AiQuestionSuggestions.wordSubject(
          language: 'ja-JP',
          word: '林檎',
          translation: 'apple',
        ),
        'the Japanese word "林檎" (apple)',
      );
      expect(
        AiQuestionSuggestions.lessonSubject(language: 'es', title: 'Comida'),
        'the Spanish lesson "Comida"',
      );
    });

    test('will not build a request or a subject for a lesson with no '
        'language', () {
      expect(
        () => AiQuestionSuggestions.aiRequest(
          language: '',
          subject: 's',
          meaningLanguage: 'en',
          question: 'q',
          answer: 'a',
          asked: const [],
        ),
        throwsArgumentError,
      );
      expect(
        () => AiQuestionSuggestions.wordSubject(
          language: '',
          word: 'w',
          translation: 'apple',
        ),
        throwsArgumentError,
      );
    });
  });

  group('AiQuestionSuggestions.followUps', () {
    test('shows 3 fixed questions when the AI has none', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(6),
        asked: const [],
      );

      expect(questions, fixedQuestions(3));
    });

    test('one AI question goes after 3 fixed ones', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(6),
        asked: const [],
        ai: aiQuestions(1),
      );

      expect(questions, [...fixedQuestions(3), ...aiQuestions(1)]);
    });

    test('two AI questions go after 2 fixed ones', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(6),
        asked: const [],
        ai: aiQuestions(2),
      );

      expect(questions, [...fixedQuestions(2), ...aiQuestions(2)]);
    });

    test('uses at most 2 of the AI questions', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(6),
        asked: const [],
        ai: aiQuestions(5),
      );

      expect(questions, [...fixedQuestions(2), ...aiQuestions(2)]);
    });

    test('never shows more than 4 whatever it is given', () {
      for (var fixed = 0; fixed <= 8; fixed++) {
        for (var ai = 0; ai <= 6; ai++) {
          final questions = AiQuestionSuggestions.followUps(
            hardcoded: fixedQuestions(fixed),
            asked: const [],
            ai: aiQuestions(ai),
          );

          expect(
            questions.length <= AiQuestionSuggestions.maxQuestions,
            isTrue,
            reason: '$fixed fixed, $ai AI gave ${questions.length}',
          );
        }
      }
    });

    test('shows what there is when there is less than the room', () {
      expect(
        AiQuestionSuggestions.followUps(
          hardcoded: fixedQuestions(1),
          asked: const [],
          ai: aiQuestions(2),
        ),
        [...fixedQuestions(1), ...aiQuestions(2)],
      );
      expect(
        AiQuestionSuggestions.followUps(
          hardcoded: const [],
          asked: const [],
          ai: aiQuestions(1),
        ),
        aiQuestions(1),
      );
      expect(
        AiQuestionSuggestions.followUps(hardcoded: const [], asked: const []),
        isEmpty,
      );
    });

    test('skips fixed questions already asked and fills up with the next', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(5),
        asked: ['Fixed question 1?', 'Fixed question 3?'],
      );

      expect(questions, [
        'Fixed question 2?',
        'Fixed question 4?',
        'Fixed question 5?',
      ]);
    });

    test(
      'a question asked in other letters or punctuation counts as asked',
      () {
        final questions = AiQuestionSuggestions.followUps(
          hardcoded: fixedQuestions(4),
          asked: ['  fixed QUESTION 1 ', 'Fixed question 2!!'],
        );

        expect(questions, ['Fixed question 3?', 'Fixed question 4?']);
      },
    );

    test('drops AI questions that were asked or are already fixed', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(3),
        asked: ['AI question 1?'],
        ai: ['AI question 1?', 'fixed question 2', 'AI question 3?'],
      );

      expect(questions, [...fixedQuestions(3), 'AI question 3?']);
    });

    test('drops repeated and blank AI questions', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: fixedQuestions(3),
        asked: const [],
        ai: ['  ', 'AI question 1?', 'ai question 1', '?!', 'AI question 2?'],
      );

      expect(questions, [...fixedQuestions(2), ...aiQuestions(2)]);
    });

    test('shows a fixed question once even if it is listed twice', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: ['Same?', 'same', 'Other?'],
        asked: const [],
      );

      expect(questions, ['Same?', 'Other?']);
    });

    test('a Korean question is told apart by its letters', () {
      final questions = AiQuestionSuggestions.followUps(
        hardcoded: ['사과는 뭐예요?', '배는 뭐예요?'],
        asked: ['사과는 뭐예요?'],
      );

      expect(questions, ['배는 뭐예요?']);
    });
  });

  group('AiQuestionSuggestions.aiRequest', () {
    List<String> userLines(List<dynamic> messages) =>
        (messages[1].content as String).split('\n');

    test('is a system message and a user message', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 'the Korean word "사과" (apple)',
        meaningLanguage: 'en',
        question: 'How is it used?',
        answer: 'It is a noun.',
        asked: const ['How is it used?'],
      );

      expect(messages.map((m) => m.role), ['system', 'user']);
      expect(messages[0].content, contains('JSON only'));
      expect(messages[0].content, contains('"questions"'));
      expect(messages[0].content, contains('(en)'));
      expect(messages[0].content, contains('learner of Korean'));
      expect(messages[0].content, contains('practical'));
      expect(
        messages[0].content,
        contains('common, natural ways to use a word'),
      );
    });

    test('asks for questions of a few words', () {
      final system = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const [],
      )[0].content;

      expect(system, contains('at most 8 words'));
      expect(system, contains('(about 50 characters)'));
    });

    test('tells the AI what a noun, a verb and a sentence have', () {
      final system = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const [],
      )[0].content;

      expect(system, contains('A noun has a register'));
      expect(system, contains('not speech levels'));
      expect(system, contains('dictionary form has none'));
      expect(system, contains('Say "this sentence" only if an example'));
    });

    test('shows the AI the style of question that is wanted', () {
      final system = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const [],
      )[0].content;

      expect(system, contains('not to be copied'));
      expect(system, contains('"How do I say this politely?"'));
      expect(system, contains('How else can I use this word?'));
      expect(system, contains('"[short phrase]"'));
    });

    test('lists the questions on screen after the ones asked', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const ['Asked?'],
        shown: const ['On screen 1?', 'On screen 2?'],
      );

      expect(userLines(messages).skip(3), [
        'Already asked:',
        '- Asked?',
        'Already on screen:',
        '- On screen 1?',
        '- On screen 2?',
      ]);
      expect(messages[0].content, contains('or is already on screen'));
    });

    test('tells the AI the subject, the last exchange and what was asked', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 'the Korean word "사과" (apple)',
        meaningLanguage: 'en',
        question: 'How is it used?',
        answer: 'It is a noun.',
        asked: const ['Where is it from?', 'How is it used?'],
      );

      expect(userLines(messages), [
        'Subject: the Korean word "사과" (apple)',
        'Last question: How is it used?',
        'Last answer (may be cut off): It is a noun.',
        'Already asked:',
        '- Where is it from?',
        '- How is it used?',
      ]);
    });

    test('includes the example sentence on the card', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const [],
        sentenceTarget: ' 사과를 먹어요. ',
        sentenceTranslation: 'I eat an apple.',
      );

      expect(
        userLines(messages),
        contains(
          'Example sentence on the card: "사과를 먹어요." '
          '(translation: "I eat an apple.")',
        ),
      );
      expect(
        messages[0].content,
        contains('short, specific phrase from the example sentence'),
      );
      expect(messages[0].content, contains('Quote that phrase'));
    });

    test('leaves out a blank sentence and an empty asked list', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const [],
        sentenceTarget: '  ',
        sentenceTranslation: 'ignored',
      );

      expect(messages[1].content, isNot(contains('Example sentence')));
      expect(
        messages[0].content,
        isNot(contains('short, specific phrase from the example sentence')),
      );
      expect(messages[1].content, isNot(contains('Already asked')));
      expect(messages[1].content, isNot(contains('Already on screen')));
    });

    test('cuts a long answer short', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a' * 2000,
        asked: const [],
      );

      expect(messages[1].content, contains('${'a' * 1500}…'));
      expect(messages[1].content, isNot(contains('a' * 1501)));
    });

    test('lists only the 12 latest questions asked', () {
      final messages = AiQuestionSuggestions.aiRequest(
        language: 'ko',
        subject: 's',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: [for (var i = 0; i < 20; i++) 'question $i'],
      );

      final lines = userLines(messages);
      expect(lines, contains('- question 8'));
      expect(lines, contains('- question 19'));
      expect(lines, isNot(contains('- question 7')));
    });
  });

  group('AiQuestionSuggestions.aiRequest in another language', () {
    test('asks a Spanish learner\'s questions with neutral advice', () {
      final system = AiQuestionSuggestions.aiRequest(
        language: 'es-MX',
        subject: 'the Spanish word "comer" (to eat)',
        meaningLanguage: 'en',
        question: 'q',
        answer: 'a',
        asked: const [],
      )[0].content;

      expect(system, contains('learner of Spanish'));
      expect(system, contains('how native speakers actually say it'));
      expect(system, contains('"How else can I use this word?"'));
      expect(system, isNot(contains('speech level')));
      expect(system, isNot(contains('register')));
      expect(system, isNot(contains('measure word')));
    });
  });

  group('AiQuestionSuggestions.parseAiQuestions', () {
    test('reads the questions of a JSON object', () {
      expect(
        AiQuestionSuggestions.parseAiQuestions(
          '{"questions": ["What is 사과?", " Is it polite? "]}',
        ),
        ['What is 사과?', 'Is it polite?'],
      );
    });

    test('reads a bare list and a fenced reply', () {
      expect(AiQuestionSuggestions.parseAiQuestions('["One?", "Two?"]'), [
        'One?',
        'Two?',
      ]);
      expect(
        AiQuestionSuggestions.parseAiQuestions(
          '```json\n{"questions": ["One?"]}\n```',
        ),
        ['One?'],
      );
    });

    test('drops blanks, non-text, repeats and questions that are too long', () {
      final tooLong = 'x' * (AiQuestionSuggestions.maxAiQuestionLength + 1);
      final justRight = 'y' * AiQuestionSuggestions.maxAiQuestionLength;

      expect(
        AiQuestionSuggestions.parseAiQuestions(
          '{"questions": ["", "  ", 3, null, "One?", "one", "$tooLong", '
          '"$justRight"]}',
        ),
        ['One?', justRight],
      );
    });

    test('keeps a question of 80 characters and drops one of 81', () {
      expect(
        AiQuestionSuggestions.parseAiQuestions(
          '{"questions": ["${'a' * 81}", "${'b' * 80}"]}',
        ),
        ['b' * 80],
      );
    });

    test('gives none for a reply that is not what was asked for', () {
      for (final reply in [
        null,
        '',
        'Sure! Here are some questions.',
        '{"questions": ["unfinished"',
        '{"questions": "One?"}',
        '{"other": ["One?"]}',
        '42',
        'null',
      ]) {
        expect(
          AiQuestionSuggestions.parseAiQuestions(reply),
          isEmpty,
          reason: 'reply: $reply',
        );
      }
    });
  });
}
