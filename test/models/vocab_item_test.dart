import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';

import '../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Vocabulary recordings', () {
    test('A vocab recording can be switched off, keeping its URL', () {
      final vocab = VocabItem(
        targetWord: '3개',
        translation: 'three items',
        pos: 'numbers',
        audioUrl: 'https://example.com/three.mp3',
        ttsText: '세 개',
      );
      expect(vocab.playableAudioUrl, 'https://example.com/three.mp3');

      vocab.useAudio = false;
      expect(vocab.playableAudioUrl, isNull);
      expect(vocab.audioUrl, 'https://example.com/three.mp3');
      expect(vocab.speechText, '세 개');

      final copy = VocabItem.fromJson(vocab.toJson());
      expect(copy.useAudio, isFalse);
      expect(copy.shared.detachedCopy().useAudio, isFalse);
      expect(
        VocabItem.fromJson({'targetWord': '사과', 'translation': 'apple'})
            .useAudio,
        isTrue,
      );
    });
  });
}
