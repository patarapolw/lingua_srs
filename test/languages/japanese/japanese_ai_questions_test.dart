import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/suggested_question_tap.dart';
import 'package:lingua_srs/models/typed_question.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';
import 'package:lingua_srs/services/ai/suggested_question_taps.dart';

/// The questions the AI chats offer for Japanese (#639): a word's own
/// follow-ups after the shared ones, and a kanji entry's in place of them.
void main() {
  List<String> followUps(
    String word, {
    String language = 'ja',
    bool hasSentence = false,
    bool verb = false,
    List<String> categories = const [],
  }) => AiQuestionSuggestions.wordFollowUps(
    language: language,
    word: word,
    hasSentence: hasSentence,
    verbOrAdjective: verb,
    categories: categories,
  );

  List<String> first(
    String word, {
    String language = 'ja',
    bool hasSentence = false,
    List<String> categories = const [],
    Map<String, SuggestedQuestionTap> taps = const {},
  }) => AiQuestionSuggestions.wordFirstQuestions(
    language: language,
    word: word,
    hasSentence: hasSentence,
    verbOrAdjective: false,
    categories: categories,
    taps: taps,
  );

  List<String> shared(String word) => [
    AiQuestionSuggestions.similarIdea,
    AiQuestionSuggestions.soundAlike(word),
    AiQuestionSuggestions.otherUses(word),
    AiQuestionSuggestions.mnemonic(word),
  ];

  const kanji = ['Kanji'];
  const politeness =
      'What politeness level is this sentence in? Show the other levels.';
  const components =
      'What are the components of "食", and how can I remember it?';
  const readings =
      'Which common words use the on\'yomi of "食", and which its kun\'yomi?';
  const lookAlikes = 'Which kanji look like "食", and how do I tell them apart?';
  const quiz = 'Quiz me on "食" with 3 short questions.';

  group('a word', () {
    test(
      'a verb in kanji: the shared questions, its kanji, then its forms',
      () {
        expect(followUps('食べる', hasSentence: true, verb: true), [
          AiQuestionSuggestions.sentenceExpressions,
          ...shared('食べる'),
          politeness,
          'What does each kanji in "食べる" mean, and how does it add to the '
              "word's meaning?",
          'Is each kanji in "食べる" read with its on\'yomi or kun\'yomi? '
              'Is the reading irregular?',
          'Which other common words use the kanji in "食べる"?',
          'How does "食べる" conjugate? Show the main forms.',
          'Quiz me on "食べる" in sentences, 3 questions.',
        ]);
      },
    );

    test('a noun in kanji is asked its politeness, not its forms', () {
      expect(followUps('学生').skip(4), [
        'What does each kanji in "学生" mean, and how does it add to the '
            "word's meaning?",
        'Is each kanji in "学生" read with its on\'yomi or kun\'yomi? '
            'Is the reading irregular?',
        'Which other common words use the kanji in "学生"?',
        'How polite is "学生"? Is there a more polite or more casual word '
            'for it?',
        'Quiz me on "学生" with 3 short questions.',
      ]);
    });

    test('one in hiragana is asked whether it has kanji, not about each', () {
      final questions = followUps('すし');
      expect(
        questions,
        contains('Is "すし" also written in kanji? Which is more common?'),
      );
      expect(questions.join('\n'), isNot(contains('each kanji')));
      expect(questions.join('\n'), isNot(contains('the kanji in')));
    });

    test('one in katakana has nothing about kanji', () {
      for (final word in ['テレビ', 'サボる']) {
        expect(followUps(word).join('\n'), isNot(contains('kanji')));
      }
    });

    test('a new chat still starts with the shared questions', () {
      expect(first('学生'), [
        AiQuestionSuggestions.mnemonic('学生'),
        AiQuestionSuggestions.similarIdea,
        AiQuestionSuggestions.soundAlike('学生'),
        AiQuestionSuggestions.otherUses('学生'),
      ]);
    });
  });

  group('a kanji entry', () {
    test('starts a chat with its own questions, not a word\'s', () {
      expect(first('食', categories: kanji), [
        components,
        readings,
        lookAlikes,
        quiz,
      ]);
    });

    test('with a sentence, is asked about it after its own questions', () {
      expect(first('食', categories: kanji, hasSentence: true), [
        components,
        readings,
        lookAlikes,
        "Break down this sentence's grammar.",
      ]);
      expect(followUps('食', categories: kanji, hasSentence: true), [
        components,
        readings,
        lookAlikes,
        AiQuestionSuggestions.sentenceExpressions,
        politeness,
        quiz,
      ]);
    });

    test('is told by its section, 漢字 too, whatever else it is in', () {
      for (final categories in [
        ['kanji'],
        [' 漢字 '],
        ['nouns', 'Kanji'],
      ]) {
        expect(first('食', categories: categories).first, components);
      }
      expect(first('食', categories: ['nouns']), isNot(contains(components)));
    });

    test('More… lists every one of its questions and no word question', () {
      expect(
        AiQuestionSuggestions.wordQuestions(
          language: 'ja',
          word: '食',
          hasSentence: true,
          verbOrAdjective: false,
          categories: kanji,
        ),
        [
          components,
          readings,
          lookAlikes,
          "Break down this sentence's grammar.",
          AiQuestionSuggestions.sentenceExpressions,
          politeness,
          quiz,
        ],
      );
    });

    test('the question tapped for another kanji comes first (#481)', () {
      final taps = SuggestedQuestionTaps.recordTap(
        const {},
        question: lookAlikes.replaceAll('食', '飲'),
        subject: '飲',
        language: 'ja',
        scope: TypedQuestionScope.word,
        source: SuggestedQuestionSource.fixed,
        turn: SuggestedQuestionTurn.first,
        now: DateTime.utc(2026, 12, 20),
      );
      expect(first('食', categories: kanji, taps: taps), [
        lookAlikes,
        components,
        readings,
        quiz,
      ]);
    });

    test('in a language without questions for one, is asked as a word', () {
      for (final language in ['ko', 'zh', 'yue', 'es']) {
        expect(
          first('食', language: language, categories: kanji),
          first('食', language: language),
          reason: language,
        );
        expect(
          followUps('食', language: language, categories: kanji),
          followUps('食', language: language),
          reason: language,
        );
      }
    });

    test('the AI is told it is a kanji, not a word', () {
      expect(
        AiQuestionSuggestions.wordSubject(
          language: 'ja',
          word: '食',
          translation: 'eat, food',
          categories: kanji,
        ),
        'the Japanese kanji "食" (eat, food)',
      );
      String system(List<String> categories) => AiQuestionSuggestions.aiRequest(
        language: 'ja',
        subject: '食',
        meaningLanguage: 'en',
        question: components,
        answer: 'A roof over food.',
        asked: const [],
        categories: categories,
      ).first.content;
      expect(system(kanji), contains('a kanji on its own, not a word'));
      expect(system(const ['nouns']), isNot(contains('on its own, not')));
    });
  });

  test('only a Japanese kanji entry is called a kanji', () {
    String kind(String language, List<String> categories) =>
        AiQuestionSuggestions.entryKind(
          language: language,
          categories: categories,
        );
    String? note(String language, List<String> categories) =>
        AiQuestionSuggestions.entryInstructions(
          language: language,
          word: '食',
          categories: categories,
        );
    expect(kind('ja', kanji), 'kanji');
    expect(note('ja', kanji), contains('"食" is a kanji'));
    for (final (language, categories) in [
      ('ja', ['nouns']),
      ('ko', kanji),
      ('zh', kanji),
      ('es', kanji),
      ('', kanji),
    ]) {
      expect(kind(language, categories), 'word', reason: language);
      expect(note(language, categories), isNull, reason: language);
    }
  });

  test('a word is taken for a verb or adjective by its kanji and ending', () {
    bool guess(String word, [List<String> categories = const []]) =>
        AiQuestionSuggestions.isVerbOrAdjective(
          language: 'ja',
          word: word,
          categories: categories,
        );
    for (final word in ['食べる', '行く', '高い', '勉強する', '来る']) {
      expect(guess(word), isTrue, reason: word);
    }
    for (final word in ['学生', '一つ', 'すし', 'はる', 'いぬ', 'テレビ']) {
      expect(guess(word), isFalse, reason: word);
    }
    // A known mistake of going by the word, which a part of speech avoids.
    expect(guess('違い'), isTrue);
    expect(guess('違い', ['nouns']), isFalse);
    expect(guess('たべる', ['verbs']), isTrue);
  });

  test('kana and kanji are Japanese text, and Hangul is not', () {
    bool has(String text) =>
        AiQuestionSuggestions.hasTargetText(language: 'ja', text: text);
    expect(has('Is it 丁寧?'), isTrue);
    expect(has('What does です do?'), isTrue);
    expect(has('ショク'), isTrue);
    expect(has('Is it formal?'), isFalse);
    expect(has('먹다'), isFalse);
  });

  test('a lesson can call the language Japanese', () {
    expect(AiQuestionSuggestions.languageCode('Japanese'), 'ja');
    expect(AiQuestionSuggestions.learnerKey('ja-JP'), 'ja');
  });
}
