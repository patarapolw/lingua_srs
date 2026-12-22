import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/study/study_queue_order.dart';

void main() {
  group('newCardLeadIn', () {
    test('a day starts with 10 reviews before new cards', () {
      expect(reviewsBeforeNewCards, 10);
      expect(newCardLeadIn(0), 10);
    });

    test("today's reviews count toward the lead-in", () {
      expect(newCardLeadIn(4), 6);
      expect(newCardLeadIn(10), 0);
      expect(newCardLeadIn(25), 0);
    });
  });

  group('mixNewCardsIntoReviews', () {
    List<String> reviews(int count) => [for (var i = 0; i < count; i++) 'r$i'];
    List<String> newCards(int count) => [for (var i = 0; i < count; i++) 'n$i'];

    test('no new card before the lead-in is done', () {
      final mixed = mixNewCardsIntoReviews(
        reviews: reviews(30),
        newCards: newCards(5),
        leadIn: 10,
      );

      expect(mixed.take(10), reviews(10));
      expect(mixed[10], 'n0');
    });

    test('new cards are spread evenly through the rest, in order', () {
      final mixed = mixNewCardsIntoReviews(
        reviews: reviews(30),
        newCards: newCards(5),
        leadIn: 10,
      );

      expect(mixed, hasLength(35));
      expect(mixed.where((id) => id.startsWith('n')), newCards(5));
      expect(mixed.where((id) => id.startsWith('r')), reviews(30));
      final positions = [for (var i = 0; i < 5; i++) mixed.indexOf('n$i')];
      // 20 reviews after the lead-in, one new card every 4 of them.
      expect(positions, [10, 15, 20, 25, 30]);
    });

    test('with no lead-in a review still comes first', () {
      final mixed = mixNewCardsIntoReviews(
        reviews: reviews(4),
        newCards: newCards(2),
        leadIn: 0,
      );

      expect(mixed, ['r0', 'n0', 'r1', 'r2', 'n1', 'r3']);
    });

    test('with no lead-in new cards are spread from the start', () {
      final mixed = mixNewCardsIntoReviews(
        reviews: reviews(30),
        newCards: newCards(5),
        leadIn: 0,
      );

      final positions = [for (var i = 0; i < 5; i++) mixed.indexOf('n$i')];
      // 30 reviews in 6 even shares of 5, one after each new card.
      expect(positions, [5, 11, 17, 23, 29]);
    });

    test('fewer reviews than the lead-in: reviews first, then new cards', () {
      final mixed = mixNewCardsIntoReviews(
        reviews: reviews(3),
        newCards: newCards(2),
        leadIn: 10,
      );

      expect(mixed, ['r0', 'r1', 'r2', 'n0', 'n1']);
    });

    test('more new cards than reviews left: they share the gaps', () {
      final mixed = mixNewCardsIntoReviews(
        reviews: reviews(2),
        newCards: newCards(4),
        leadIn: 0,
      );

      expect(mixed, ['r0', 'n0', 'n1', 'n2', 'r1', 'n3']);
    });

    test('nothing to mix in keeps the reviews as they are', () {
      expect(
        mixNewCardsIntoReviews(
          reviews: reviews(3),
          newCards: <String>[],
          leadIn: 10,
        ),
        reviews(3),
      );
      expect(
        mixNewCardsIntoReviews(
          reviews: <String>[],
          newCards: newCards(3),
          leadIn: 10,
        ),
        newCards(3),
      );
    });
  });

  group('accuracyGapFactor', () {
    test('neutral until a few cards are rated', () {
      expect(accuracyGapFactor(0, 0), 1);
      expect(accuracyGapFactor(0, 2), 1);
      expect(accuracyGapFactor(2, 0), 1);
    });

    test('right answers shorten the gap, wrong ones lengthen it', () {
      expect(accuracyGapFactor(10, 0), 0.5);
      expect(accuracyGapFactor(9, 1), 0.5);
      expect(accuracyGapFactor(8, 2), closeTo(1, 1e-9));
      expect(accuracyGapFactor(7, 3), closeTo(1.5, 1e-9));
      expect(accuracyGapFactor(6, 4), 2);
      expect(accuracyGapFactor(0, 5), 2);
    });
  });

  group('nextCardIsNew', () {
    test('a session never starts with a new card while it has reviews', () {
      expect(
        nextCardIsNew(const NewCardPacing(reviewsLeft: 1, newCardsLeft: 20)),
        isFalse,
      );
      expect(
        nextCardIsNew(const NewCardPacing(reviewsLeft: 0, newCardsLeft: 2)),
        isTrue,
        reason: 'nothing but new cards',
      );
    });

    test("no new card until the day's lead-in is done", () {
      const during = NewCardPacing(
        reviewsLeft: 40,
        newCardsLeft: 5,
        reviewsShown: 9,
        reviewsSinceNewCard: 9,
        leadIn: 10,
        rightCount: 9,
      );
      expect(nextCardIsNew(during), isFalse);
      expect(
        nextCardIsNew(
          const NewCardPacing(
            reviewsLeft: 40,
            newCardsLeft: 5,
            reviewsShown: 10,
            reviewsSinceNewCard: 10,
            leadIn: 10,
          ),
        ),
        isTrue,
      );
    });

    // 20 reviews and 3 new cards left: an even gap of 5 reviews.
    NewCardPacing after(int reviews, {int right = 0, int wrong = 0}) =>
        NewCardPacing(
          reviewsLeft: 20 - reviews,
          newCardsLeft: 3,
          reviewsShown: 10 + reviews,
          reviewsSinceNewCard: reviews,
          rightCount: right,
          wrongCount: wrong,
        );

    test('with too few answers, new cards keep the even gap', () {
      expect(nextCardIsNew(after(4, wrong: 2)), isFalse);
      expect(nextCardIsNew(after(5, wrong: 2)), isTrue);
    });

    test('right answers bring the next new card sooner', () {
      expect(nextCardIsNew(after(3, right: 10)), isTrue);
      expect(nextCardIsNew(after(2, right: 10)), isFalse);
    });

    test('wrong answers push the next new card back', () {
      expect(nextCardIsNew(after(5, right: 5, wrong: 5)), isFalse);
      expect(nextCardIsNew(after(9, right: 5, wrong: 5)), isFalse);
      expect(nextCardIsNew(after(10, right: 5, wrong: 5)), isTrue);
    });

    test('fewer cards left bring new cards closer together', () {
      NewCardPacing left(int reviewsLeft) => NewCardPacing(
        reviewsLeft: reviewsLeft,
        newCardsLeft: 3,
        reviewsShown: 12,
        reviewsSinceNewCard: 2,
      );
      expect(nextCardIsNew(left(30)), isFalse);
      expect(nextCardIsNew(left(6)), isTrue);
    });

    test('several new cards in a row only while reviews run short', () {
      expect(
        nextCardIsNew(
          const NewCardPacing(
            reviewsLeft: 1,
            newCardsLeft: 4,
            reviewsShown: 1,
            newCardsInARow: 1,
          ),
        ),
        isTrue,
      );
      expect(
        nextCardIsNew(
          const NewCardPacing(
            reviewsLeft: 10,
            newCardsLeft: 4,
            reviewsShown: 1,
            newCardsInARow: 1,
          ),
        ),
        isFalse,
      );
    });
  });

  group('paceNextCard', () {
    bool isFresh(String id) => !id.endsWith('*');
    bool isNew(String id) => id.startsWith('n');

    test('moves the first fresh card of the kind asked for to the index', () {
      final queue = ['r0', 'n0', 'a*', 'r1', 'n1', 'r2'];
      // A new card was just shown and reviews are not short: a review next.
      final moved = paceNextCard(
        queue,
        1,
        const NewCardPacing(
          reviewsLeft: 4,
          newCardsLeft: 2,
          reviewsShown: 1,
          reviewsSinceNewCard: 0,
          newCardsInARow: 1,
        ),
        isFresh: isFresh,
        isNew: isNew,
      );

      expect(moved, isTrue);
      expect(queue, ['r0', 'r1', 'n0', 'a*', 'n1', 'r2']);
    });

    test('leaves the queue alone when the card fits', () {
      final queue = ['r0', 'r1', 'n0'];
      final moved = paceNextCard(
        queue,
        0,
        const NewCardPacing(reviewsLeft: 2, newCardsLeft: 1),
        isFresh: isFresh,
        isNew: isNew,
      );

      expect(moved, isFalse);
      expect(queue, ['r0', 'r1', 'n0']);
    });

    test('an Again copy on the index keeps its place', () {
      final queue = ['a*', 'n0', 'r0'];
      final moved = paceNextCard(
        queue,
        0,
        const NewCardPacing(
          reviewsLeft: 1,
          newCardsLeft: 1,
          reviewsShown: 5,
          reviewsSinceNewCard: 5,
        ),
        isFresh: isFresh,
        isNew: isNew,
      );

      expect(moved, isFalse);
      expect(queue, ['a*', 'n0', 'r0']);
    });

    test('a session answering wrong meets its new cards later', () {
      // Plays a session of 20 reviews and 4 new cards with no lead-in,
      // answering every card [right] or not, and returns where the new
      // cards were shown.
      List<int> newCardPositions({required bool right}) {
        final queue = mixNewCardsIntoReviews(
          reviews: [for (var i = 0; i < 20; i++) 'r$i'],
          newCards: [for (var i = 0; i < 4; i++) 'n$i'],
          leadIn: 0,
        );
        var reviewsShown = 0;
        var since = 0;
        var inARow = 0;
        var answered = 0;
        for (var i = 0; i < queue.length; i++) {
          var reviewsLeft = 0;
          var newLeft = 0;
          for (final id in queue.skip(i)) {
            if (isNew(id)) {
              newLeft++;
            } else {
              reviewsLeft++;
            }
          }
          paceNextCard(
            queue,
            i,
            NewCardPacing(
              reviewsLeft: reviewsLeft,
              newCardsLeft: newLeft,
              reviewsShown: reviewsShown,
              reviewsSinceNewCard: since,
              newCardsInARow: inARow,
              rightCount: right ? answered : 0,
              wrongCount: right ? 0 : answered,
            ),
            isFresh: isFresh,
            isNew: isNew,
          );
          if (isNew(queue[i])) {
            since = 0;
            inARow++;
          } else {
            reviewsShown++;
            since++;
            inARow = 0;
          }
          answered++;
        }
        return [
          for (var i = 0; i < queue.length; i++)
            if (isNew(queue[i])) i,
        ];
      }

      final whenRight = newCardPositions(right: true);
      final whenWrong = newCardPositions(right: false);
      expect(whenRight.first, greaterThan(0));
      expect(whenWrong.first, greaterThan(0));
      for (var i = 0; i < 4; i++) {
        expect(whenRight[i], lessThanOrEqualTo(whenWrong[i]));
      }
      expect(whenRight.last, lessThan(whenWrong.last));
    });
  });

  group('interleaveByGroup', () {
    test('keeps every item once', () {
      final items = [for (var i = 0; i < 20; i++) i];
      final result = interleaveByGroup(items, (i) => '${i % 3}', Random(1));

      expect(result, unorderedEquals(items));
    });

    test('each round takes one item from every group', () {
      final items = [
        for (var i = 0; i < 4; i++) 'a$i',
        for (var i = 0; i < 4; i++) 'b$i',
      ];
      final result = interleaveByGroup(items, (s) => s[0], Random(2));

      for (var round = 0; round < 4; round++) {
        final pair = result.sublist(round * 2, round * 2 + 2);
        expect(pair.map((s) => s[0]).toSet(), {'a', 'b'});
      }
    });
  });

  group('lessonsFromLastStudied', () {
    List<String> order(String? last) => lessonsFromLastStudied<String>([
      'a',
      'b',
      'c',
      'd',
    ], (lesson) => lesson == last);

    test('never studied directly: topmost first', () {
      expect(order(null), ['a', 'b', 'c', 'd']);
    });

    test('starts at the lesson last studied, then continues and wraps', () {
      expect(order('c'), ['c', 'd', 'a', 'b']);
    });

    test('studying the topmost lesson makes it first again', () {
      expect(order('a'), ['a', 'b', 'c', 'd']);
    });

    test('a lesson that is gone: topmost first', () {
      expect(order('x'), ['a', 'b', 'c', 'd']);
    });
  });

  group('pickNewCards', () {
    // Each word's pieces are its characters; its group, its length.
    List<String> pick(
      List<String> words, {
      required int count,
      Set<String> known = const {},
      Map<String, List<String>> sentences = const {},
      Set<String> seen = const {},
      int seed = 1,
    }) => pickNewCards(
      words,
      count: count,
      piecesOf: (word) => word.split('').toSet(),
      known: known,
      sentencePiecesOf: (word) => [
        for (final sentence in sentences[word] ?? const <String>[])
          sentence.split('').toSet(),
      ],
      inSeenSentence: seen.contains,
      groupOf: (word) => '${word.length}',
      rand: Random(seed),
    );

    const words = ['猫', '安静', '心安', '小狗', '安'];

    test('words with the largest share of known pieces come first', () {
      for (var seed = 0; seed < 20; seed++) {
        // 心安 and 安: all known; 安静: half; 猫 and 小狗: none.
        final picked = pick(words, count: 3, known: {'安', '心'}, seed: seed);
        expect(picked.take(2), unorderedEquals(['心安', '安']));
        expect(picked.last, '安静');
      }
    });

    test('of the same share, a word with a sentence of known pieces comes '
        'first', () {
      for (var seed = 0; seed < 20; seed++) {
        // 安's sentence has only 我, which is known, besides 安; 心安's has 很,
        // which isn't. 猫's is known too, but 猫 has a smaller share.
        final picked = pick(
          words,
          count: 5,
          known: {'安', '心', '我'},
          sentences: {
            '心安': ['我很心安'],
            '安': ['很安', '我安'],
            '猫': ['我猫'],
          },
          seed: seed,
        );
        expect(picked.take(4), ['安', '心安', '安静', '猫']);
      }
    });

    test('words of seen sentences come before a larger share', () {
      for (var seed = 0; seed < 20; seed++) {
        final picked = pick(
          words,
          count: 3,
          known: {'安', '心'},
          seen: {'小狗', '安静'},
          seed: seed,
        );
        expect(picked.take(2), ['安静', '小狗']);
        expect(picked.last, anyOf('心安', '安'));
      }
    });

    test('words of the same share are shuffled', () {
      final firsts = {
        for (var seed = 0; seed < 40; seed++)
          pick(words, count: 1, known: {'安', '心'}, seed: seed).single,
      };
      expect(firsts, {'心安', '安'});
    });

    test('with nothing known, the cards are those interleaveByGroup takes '
        'first, as before', () {
      for (var seed = 0; seed < 10; seed++) {
        expect(
          pick(words, count: 3, seed: seed),
          interleaveByGroup(
            words,
            (word) => '${word.length}',
            Random(seed),
          ).take(3).toList(),
        );
      }
    });
  });
}
