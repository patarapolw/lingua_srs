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

  group('Recent lapses (#565)', () {
    SrsCard card({int lapses = 0, String? history}) => SrsCard(
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      lapses: lapses,
      lapseHistory: history,
    );

    test('count the lapses in the last ${SrsCard.lapseWindow} reviews', () {
      final c = card(lapses: 3, history: '0101');
      expect(c.recentLapses, 2);
      for (var i = 0; i < SrsCard.lapseWindow; i++) {
        c.recordReviewOutcome(lapsed: i.isEven);
      }
      expect(c.lapseHistory, '10101010');
      expect(c.recentLapses, 4);
      c.recordReviewOutcome(lapsed: false);
      expect(c.lapseHistory, '01010100');
      expect(c.recentLapses, 3);
      // The total is kept as it was.
      expect(c.lapses, 3);
    });

    test('a card is a leech at ${SrsCard.leechLapses} recent lapses', () {
      expect(card(history: '00001110').isLeech, isFalse);
      expect(card(history: '00011110').isLeech, isTrue);
      expect(
        card(history: '00011110').isLeech,
        isTrue,
        reason: 'the total does not matter once there is a history',
      );
      final suspended = card(history: '1111')
        ..setStudyState(enabled: true, suspended: true);
      expect(suspended.isLeech, isFalse);
      final hidden = card(history: '1111')
        ..setStudyState(enabled: false, suspended: false);
      expect(hidden.isLeech, isFalse);
    });

    test('a card without a history starts from its total', () {
      expect(card().recentLapses, 0);
      expect(card().recentHistory, '');
      expect(card(lapses: 2).recentLapses, 2);
      // However many it had, it never starts as a leech, and only new
      // lapses make it one: each takes an old one off.
      for (final lapses in [3, 7, 8, 30]) {
        final c = card(lapses: lapses);
        expect(c.recentLapses, SrsCard.leechLapses - 1);
        expect(c.isLeech, isFalse);
        for (var i = 1; i < SrsCard.leechLapses; i++) {
          c.recordReviewOutcome(lapsed: true);
          expect(c.recentLapses, SrsCard.leechLapses - 1);
        }
        c.recordReviewOutcome(lapsed: true);
        expect(c.isLeech, isTrue, reason: '$lapses lapses, then 4 new ones');
      }
    });

    test('each review right takes an old lapse off, until it is no leech', () {
      final c = card(lapses: 12, history: '11111111');
      var reviews = 0;
      while (c.isLeech) {
        c.recordReviewOutcome(lapsed: false);
        reviews++;
      }
      expect(reviews, SrsCard.lapseWindow - SrsCard.leechLapses + 1);
      expect(c.recentLapses, SrsCard.leechLapses - 1);
      // It comes back when it starts failing again: its old lapses are
      // the first to go, so it takes ${SrsCard.leechLapses} new ones.
      for (var i = 1; i < SrsCard.leechLapses; i++) {
        c.recordReviewOutcome(lapsed: true);
      }
      expect(c.isLeech, isFalse);
      c.recordReviewOutcome(lapsed: true);
      expect(c.isLeech, isTrue);

      final few = card(lapses: 2)..recordReviewOutcome(lapsed: false);
      expect(few.recentLapses, 1);
    });

    test('round-trips through JSON, and bad values load as none', () {
      final c = card(lapses: 9, history: '0110');
      expect(SrsCard.fromJson(c.toJson()).lapseHistory, '0110');
      expect(card().toJson().containsKey('lapseHistory'), isFalse);
      expect(SrsCard.fromJson(card().toJson()).lapseHistory, isNull);
      Map<String, dynamic> withHistory(Object? value) =>
          c.toJson()..['lapseHistory'] = value;
      expect(SrsCard.fromJson(withHistory('01x')).lapseHistory, isNull);
      expect(SrsCard.fromJson(withHistory(3)).lapseHistory, isNull);
      expect(
        SrsCard.fromJson(withHistory('1111000011')).lapseHistory,
        '11000011',
      );
    });

    test('resetProgress clears the history with the lapses', () {
      final c = card(lapses: 9, history: '1111')..resetProgress();
      expect(c.lapseHistory, isNull);
      expect(c.recentLapses, 0);
    });
  });
}
