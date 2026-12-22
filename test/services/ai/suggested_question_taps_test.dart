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
    SuggestedQuestionTurn turn = SuggestedQuestionTurn.first,
    DateTime? now,
  }) => SuggestedQuestionTaps.recordTap(
    counts,
    question: question,
    subject: subject,
    language: language,
    scope: scope,
    source: source,
    turn: turn,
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

  group('turns (#340)', () {
    final mnemonic = AiQuestionSuggestions.mnemonic('사과');
    const similar = AiQuestionSuggestions.similarIdea;

    test('counts first questions and follow-ups apart', () {
      var counts = tap({}, mnemonic);
      counts = tap(counts, mnemonic, turn: SuggestedQuestionTurn.followUp);
      counts = tap(
        counts,
        'Why?',
        source: SuggestedQuestionSource.ai,
        turn: SuggestedQuestionTurn.followUp,
      );

      expect(counts.keys, hasLength(3));
      expect(counts.keys, contains('ko:word:ai:followUp'));
      final firstKey = counts.keys.firstWhere(
        (key) => key.startsWith('ko:word:fixed:') && !key.contains('followUp'),
      );
      expect(
        counts.keys,
        contains(firstKey.replaceFirst('fixed:', 'fixed:followUp:')),
      );
      expect(counts[firstKey]!.turn, SuggestedQuestionTurn.first);
      expect(counts.values.map((count) => count.uses), [1, 1, 1]);
    });

    test('only first-question taps order the first questions', () {
      var counts = <String, SuggestedQuestionTap>{};
      // "Similar idea" tapped often after answers, the mnemonic once on
      // a new chat: the mnemonic stays first.
      for (var day = 10; day <= 14; day++) {
        counts = tap(
          counts,
          similar,
          turn: SuggestedQuestionTurn.followUp,
          now: DateTime(2026, 12, day, 9),
        );
      }
      expect(
        SuggestedQuestionTaps.mostTappedFirst(
          [mnemonic, similar],
          counts,
          subject: '사과',
          language: 'ko',
          scope: TypedQuestionScope.word,
        ),
        [mnemonic, similar],
      );

      counts = tap(counts, similar, now: DateTime(2026, 12, 15, 9));
      expect(
        SuggestedQuestionTaps.mostTappedFirst(
          [mnemonic, similar],
          counts,
          subject: '사과',
          language: 'ko',
          scope: TypedQuestionScope.word,
        ),
        [similar, mnemonic],
      );
    });

    test('a follow-up tap does not move the days of the first questions', () {
      // The mnemonic was tapped first on 1 December; follow-up taps a
      // month later don't push that out of the week the order reads.
      var counts = tap({}, mnemonic, now: DateTime(2026, 12, 1, 9));
      counts = tap(
        counts,
        similar,
        turn: SuggestedQuestionTurn.followUp,
        now: DateTime(2027, 1, 1, 9),
      );
      expect(
        SuggestedQuestionTaps.mostTappedFirst(
          [similar, mnemonic],
          counts,
          subject: '사과',
          language: 'ko',
          scope: TypedQuestionScope.word,
        ),
        [mnemonic, similar],
      );
    });

    test('a count saved with no turn is a first question\'s, under its '
        'old id', () {
      final saved = {
        'language': 'ko',
        'scope': 'word',
        'source': 'fixed',
        'template': similar,
        'uses': 4,
        'lastUsed': '2026-12-14T09:00:00.000Z',
        'daily': {'2026-12-14': 4},
      };
      final old = SuggestedQuestionTap.fromJson(saved);
      expect(old.turn, SuggestedQuestionTurn.first);
      final oldId = SuggestedQuestionTaps.id(
        language: 'ko',
        scope: TypedQuestionScope.word,
        source: SuggestedQuestionSource.fixed,
        template: similar,
      );
      // The id as it was before turns were counted apart.
      expect(oldId, startsWith('ko:word:fixed:'));
      expect(oldId, isNot(contains('first')));

      final counts = {oldId: old};
      expect(
        SuggestedQuestionTaps.mostTappedFirst(
          [mnemonic, similar],
          counts,
          subject: '사과',
          language: 'ko',
          scope: TypedQuestionScope.word,
        ),
        [similar, mnemonic],
      );
      // A new first-question tap goes on adding to it.
      final next = tap(counts, similar, now: DateTime(2026, 12, 15, 9));
      expect(next.keys.single, oldId);
      expect(next.values.single.uses, 5);
      expect(next.values.single.toJson()['turn'], 'first');
    });

    test('the turn reads back from JSON; an unknown one is rejected', () {
      final count = tap(
        {},
        mnemonic,
        turn: SuggestedQuestionTurn.followUp,
      ).values.single;
      final json = count.toJson();
      expect(json['turn'], 'followUp');
      expect(SuggestedQuestionTap.fromJson(json).turn, count.turn);
      expect(
        () => SuggestedQuestionTap.fromJson({...json, 'turn': 'second'}),
        throwsFormatException,
      );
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

  group('mostTappedFirst (#481)', () {
    final questions = [
      AiQuestionSuggestions.mnemonic('사과'),
      AiQuestionSuggestions.similarIdea,
      AiQuestionSuggestions.soundAlike('사과'),
      AiQuestionSuggestions.otherUses('사과'),
    ];

    List<String> ranked(
      Map<String, SuggestedQuestionTap> counts, {
      String language = 'ko',
      TypedQuestionScope scope = TypedQuestionScope.word,
    }) => SuggestedQuestionTaps.mostTappedFirst(
      questions,
      counts,
      subject: '사과',
      language: language,
      scope: scope,
    );

    test('keeps the order with no counts', () {
      expect(ranked({}), questions);
    });

    test('puts the most tapped first, whatever word it was tapped for', () {
      var counts = tap(
        {},
        AiQuestionSuggestions.otherUses('먹다'),
        subject: '먹다',
      );
      counts = tap(
        counts,
        AiQuestionSuggestions.otherUses('학교'),
        subject: '학교',
      );
      counts = tap(counts, AiQuestionSuggestions.similarIdea);

      expect(ranked(counts), [
        AiQuestionSuggestions.otherUses('사과'),
        AiQuestionSuggestions.similarIdea,
        AiQuestionSuggestions.mnemonic('사과'),
        AiQuestionSuggestions.soundAlike('사과'),
      ]);
    });

    test(
      'a tie goes to the one tapped last; untapped ones keep their order',
      () {
        var counts = tap({}, AiQuestionSuggestions.similarIdea, now: first);
        counts = tap(
          counts,
          AiQuestionSuggestions.soundAlike('사과'),
          now: later,
        );

        expect(ranked(counts), [
          AiQuestionSuggestions.soundAlike('사과'),
          AiQuestionSuggestions.similarIdea,
          AiQuestionSuggestions.mnemonic('사과'),
          AiQuestionSuggestions.otherUses('사과'),
        ]);
      },
    );

    test('counts only taps in the same language and chat kind', () {
      var counts = tap(
        {},
        AiQuestionSuggestions.similarIdea,
        language: 'zh',
        subject: '苹果',
      );
      counts = tap(
        counts,
        AiQuestionSuggestions.otherUses('사과'),
        scope: TypedQuestionScope.lesson,
      );
      counts = tap(counts, 'Anything?', source: SuggestedQuestionSource.ai);

      expect(ranked(counts), questions);
      expect(
        ranked(counts, language: 'zh-TW').first,
        AiQuestionSuggestions.similarIdea,
      );
    });
  });

  group('taps of the last 7 days (#481)', () {
    final mnemonic = AiQuestionSuggestions.mnemonic('사과');
    const similar = AiQuestionSuggestions.similarIdea;
    final questions = [mnemonic, similar];

    List<String> ranked(Map<String, SuggestedQuestionTap> counts) =>
        SuggestedQuestionTaps.mostTappedFirst(
          questions,
          counts,
          subject: '사과',
          language: 'ko',
          scope: TypedQuestionScope.word,
        );

    Map<String, SuggestedQuestionTap> tapsOn(
      Map<String, SuggestedQuestionTap> counts,
      String question,
      List<DateTime> days,
    ) {
      for (final day in days) {
        counts = tap(counts, question, now: day);
      }
      return counts;
    }

    test('a habit that changed wins once it is a week old', () {
      // The mnemonic most of early December, then "similar idea".
      var counts = tapsOn({}, mnemonic, [
        for (var day = 1; day <= 10; day++) DateTime(2026, 12, day, 9),
      ]);
      counts = tapsOn(counts, similar, [
        for (var day = 12; day <= 14; day++) DateTime(2026, 12, day, 9),
      ]);

      // Up to the 14th, the 7 days from the 8th hold 3 mnemonics and 3
      // "similar idea": the tie goes to the one tapped last.
      expect(ranked(counts), [similar, mnemonic]);
      expect(counts.values.first.uses, 10);
    });

    test('the days run back from the latest tap, not from today', () {
      final counts = tapsOn(
        tapsOn({}, mnemonic, [DateTime(2026, 12, 1, 9)]),
        similar,
        [DateTime(2026, 12, 3, 9), DateTime(2026, 12, 3, 10)],
      );
      // However long ago, the order is the one of the last week of use.
      expect(ranked(counts), [similar, mnemonic]);
    });

    test('taps more than 7 days before the latest one do not count', () {
      var counts = tapsOn({}, similar, [
        DateTime(2026, 12, 1, 9),
        DateTime(2026, 12, 1, 10),
        DateTime(2026, 12, 2, 9),
      ]);
      counts = tapsOn(counts, mnemonic, [DateTime(2026, 12, 9, 9)]);
      // The 7 days up to the 9th start on the 3rd.
      expect(ranked(counts), [mnemonic, similar]);
    });

    test('a tap in another language or chat kind moves no window', () {
      var counts = tapsOn({}, similar, [DateTime(2026, 12, 1, 9)]);
      counts = tap(
        counts,
        AiQuestionSuggestions.similarIdea,
        language: 'zh',
        subject: '苹果',
        now: DateTime(2026, 12, 20),
      );
      counts = tap(
        counts,
        AiQuestionSuggestions.otherUses('사과'),
        scope: TypedQuestionScope.lesson,
        now: DateTime(2026, 12, 20),
      );
      expect(ranked(counts), [similar, mnemonic]);
    });

    test('a tap keeps 90 days and the total', () {
      final counts = tapsOn({}, similar, [
        DateTime(2026, 9, 1, 9),
        DateTime(2026, 10, 1, 9),
        DateTime(2026, 12, 20, 9),
        DateTime(2026, 12, 20, 10),
      ]);

      final count = counts.values.single;
      expect(count.uses, 4);
      expect(count.daily, {'2026-10-01': 1, '2026-12-20': 2});
      expect(count.recentUses(DateTime(2026, 12, 20, 10)), 2);
    });

    test('a count saved before days were kept ranks as not tapped', () {
      final old = SuggestedQuestionTap.fromJson({
        'language': 'ko',
        'scope': 'word',
        'source': 'fixed',
        'template': similar,
        'uses': 271,
        'lastUsed': '2026-12-14T09:00:00.000Z',
      });
      final counts = {
        SuggestedQuestionTaps.id(
          language: 'ko',
          scope: TypedQuestionScope.word,
          source: SuggestedQuestionSource.fixed,
          template: similar,
        ): old,
      };

      expect(old.daily, isEmpty);
      expect(ranked(counts), questions);
      // Its next tap starts the days, and the total goes on.
      final next = tap(
        counts,
        similar,
        now: DateTime(2026, 12, 15, 9),
      ).values.single;
      expect(next.uses, 272);
      expect(next.daily, {'2026-12-15': 1});
      expect(ranked({counts.keys.single: next}), [similar, mnemonic]);
    });

    test('days read back from JSON as saved; bad ones are rejected', () {
      final count = tapsOn({}, similar, [DateTime(2026, 12, 15, 9)]);
      final json = count.values.single.toJson();
      expect(json['daily'], {'2026-12-15': 1});
      expect(SuggestedQuestionTap.fromJson(json).toJson(), json);

      for (final daily in [
        'often',
        {'yesterday': 1},
        {'2026-12-15': 0},
        {'2026-12-15': '2'},
      ]) {
        expect(
          () => SuggestedQuestionTap.fromJson({...json, 'daily': daily}),
          throwsFormatException,
          reason: '$daily',
        );
      }
    });
  });

  group('recentCount (#340)', () {
    int recent(
      Map<String, SuggestedQuestionTap> counts,
      String question, {
      SuggestedQuestionTurn turn = SuggestedQuestionTurn.first,
    }) => SuggestedQuestionTaps.recentCount(
      counts,
      question: question,
      subject: '사과',
      language: 'ko',
      scope: TypedQuestionScope.word,
      turn: turn,
    );

    test('counts the taps on its turn in the 7 days before the latest', () {
      final mnemonic = AiQuestionSuggestions.mnemonic('사과');
      final otherUses = AiQuestionSuggestions.otherUses('사과');
      var counts = tap({}, mnemonic, now: DateTime(2026, 12, 1, 9));
      counts = tap(counts, mnemonic, now: DateTime(2026, 12, 10, 9));
      counts = tap(counts, mnemonic, now: DateTime(2026, 12, 12, 9));
      counts = tap(
        counts,
        mnemonic,
        turn: SuggestedQuestionTurn.followUp,
        now: DateTime(2026, 12, 12, 9),
      );

      // The tap on 1 December is past the 7 days before 12 December.
      expect(recent(counts, mnemonic), 2);
      expect(recent(counts, mnemonic, turn: SuggestedQuestionTurn.followUp), 1);
      expect(recent(counts, otherUses), 0);
      expect(recent({}, mnemonic), 0);
    });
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
