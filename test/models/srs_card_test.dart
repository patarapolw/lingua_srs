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
}
