import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/question_offer_entry.dart';
import 'package:lingua_srs/models/typed_question.dart';

void main() {
  QuestionOfferEntry entry() => QuestionOfferEntry(
    at: DateTime.utc(2026, 12, 22, 9),
    discussionId: 'v-apple:new',
    turn: 1,
    language: 'ja',
    scope: TypedQuestionScope.word,
    wordId: 'v-sushi',
    shown: const [
      OfferedChip.typed(),
      OfferedChip.fixed(
        template: 'Give me a mnemonic for "{word}".',
        recent: 3,
      ),
      OfferedChip.ai('Is すし written in kanji?'),
    ],
    panelOpened: true,
    moreOffered: true,
    moreOpened: 2,
    morePicked: 4,
    outcome: QuestionOfferOutcome.edited,
  );

  test('reads back what it writes', () {
    final json = entry().toJson();
    expect(QuestionOfferEntry.fromJson(json).toJson(), json);
    expect(json['shown'], [
      {'kind': 'typed'},
      {
        'kind': 'fixed',
        'template': 'Give me a mnemonic for "{word}".',
        'recent': 3,
      },
      {'kind': 'ai', 'text': 'Is すし written in kanji?'},
    ]);
    expect(json['more'], {'offered': true, 'opened': 2, 'picked': 4});
    expect(json['at'], '2026-12-22T09:00:00.000Z');
  });

  test('a new chat\'s turn has no panel, and a chip picked its position', () {
    final json = QuestionOfferEntry(
      at: DateTime.utc(2026, 12, 22, 9),
      discussionId: 'lesson:l1',
      turn: 0,
      language: 'zh',
      scope: TypedQuestionScope.lesson,
      lessonId: 'l1',
      shown: const [OfferedChip.typed(), OfferedChip.typed()],
      outcome: QuestionOfferOutcome.chip,
      chip: 1,
    ).toJson();

    expect(json.containsKey('panelOpened'), isFalse);
    expect(json.containsKey('wordId'), isFalse);
    expect(json['lessonId'], 'l1');
    expect(json['chip'], 1);
    expect(json['more'], {'offered': false, 'opened': 0});
    expect(QuestionOfferEntry.fromJson(json).toJson(), json);
  });

  test('rejects an entry that is not one', () {
    final valid = entry().toJson();
    for (final broken in <Map<String, dynamic>>[
      {...valid, 'turn': -1},
      {...valid, 'outcome': 'maybe'},
      {...valid, 'discussionId': ''},
      {...valid, 'more': null},
      {...valid, 'chip': 3},
      {
        ...valid,
        'shown': [
          {'kind': 'fixed', 'template': 'x'},
        ],
      },
      {
        ...valid,
        'shown': [
          {'kind': 'ai'},
        ],
      },
    ]) {
      expect(
        () => QuestionOfferEntry.fromJson(broken),
        throwsFormatException,
        reason: '$broken',
      );
    }
  });
}
