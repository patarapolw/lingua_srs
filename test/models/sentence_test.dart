import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/languages/korean/korean_support.dart';

import '../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Sentence cloze, emphasis and speech text', () {
    test('Cloze deletion with bold tags', () {
      final sentence = Sentence(
        targetText: '저는 **아줌마**를 위해 문을 열었어요',
        translationText: 'I opened the door for an older lady',
      );

      final cloze = sentence.toCloze(targetWord: '아줌마');
      expect(cloze, '저는 (___)를 위해 문을 열었어요');
    });

    test('Cloze deletion blanks every bold segment', () {
      final sentence = Sentence(
        targetText: '**배**와 **사과**를 먹어요',
        translationText: 'I eat a pear and an apple',
      );

      expect(sentence.toCloze(), '(___)와 (___)를 먹어요');
      expect(Sentence.withoutEmphasis(sentence.targetText), '배와 사과를 먹어요');
    });

    test('suggestEmphasis wraps every occurrence of the word', () {
      expect(
        Sentence.suggestEmphasis(
          '사과를 먹고 사과를 샀어요',
          '사과',
          target: const KoreanSupport(),
        ),
        '**사과**를 먹고 **사과**를 샀어요',
      );
    });

    test('suggestEmphasis wraps each listed meaning', () {
      expect(
        Sentence.suggestEmphasis('I ate an apple and a pear', 'apple, pear'),
        'I ate an **apple** and a **pear**',
      );
      expect(
        Sentence.suggestEmphasis('I ate a plum', 'apple, pear'),
        'I ate a plum',
      );
    });

    test('suggestEmphasis finds a meaning only as a whole word', () {
      String suggest(String text, String meaning) =>
          Sentence.suggestEmphasis(text, meaning);

      expect(
        suggest('That cat is at home', 'at; in'),
        'That cat is **at** home',
      );
      expect(suggest('Because of an article', 'be, art'), isNot(contains('*')));
      expect(suggest('As a rule', 'a'), 'As **a** rule');
      expect(suggest('Two apples', 'apple'), 'Two **apples**');
      expect(suggest('Très étroit, été', 'tr, t'), isNot(contains('*')));
      expect(suggest('Wait (please)!', '(please)'), 'Wait **(please)**!');
      // No spaces between words, or particles joined to them.
      expect(suggest('我吃苹果', '苹果'), '我吃**苹果**');
      expect(suggest('사과를 먹어요', '사과'), '**사과**를 먹어요');
    });

    test('suggestEmphasis merges overlaps and keeps existing emphasis', () {
      expect(
        Sentence.suggestEmphasis('an abc here', 'ab, abc'),
        'an **abc** here',
      );
      expect(
        Sentence.suggestEmphasis(
          '저는 **배**를 먹어요',
          '사과',
          target: const KoreanSupport(),
        ),
        '저는 **배**를 먹어요',
      );
    });

    test('suggestEmphasis matches conjugated Korean verbs', () {
      expect(
        Sentence.suggestEmphasis(
          '우리는 정각에 도착했어요',
          '도착하다',
          target: const KoreanSupport(),
        ),
        '우리는 정각에 **도착했어요**',
      );
    });

    test('Cloze deletion with conjugated verb stems', () {
      final sentence = Sentence(
        targetText: '우리는 공항에 정각에 도착했어요',
        translationText: 'We arrived at the airport on time',
      );

      final cloze = sentence.toCloze(targetWord: '도착하다');
      expect(cloze, '우리는 공항에 정각에 (___)');
    });

    test('Clean text for speech removes markdown', () {
      final raw = '저는 **아줌마**를 위해 [___] 문을 열었어요';
      final clean = Sentence.cleanForSpeech(raw);
      expect(clean, '저는 아줌마를 위해 문을 열었어요');
    });

    test('Clean text for speech skips full-width and square asides', () {
      expect(Sentence.cleanForSpeech('垃圾（lājī）'), '垃圾');
      expect(Sentence.cleanForSpeech('먹다 [to eat]'), '먹다');
      expect(Sentence.cleanForSpeech('食べる［たべる］'), '食べる');
      expect(Sentence.cleanForSpeech('【注意】気をつけて'), '気をつけて');
    });

    test('Clean text for speech keeps the text of a markdown link', () {
      expect(
        Sentence.cleanForSpeech('[사과](https://example.com)를 먹어요'),
        '사과를 먹어요',
      );
    });

    test('Clean text for speech pauses between alternatives', () {
      expect(Sentence.cleanForSpeech('은/는'), '은, 는');
      expect(Sentence.cleanForSpeech('가다 / 오다'), '가다, 오다');
      expect(Sentence.cleanForSpeech('이／가'), '이, 가');
      expect(Sentence.cleanForSpeech('this | that'), 'this, that');
      expect(Sentence.cleanForSpeech('가다 → 갔어요'), '가다, 갔어요');
    });

    test('Clean text for speech keeps a slash between digits', () {
      expect(Sentence.cleanForSpeech('1/2'), '1/2');
      expect(Sentence.cleanForSpeech('3/14에 만나요'), '3/14에 만나요');
    });

    test('Clean text for speech drops a pause left at either end', () {
      expect(Sentence.cleanForSpeech('/는'), '는');
      expect(Sentence.cleanForSpeech('(을)/를'), '를');
      expect(Sentence.cleanForSpeech('먹다 / (to eat)'), '먹다');
      expect(Sentence.cleanForSpeech('사과 (apple), 배'), '사과, 배');
    });

    test('Clean text for speech skips bracketed asides', () {
      expect(Sentence.cleanForSpeech('먹다 (to eat)'), '먹다');
      expect(
        Sentence.cleanForSpeech('저는 (I) **사과**(apple)를 먹어요'),
        '저는 사과를 먹어요',
      );
      // Non-greedy: text between two groups of brackets is kept.
      expect(Sentence.cleanForSpeech('(a) 가 (b) 나'), '가 나');
      expect(Sentence.cleanForSpeech('(only a note)'), isEmpty);
    });

    test('Clean text for speech can keep brackets for display callers', () {
      expect(
        Sentence.cleanForSpeech('먹다 (to eat)', skipBrackets: false),
        '먹다 (to eat)',
      );
      // Cloze blanks are never spoken, brackets or not.
      expect(
        Sentence.cleanForSpeech('밥을 (___) 먹어요', skipBrackets: false),
        '밥을  먹어요',
      );
      // Marks between alternatives are kept too.
      expect(Sentence.cleanForSpeech('은/는', skipBrackets: false), '은/는');
    });

    test('A sentence recording can be switched off, keeping its URL', () {
      final sentence = Sentence(
        targetText: '사과',
        translationText: 'apple',
        audioUrl: '  https://example.com/a.mp3 ',
      );
      expect(sentence.useAudio, isTrue);
      expect(sentence.hasAudioUrl, isTrue);
      expect(sentence.playableAudioUrl, 'https://example.com/a.mp3');

      sentence.useAudio = false;
      expect(sentence.audioUrl, isNotNull);
      expect(sentence.hasAudioUrl, isTrue);
      expect(sentence.playableAudioUrl, isNull);

      final copy = Sentence.fromJson(sentence.toJson());
      expect(copy.useAudio, isFalse);
      expect(copy.audioUrl, '  https://example.com/a.mp3 ');
    });

    test('Sentences saved before useAudio existed still play their audio', () {
      final sentence = Sentence.fromJson({
        'targetText': '사과',
        'translationText': 'apple',
        'audioUrl': 'https://example.com/a.mp3',
      });
      expect(sentence.useAudio, isTrue);
      expect(sentence.playableAudioUrl, 'https://example.com/a.mp3');
      expect(
        Sentence(targetText: '사과', translationText: 'apple').playableAudioUrl,
        isNull,
      );
      expect(
        Sentence(
          targetText: '사과',
          translationText: 'apple',
          audioUrl: '  ',
        ).hasAudioUrl,
        isFalse,
      );
    });
  });
}
