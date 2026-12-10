import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';

void main() {
  final record = VocabSplitRecord(
    id: 'split-1',
    createdAt: DateTime.utc(2026, 12, 10, 8, 30),
    source: VocabSplitRecord.sourceAi,
    originalId: 'xing',
    original: const SplitSense(
      word: '行',
      meaning: 'to walk; to go',
      reading: 'xing2',
    ),
    newId: 'hang',
    lessonId: 'lesson-1',
    saved: const SplitSense(word: '行', meaning: 'row', reading: 'hang2'),
    suggested: const SplitSense(
      word: '行',
      meaning: 'row; firm',
      reading: 'hang2',
    ),
    addedSentenceIds: const ['s1'],
  );

  test('round-trips through JSON', () {
    final back = VocabSplitRecord.fromJson(record.toJson());
    expect(back.id, 'split-1');
    // Saved in UTC, read back in local time: the same instant.
    expect(back.createdAt.isAtSameMomentAs(record.createdAt), isTrue);
    expect(back.isAi, isTrue);
    expect(back.originalId, 'xing');
    expect(back.original, record.original);
    expect(back.newId, 'hang');
    expect(back.lessonId, 'lesson-1');
    expect(back.saved, record.saved);
    expect(back.suggested, record.suggested);
    expect(back.addedSentenceIds, ['s1']);
  });

  test('a split typed in by hand has no suggestion, and no empty fields', () {
    final manual = VocabSplitRecord(
      id: 'split-2',
      createdAt: DateTime.utc(2026),
      source: VocabSplitRecord.sourceManual,
      originalId: 'a',
      original: const SplitSense(word: '배', meaning: 'pear'),
      newId: 'b',
      lessonId: 'l',
      saved: const SplitSense(word: '배', meaning: 'ship'),
    );
    final json = manual.toJson();
    expect(json.containsKey('suggested'), isFalse);
    expect(json.containsKey('addedSentenceIds'), isFalse);
    expect((json['original'] as Map).containsKey('reading'), isFalse);
    final back = VocabSplitRecord.fromJson(json);
    expect(back.isAi, isFalse);
    expect(back.suggested, isNull);
    expect(back.addedSentenceIds, isEmpty);
    expect(back.original.reading, '');
  });

  test('a sense keeps its other forms, and compares by them', () {
    const chopsticks = SplitSense(
      word: 'はし',
      meaning: 'chopsticks',
      forms: {'kanji': '箸'},
    );
    final back = SplitSense.fromJson(chopsticks.toJson());
    expect(back, chopsticks);
    expect(back.formOf('kanji'), '箸');
    expect(back.formOf('hanja'), '');
    const bridge = SplitSense(
      word: 'はし',
      meaning: 'chopsticks',
      forms: {'kanji': '橋'},
    );
    expect(bridge == chopsticks, isFalse);
    expect(bridge.sameWordAs(chopsticks), isTrue);
    // No forms: none saved.
    expect(
      const SplitSense(
        word: '배',
        meaning: 'ship',
      ).toJson().containsKey('forms'),
      isFalse,
    );
  });

  test('links the pair either way round, and labels it', () {
    expect(record.links('xing', 'hang'), isTrue);
    expect(record.links('hang', 'xing'), isTrue);
    expect(record.links('xing', 'other'), isFalse);
    expect(record.label, '行 (xing2) — to walk; to go → 行 (hang2) — row');
  });

  test('an update of the original round-trips, and is kept apart', () {
    final updated = record.withOriginalUpdate(
      const SplitOriginalUpdate(
        before: SplitSense(
          word: '行',
          meaning: 'to walk; row',
          reading: 'xing2',
        ),
        after: SplitSense(word: '行', meaning: 'to walk', reading: 'xing2'),
        ttsBefore: null,
        ttsAfter: '行走',
        detailsBefore: {'pos': 'verbs'},
        detailsAfter: {'pos': 'verbs', 'hint': 'to walk'},
        movedSentenceIds: ['s2'],
      ),
    );
    expect(record.originalUpdate, isNull);
    final back = VocabSplitRecord.fromJson(updated.toJson());
    final update = back.originalUpdate!;
    expect(update.before.meaning, 'to walk; row');
    expect(update.after.meaning, 'to walk');
    expect(update.ttsBefore, isNull);
    expect(update.ttsAfter, '行走');
    expect(update.movedSentenceIds, ['s2']);
    expect(update.detailsBefore, {'pos': 'verbs'});
    expect(update.detailsAfter, {'pos': 'verbs', 'hint': 'to walk'});
    expect(back.saved, record.saved);
    expect(back.addedSentenceIds, ['s1']);
  });
}
