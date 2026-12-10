import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/study/srs_service.dart';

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

  test('the ids a word had before a merge are saved, only when it has '
      'any (#501)', () {
    final word = VocabItem(
      id: 'pleco-PACE-0',
      targetWord: '学生',
      translation: 'student',
      pos: 'noun',
    );
    expect(word.toJson().containsKey('mergedFromIds'), isFalse);
    expect(VocabItem.fromJson(word.toJson()).mergedFromIds, isEmpty);

    word.mergedFromIds.add('pleco-PCED-1');
    expect(VocabItem.fromJson(word.toJson()).mergedFromIds, ['pleco-PCED-1']);
    expect(word.copyAsNewWord().mergedFromIds, isEmpty);
  });

  test('setForm sets each reading and form formOf reads', () {
    final word = VocabItem(
      id: 'hashi',
      targetWord: 'はし',
      translation: 'chopsticks',
      pos: 'nouns',
    );
    for (final field in VocabSource.formFields) {
      word.setForm(field, 'x-$field');
    }
    for (final field in VocabSource.formFields) {
      expect(word.formOf(field), 'x-$field');
    }
    expect(word.kanji, 'x-kanji');
    expect(() => word.setForm('meaning', ''), throwsArgumentError);
  });

  group('VocabItem.copyAsNewWord', () {
    test('copies every field into a word of its own with new cards', () {
      final word = VocabItem(
        id: 'explicit',
        idIsExplicit: true,
        targetWord: '行',
        translation: 'to walk',
        reading: 'xíng',
        traditional: '行',
        variants: '衍',
        pos: 'verbs',
        sectionPath: ['Pleco', 'Verbs'],
        notes: 'A note',
        disambiguation: 'movement',
        sentenceIds: ['s1'],
        source: const VocabSource(targetWord: '行', translation: 'to walk'),
      );
      SrsService.processReview(word.cardNativeToTarget, SrsRating.good);
      word.cardNativeToTarget
        ..frontHint = 'on foot'
        ..backNotes = 'Back'
        ..isSuspended = true;
      word.cardTargetToNative.isEnabled = false;

      final copy = word.copyAsNewWord();

      expect(copy.id, isNot(word.id));
      expect(copy.idIsExplicit, isFalse);
      expect(copy.source, isNull);
      expect(copy.shared, isNot(same(word.shared)));
      expect(copy.targetWord, '行');
      expect(copy.translation, 'to walk');
      expect(copy.reading, 'xíng');
      expect(copy.traditional, '行');
      expect(copy.variants, '衍');
      expect(copy.pos, 'verbs');
      expect(copy.sectionPath, ['Pleco', 'Verbs']);
      expect(copy.notes, 'A note');
      expect(copy.disambiguation, 'movement');
      expect(copy.sentenceIds, ['s1']);

      final card = copy.cardNativeToTarget;
      expect(card.id, isNot(word.cardNativeToTarget.id));
      expect(card.status, SrsStatus.isNew);
      expect(card.repetitions, 0);
      expect(card.isSuspended, isFalse);
      expect(card.isEnabled, isTrue);
      expect(card.frontHint, 'on foot');
      expect(card.backNotes, 'Back');
      expect(copy.cardTargetToNative.isEnabled, isFalse);

      copy.sentenceIds.add('s2');
      copy.sectionPath.add('More');
      expect(word.sentenceIds, ['s1'], reason: 'lists are not shared');
      expect(word.sectionPath, ['Pleco', 'Verbs']);
    });
  });
}
