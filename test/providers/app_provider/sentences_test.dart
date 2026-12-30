import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/lesson_yaml.dart';
import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  test('the translation is marked by the lesson\'s meaning language, in an '
      'example AI suggested and after its text is edited', () async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
    });
    final provider = AppProvider();
    addTearDown(provider.dispose);
    for (var attempt = 0; attempt < 100 && provider.isLoading; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final lesson = await provider.importYaml(
      lessonOfWords('L', 'ja', {
        'verbs': [('行く', 'いく', 'go')],
      }),
    );
    final word = lesson.vocabularies.single;

    final added = await provider.addSuggestedExamples(word, [
      (
        sentence: Sentence(targetText: '家に行った', translationText: 'I went home'),
        emphasis: const SentenceEmphasis(target: '', translation: ''),
      ),
    ]);
    expect(word.translationTextFor(added.single), 'I **went** home');

    added.single.translationText = 'She goes home';
    await provider.updateSentenceInPool(added.single);
    expect(word.translationTextFor(added.single), 'She **goes** home');
  });

  group('AppProvider.getSentenceById', () {
    late AppProvider provider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      provider = AppProvider();
      for (var attempt = 0; attempt < 100 && provider.isLoading; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(provider.isLoading, isFalse);
    });

    tearDown(() => provider.dispose());

    Future<Sentence> add(String text) => provider.addSentenceToPool(
      Sentence(targetText: text, translationText: text),
    );

    test('finds a pool sentence and returns null for a missing id', () async {
      final apple = await add('사과');
      final pear = await add('배');

      expect(provider.getSentenceById(apple.id), same(apple));
      expect(provider.getSentenceById(pear.id), same(pear));
      expect(provider.getSentenceById('missing'), isNull);
    });

    test('keeps up as sentences are added, moved and deleted', () async {
      final apple = await add('사과');
      final pear = await add('배');
      expect(provider.getSentenceById(pear.id), same(pear));

      // Shift every position after the lookups above built the index.
      final grape = Sentence(targetText: '포도', translationText: 'grape');
      provider.sentences.insert(0, grape);
      expect(provider.getSentenceById(grape.id), same(grape));
      expect(provider.getSentenceById(apple.id), same(apple));
      expect(provider.getSentenceById(pear.id), same(pear));

      await provider.deleteSentenceFromPool(apple);
      expect(provider.getSentenceById(apple.id), isNull);
      expect(provider.getSentenceById(pear.id), same(pear));

      final peach = await add('복숭아');
      expect(provider.getSentenceById(peach.id), same(peach));
    });

    test('finds the first of two sentences with the same id', () async {
      final apple = await add('사과');
      final copy = Sentence(
        id: apple.id,
        targetText: '사과',
        translationText: 'apple',
      );
      provider.sentences.add(copy);

      expect(provider.getSentenceById(apple.id), same(apple));
      provider.sentences.remove(apple);
      expect(provider.getSentenceById(apple.id), same(copy));
    });
    test('hasSameExample looks only at the word\'s own sentences', () async {
      final apple = await add('사과를 먹어요');
      final pear = await add('배를 먹어요');
      final vocab = VocabItem(
        targetWord: '먹다',
        translation: 'to eat',
        pos: 'verb',
        sentenceIds: [apple.id],
      );

      // The same sentence, whatever its marking, case and spacing.
      expect(
        provider.hasSameExample(
          vocab,
          Sentence(targetText: '사과를  **먹어요**', translationText: '사과를 먹어요'),
        ),
        isTrue,
      );
      // In the pool, but not one of the word's.
      expect(
        provider.hasSameExample(
          vocab,
          Sentence(
            targetText: pear.targetText,
            translationText: pear.translationText,
          ),
        ),
        isFalse,
      );
      expect(
        provider.hasSameExample(
          vocab,
          Sentence(targetText: '물을 마셔요', translationText: 'I drink water'),
        ),
        isFalse,
      );
      // A missing sentence id is skipped.
      vocab.sentenceIds.insert(0, 'missing');
      expect(
        provider.hasSameExample(
          vocab,
          Sentence(
            targetText: apple.targetText,
            translationText: apple.translationText,
          ),
        ),
        isTrue,
      );
    });
  });
}
