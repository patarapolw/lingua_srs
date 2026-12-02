import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/suggested_question_tap.dart';
import 'package:lingua_srs/models/typed_question.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';
import 'package:lingua_srs/services/ai/suggested_question_taps.dart';

void main() {
  final first = DateTime.utc(2026, 12, 1);
  final later = DateTime.utc(2026, 12, 2);

  Map<String, SuggestedQuestionTap> tap(
    Map<String, SuggestedQuestionTap> counts,
    String question, {
    String subject = '사과',
    String language = 'ko',
    TypedQuestionScope scope = TypedQuestionScope.word,
    SuggestedQuestionSource source = SuggestedQuestionSource.fixed,
    DateTime? now,
  }) => SuggestedQuestionTaps.recordTap(
    counts,
    question: question,
    subject: subject,
    language: language,
    scope: scope,
    source: source,
    now: now ?? first,
  );

  test('counts a fixed question once per question, whatever the word', () {
    var counts = tap({}, AiQuestionSuggestions.mnemonic('사과'));
    counts = tap(
      counts,
      AiQuestionSuggestions.mnemonic('먹다'),
      subject: '먹다',
      now: later,
    );

    final count = counts.values.single;
    expect(count.source, SuggestedQuestionSource.fixed);
    expect(count.template, AiQuestionSuggestions.mnemonic('{word}'));
    expect(count.uses, 2);
    expect(count.lastUsed, later);
    expect(counts.keys.single, startsWith('ko:word:fixed:'));
  });

  test('counts different fixed questions apart', () {
    var counts = tap({}, AiQuestionSuggestions.mnemonic('사과'));
    counts = tap(counts, AiQuestionSuggestions.similarIdea);
    expect(counts, hasLength(2));
    expect(counts.values.map((count) => count.uses), [1, 1]);
  });

  test('counts every AI question of a language and chat kind as one', () {
    var counts = tap(
      {},
      'Is 사과 used for companies too?',
      source: SuggestedQuestionSource.ai,
    );
    counts = tap(
      counts,
      'How formal is "사과드립니다"?',
      source: SuggestedQuestionSource.ai,
    );

    expect(counts.keys.single, 'ko:word:ai');
    final count = counts.values.single;
    expect(count.template, isNull);
    expect(count.uses, 2);
  });

  test('keeps languages, chat kinds and sources apart', () {
    var counts = tap({}, 'Why?', source: SuggestedQuestionSource.ai);
    counts = tap(
      counts,
      'Why?',
      language: 'ja',
      source: SuggestedQuestionSource.ai,
    );
    counts = tap(
      counts,
      'Why?',
      scope: TypedQuestionScope.lesson,
      source: SuggestedQuestionSource.ai,
    );
    counts = tap(counts, 'Why?');
    expect(counts.keys, {
      'ko:word:ai',
      'ja:word:ai',
      'ko:lesson:ai',
      'ko:word:fixed:why',
    });
  });

  test('counts Mandarin regions together, as typed questions are', () {
    var counts = tap(
      {},
      AiQuestionSuggestions.similarIdea,
      language: 'zh-TW',
      subject: '蘋果',
    );
    counts = tap(
      counts,
      AiQuestionSuggestions.similarIdea,
      language: 'zh-CN',
      subject: '苹果',
    );
    expect(counts.values.single.language, 'zh');
    expect(counts.values.single.uses, 2);
  });

  test('ignores an empty question', () {
    final counts = <String, SuggestedQuestionTap>{};
    expect(identical(tap(counts, ' ? '), counts), isTrue);
  });

  test('a count reads back from JSON as it was saved', () {
    final counts = tap(
      tap({}, AiQuestionSuggestions.mnemonic('사과')),
      'Anything?',
      source: SuggestedQuestionSource.ai,
    );
    for (final count in counts.values) {
      expect(
        SuggestedQuestionTap.fromJson(count.toJson()).toJson(),
        count.toJson(),
      );
    }
  });

  test('rejects a count it cannot read', () {
    expect(
      () => SuggestedQuestionTap.fromJson({
        'language': 'ko',
        'scope': 'word',
        'source': 'fixed',
        'uses': 1,
        'lastUsed': '2026-12-01T00:00:00.000Z',
      }),
      throwsFormatException,
    );
  });
}
