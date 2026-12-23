import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/shared_vocab_fixtures.dart';
import '../../support/unit_test_storage.dart';

const _flag = 'lingua_srs_romanized_readings_cleared';

/// Readings that an AI romanized before #586 are cleared from the saved
/// words, once.
void main() {
  setUpUnitTestStorage();

  /// The app opened again on the saved data.
  Future<AppProvider> reopened({required bool updated}) async {
    if (!updated) {
      // As the version before the fix left it.
      await (await SharedPreferences.getInstance()).remove(_flag);
    }
    final provider = AppProvider();
    addTearDown(provider.dispose);
    while (provider.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
    return provider;
  }

  Future<AppProvider> fresh() async {
    final provider = await newProvider();
    addTearDown(provider.dispose);
    return provider;
  }

  VocabItem wordOf(AppProvider provider, String lesson) =>
      provider.lessons.firstWhere((l) => l.title == lesson).vocabularies.first;

  Future<void> addWords(AppProvider provider) async {
    for (final (title, language, word, reading) in const [
      ('Hangul', 'ko', '들다', 'deulda'),
      ('Hanja romanized', 'ko', '學生', 'haksaeng'),
      ('Hanja', 'ko', '先生', '선생'),
      ('Digits', 'ko', '3개', '세 개'),
      ('Mandarin', 'zh-CN', '行', 'hang2'),
      ('Cantonese', 'yue', '行', 'hong4'),
      ('Japanese', 'ja', '辛い', 'つらい'),
      ('Thai', 'th', 'น้ำ', 'nam'),
    ]) {
      await provider.importYaml(
        vocabYamlFor(title, word, 'x', language: language, reading: reading),
      );
    }
  }

  const kept = {
    'Hanja': '선생',
    'Digits': '세 개',
    'Mandarin': 'hang2',
    'Cantonese': 'hong4',
    'Japanese': 'つらい',
    'Thai': 'nam',
  };

  test(
    'are cleared from Korean words only, with their progress kept',
    () async {
      final old = await fresh();
      await addWords(old);
      wordOf(old, 'Hangul').cardTargetToNative.repetitions = 4;
      await old.saveState();
      expect(wordOf(old, 'Hangul').reading, 'deulda');

      final provider = await reopened(updated: false);
      final word = wordOf(provider, 'Hangul');
      expect(word.reading, isEmpty);
      expect(word.id, wordOf(old, 'Hangul').id);
      expect(word.cardTargetToNative.repetitions, 4);
      expect(wordOf(provider, 'Hanja romanized').reading, isEmpty);
      for (final MapEntry(key: title, value: reading) in kept.entries) {
        expect(wordOf(provider, title).reading, reading, reason: title);
      }

      // Saved, not only cleared in memory.
      final again = await reopened(updated: true);
      expect(wordOf(again, 'Hangul').reading, isEmpty);
    },
  );

  test('are cleared once: one written later stays', () async {
    final provider = await fresh();
    await addWords(provider);
    final again = await reopened(updated: true);
    expect(wordOf(again, 'Hangul').reading, 'deulda');
  });

  test('are cleared from a backup made before the fix', () async {
    final old = await fresh();
    await addWords(old);
    await (await SharedPreferences.getInstance()).remove(_flag);
    final backup = await BackupService.createBackup();
    await reopened(updated: false);

    await BackupService.restoreBackup(backup);
    final provider = await reopened(updated: true);
    expect(wordOf(provider, 'Hangul').reading, isEmpty);
  });

  test('are cleared from the split that made the word', () async {
    final old = await fresh();
    final lesson = await old.importYaml(
      vocabYamlFor('Split', '들다', 'to lift', language: 'ko'),
    );
    final original = lesson.vocabularies.single;
    final word = original.copyAsNewWord()
      ..translation = 'to enter'
      ..reading = 'deulda';
    await old.addVocabToLesson(lesson.id, word);
    await old.recordSplit(
      original: original,
      word: word,
      lessonId: lesson.id,
      suggestion: (
        word: '들다',
        meaning: 'to enter',
        reading: 'deulda',
        kanji: null,
        notes: '',
        savedExamples: const [],
        newExamples: const [],
      ),
    );

    final provider = await reopened(updated: false);
    final record = provider.splitHistory.single;
    expect(record.saved.reading, isEmpty);
    expect(record.suggested!.reading, isEmpty);
    // Clearing the reading is not an edit of the learner's.
    expect(provider.splitUndoPreview(record).edited, isFalse);

    final again = await reopened(updated: true);
    expect(again.splitHistory.single.saved.reading, isEmpty);
  });
}
