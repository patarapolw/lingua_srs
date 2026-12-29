import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';

import '../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Per-direction front hints', () {
    test('SrsCard frontHint round-trips and defaults to empty', () {
      final card = SrsCard(
        direction: CardDirection.nativeToTarget,
        frontHint: 'area or width',
      );
      expect(SrsCard.fromJson(card.toJson()).frontHint, 'area or width');
      final legacy = card.toJson()..remove('frontHint');
      expect(SrsCard.fromJson(legacy).frontHint, '');
    });

    test('resetProgress keeps the hint', () {
      final card = SrsCard(
        direction: CardDirection.targetToNative,
        frontHint: 'fruit',
      )..repetitions = 4;
      card.resetProgress();
      expect(card.repetitions, 0);
      expect(card.frontHint, 'fruit');
    });

    test('frontHintFor prefers the direction hint, else the general one', () {
      final vocab = VocabItem(
        targetWord: '배',
        translation: 'pear',
        pos: 'nouns',
        disambiguation: 'general',
      );
      expect(vocab.frontHintFor(CardDirection.targetToNative), 'general');
      vocab.cardTargetToNative.frontHint = 'fruit';
      expect(vocab.frontHintFor(CardDirection.targetToNative), 'fruit');
      expect(vocab.frontHintFor(CardDirection.nativeToTarget), 'general');
    });
  });

  group('Recent Agains (#565)', () {
    SrsCard card({int lapses = 0, String? history}) => SrsCard(
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      lapses: lapses,
      againHistory: history,
    );

    test('count the lapses in the last ${SrsCard.recentWindow} reviews', () {
      final c = card(lapses: 3, history: '0101');
      expect(c.recentAgains, 2);
      for (var i = 0; i < SrsCard.recentWindow; i++) {
        c.recordReviewOutcome(i.isEven ? SrsRating.again : SrsRating.good);
      }
      expect(c.againHistory, '13131313');
      expect(c.recentAgains, 4);
      c.recordReviewOutcome(SrsRating.good);
      expect(c.againHistory, '31313133');
      expect(c.recentAgains, 3);
      // The total is kept as it was.
      expect(c.lapses, 3);
    });

    test('a card is a leech at ${SrsCard.leechAgains} recent Agains', () {
      expect(card(history: '00000110').isLeech, isFalse);
      expect(card(history: '00001110').isLeech, isTrue);
      expect(card(history: '111').isLeech, isTrue);
      expect(
        card(lapses: 12, history: '00000110').isLeech,
        isFalse,
        reason: 'the total does not matter once there is a history',
      );
      final suspended = card(history: '1111')
        ..setStudyState(enabled: true, suspended: true);
      expect(suspended.isLeech, isFalse);
      final hidden = card(history: '1111')
        ..setStudyState(enabled: false, suspended: false);
      expect(hidden.isLeech, isFalse);
    });

    test('Hard neither adds to the right answers that end a leech nor starts '
        'them again (#651)', () {
      final c = card(history: '111');
      for (final rating in [
        SrsRating.good,
        SrsRating.hard,
        SrsRating.easy,
        SrsRating.hard,
        SrsRating.good,
      ]) {
        c.recordReviewOutcome(rating);
      }
      expect(c.againHistory, '11132423');
      expect(c.recentAgains, 3);
      expect(c.isLeech, isTrue);
      expect(SrsCard.fromJson(c.toJson()).againHistory, '11132423');
      expect(card(history: '11132333').isLeech, isFalse);
      // Saved before the rating was: it wasn't Again, and counts as right.
      expect(card(history: '11102300').isLeech, isFalse);
      expect(card(history: '11102200').isLeech, isTrue);
    });

    test('a leech answered right ${SrsCard.leechRecovery} times in a row is '
        'one no longer, until its next Again (#651)', () {
      final c = card(history: '1011000');
      expect(c.isLeech, isTrue);
      c.recordReviewOutcome(SrsRating.good);
      expect(c.recentAgains, 3);
      expect(c.isLeech, isFalse);
      c.recordReviewOutcome(SrsRating.again);
      expect(c.againHistory, '01100031');
      expect(c.isLeech, isTrue);
    });

    test('a card without a history starts from its total', () {
      expect(card().recentAgains, 0);
      expect(card().recentHistory, '');
      expect(card(lapses: 2).recentAgains, 2);
      // Below the old threshold of 8 it never starts as a leech.
      expect(card(lapses: 7).recentAgains, SrsCard.leechAgains - 1);
      expect(card(lapses: 7).isLeech, isFalse);
      // A leech under the old rule stays one, with up to a window of lapses.
      expect(card(lapses: 8).recentAgains, 8);
      expect(card(lapses: 30).recentAgains, SrsCard.recentWindow);
      expect(card(lapses: 8).isLeech, isTrue);
    });

    test('a leech from its old total leaves after ${SrsCard.leechRecovery} '
        'right answers in a row', () {
      final c = card(lapses: 12);
      var reviews = 0;
      while (c.isLeech) {
        c.recordReviewOutcome(SrsRating.good);
        reviews++;
      }
      expect(reviews, SrsCard.leechRecovery);
      // Once its old lapses are out of the window, it takes
      // ${SrsCard.leechAgains} new ones to come back.
      while (c.recentAgains > 0) {
        c.recordReviewOutcome(SrsRating.good);
      }
      for (var i = 1; i < SrsCard.leechAgains; i++) {
        c.recordReviewOutcome(SrsRating.again);
      }
      expect(c.isLeech, isFalse);
      c.recordReviewOutcome(SrsRating.again);
      expect(c.isLeech, isTrue);

      final few = card(lapses: 2)..recordReviewOutcome(SrsRating.good);
      expect(few.recentAgains, 1);
    });

    test('round-trips through JSON, and bad values load as none', () {
      final c = card(lapses: 9, history: '0110');
      expect(SrsCard.fromJson(c.toJson()).againHistory, '0110');
      expect(card().toJson().containsKey('againHistory'), isFalse);
      expect(SrsCard.fromJson(card().toJson()).againHistory, isNull);
      Map<String, dynamic> withHistory(Object? value) =>
          c.toJson()..['againHistory'] = value;
      expect(SrsCard.fromJson(withHistory('01x')).againHistory, isNull);
      expect(SrsCard.fromJson(withHistory('015')).againHistory, isNull);
      expect(SrsCard.fromJson(withHistory(3)).againHistory, isNull);
      expect(
        SrsCard.fromJson(withHistory('1111000011')).againHistory,
        '11000011',
      );
    });

    test('resetProgress clears the history with the lapses', () {
      final c = card(lapses: 9, history: '1111')..resetProgress();
      expect(c.againHistory, isNull);
      expect(c.recentAgains, 0);
    });
  });
}
