import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/library_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/study/srs_service.dart';
import 'package:lingua_srs/services/sync/sync_records.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  group('Study queue and review limits', () {
    test(
      'AppProvider prioritizes oldest inserted lessons while shuffling by POS',
      () async {
        SharedPreferences.setMockInitialValues({
          'lingua_srs_windows_legacy_migration_complete': true,
          'lingua_srs_lessons': '[]',
        });
        final provider = AppProvider();
        while (provider.isLoading) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        provider.lessons.clear();

        // Create Lesson 1 (older) with nouns and verbs
        final lesson1 = Lesson(targetLanguage: 'ko', title: 'Lesson 1');
        lesson1.vocabularies.addAll([
          VocabItem(targetWord: '사과', translation: 'apple', pos: 'nouns'),
          VocabItem(targetWord: '바나나', translation: 'banana', pos: 'nouns'),
          VocabItem(targetWord: '먹다', translation: 'to eat', pos: 'verbs'),
          VocabItem(targetWord: '마시다', translation: 'to drink', pos: 'verbs'),
        ]);

        // Create Lesson 2 (newer) with adjectives
        final lesson2 = Lesson(targetLanguage: 'ko', title: 'Lesson 2');
        lesson2.vocabularies.addAll([
          VocabItem(targetWord: '크다', translation: 'big', pos: 'adjectives'),
          VocabItem(targetWord: '작다', translation: 'small', pos: 'adjectives'),
        ]);

        provider.lessons.addAll([lesson1, lesson2]);

        final queue = provider.getStudyQueue(dueOnly: false);
        expect(queue, hasLength(6));

        // All cards from Lesson 1 must come before all cards from Lesson 2
        final lesson1Indices = <int>[];
        final lesson2Indices = <int>[];
        for (var i = 0; i < queue.length; i++) {
          if (queue[i].lesson.id == lesson1.id) {
            lesson1Indices.add(i);
          } else if (queue[i].lesson.id == lesson2.id) {
            lesson2Indices.add(i);
          }
        }

        expect(lesson1Indices.length, 4);
        expect(lesson2Indices.length, 2);
        expect(
          lesson1Indices.last < lesson2Indices.first,
          isTrue,
          reason: 'Oldest inserted lessons must be prioritized first',
        );

        // Test Recent Mistakes queue filter
        expect(provider.totalRecentMistakes, 0);
        SrsService.processReview(
          lesson1.vocabularies[0].cardTargetToNative,
          SrsRating.again,
        );
        expect(provider.totalRecentMistakes, 1);

        final mistakesQueue = provider.getRecentMistakesQueue();
        expect(mistakesQueue, hasLength(1));
        expect(mistakesQueue.first.vocab.targetWord, '사과');
      },
    );

    test('Again and Hard repeat in less than 24 hours, and 24h review limit is enforced', () async {
      final now = DateTime.now();

      // 1. Again scheduling
      final againCard = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(againCard, SrsRating.again);
      expect(againCard.interval, 0);
      expect(againCard.status, SrsStatus.learning);
      // Repeating in ~1 hour (less than 24 hours)
      expect(againCard.dueDate.isAfter(now), isTrue);
      expect(againCard.dueDate.difference(now).inHours, 1); // 1 hour difference
      expect(againCard.dueDate.difference(now).inMinutes >= 55, isTrue);
      // Currently scheduled in the future, so not due yet
      expect(againCard.isDue, isFalse);

      // 2. Hard scheduling for learning card
      final hardCard = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(hardCard, SrsRating.hard);
      expect(hardCard.interval, 1); // hidden interval; shown as 12 h
      expect(
        hardCard.dueDate.difference(now).inHours,
        12,
      ); // 12 hours (less than 24h)
      expect(hardCard.isDue, isFalse);

      // 3. 24-hour review limit in AppProvider
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_max_reviews_24h': 2,
      });

      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      provider.lessons.clear();

      // Already-seen cards that are due: new cards have their own limit.
      VocabItem dueVocab(int n) => VocabItem(
        targetWord: '단어$n',
        translation: 'word $n',
        pos: 'nouns',
        cardTargetToNative: SrsCard(
          direction: CardDirection.targetToNative,
          status: SrsStatus.review,
          dueDate: now.subtract(const Duration(days: 1)),
        ),
      );
      final lesson = Lesson(targetLanguage: 'ko', title: 'Review Limit Lesson');
      lesson.vocabularies.addAll([dueVocab(1), dueVocab(2), dueVocab(3)]);
      provider.lessons.add(lesson);

      expect(provider.maxReviews24h, 2);
      expect(provider.remainingReviews24h, 2);

      // Only 2 cards should be returned due to the 24h review limit
      final queue = provider.getStudyQueue(dueOnly: true);
      expect(queue, hasLength(2));

      // After 2 reviews, remaining reviews is 0
      await provider.recordCardReview(queue[0].card, SrsRating.good);
      await provider.recordCardReview(queue[1].card, SrsRating.good);
      expect(provider.reviewsInLast24Hours, 2);
      expect(provider.remainingReviews24h, 0);

      // Queue is now empty for due cards
      final emptyDueQueue = provider.getStudyQueue(dueOnly: true);
      expect(emptyDueQueue, isEmpty);

      // But cram mode (dueOnly: false) still allows studying all cards
      final cramQueue = provider.getStudyQueue(dueOnly: false);
      expect(cramQueue, hasLength(3));
    });
  });

  group('saving a review (#484)', () {
    late AppProvider provider;
    late VocabItem apple;
    late VocabItem pear;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
      });
      provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      apple = VocabItem(targetWord: '사과', translation: 'apple', pos: 'noun');
      pear = VocabItem(targetWord: '배', translation: 'pear', pos: 'noun');
      provider.lessons.add(
        Lesson(targetLanguage: 'ko', title: 'Fruit', vocabularies: [apple]),
      );
      provider.lessons.add(
        Lesson(
          targetLanguage: 'ko',
          title: 'More fruit',
          vocabularies: [pear, apple],
        ),
      );
      await provider.saveState();
    });

    tearDown(() => provider.dispose());

    VocabItem saved(List<Lesson> lessons, VocabItem word) => lessons
        .expand((lesson) => lesson.vocabularies)
        .firstWhere((vocab) => vocab.id == word.id);

    test('a rating saves the rated word alone', () async {
      pear.notes = 'changed, not saved';

      await provider.recordCardReview(apple.cardTargetToNative, SrsRating.good);

      final lessons = await StorageService.loadLessons();
      expect(saved(lessons, apple).cardTargetToNative.repetitions, 1);
      expect(
        lessons[1].vocabularies[1].cardTargetToNative.repetitions,
        1,
        reason: 'the copy in the second lesson too',
      );
      expect(saved(lessons, pear).notes, isEmpty);
    });

    test('re-rating and undoing save the word too', () async {
      final card = apple.cardTargetToNative;
      final at = DateTime.now();
      await provider.recordCardReview(card, SrsRating.again, at: at);
      Future<SrsCard> savedCard() async =>
          saved(await StorageService.loadLessons(), apple).cardTargetToNative;

      // The caller reschedules the card, then recounts the review.
      card.lastRating = SrsRating.good;
      await provider.recountCardReview(
        at,
        SrsRating.again,
        SrsRating.good,
        card: card,
      );
      expect((await savedCard()).lastRating, SrsRating.good);

      // The caller restores the card, then undoes the review.
      card
        ..repetitions = 0
        ..status = SrsStatus.isNew
        ..lastRating = null;
      await provider.undoCardReview(at, SrsRating.good, card: card);
      expect((await savedCard()).status, SrsStatus.isNew);
      expect((await savedCard()).lastRating, isNull);
    });

    test('suspending or resetting a card saves its word alone', () async {
      final card = apple.cardTargetToNative;
      await provider.recordCardReview(card, SrsRating.good);
      pear.notes = 'changed, not saved';
      // Read from the database as it is: loading lessons would make them
      // the ones saved, and the provider's a full save's.
      Future<List<Map<String, Object?>>> savedWords() async => [
        for (final lesson
            in await (await StorageService.openLibraryStore()).read(
              LibraryStore.lessonsKey,
            ) as List)
          for (final vocab in (lesson as Map)['vocabularies'] as List)
            Map<String, Object?>.from(vocab as Map),
      ];
      Future<Map<String, Object?>> savedCard() async => Map.of(
        (await savedWords()).firstWhere(
              (vocab) => vocab['id'] == apple.id,
            )['cardTargetToNative']
            as Map<String, Object?>,
      );

      await provider.setCardSuspended(card, true);
      expect((await savedCard())['isSuspended'], isTrue);

      await provider.resetCardSrs(card);
      expect((await savedCard())['repetitions'], 0);
      expect((await savedCard())['isSuspended'], isTrue, reason: 'still');

      final savedPear = (await savedWords()).firstWhere(
        (vocab) => vocab['id'] == pear.id,
      );
      expect(savedPear['notes'] ?? '', isEmpty);
    });

    test('a card in no lesson saves every lesson', () async {
      pear.notes = 'saved with the rest';

      await provider.saveCards([
        SrsCard(direction: CardDirection.targetToNative),
      ]);

      expect(
        saved(await StorageService.loadLessons(), pear).notes,
        'saved with the rest',
      );
    });
  });

  group('new cards continue from the lesson last studied directly (#225)', () {
    late AppProvider provider;
    late List<Lesson> korean;

    Future<AppProvider> load() async {
      final loaded = AppProvider();
      while (loaded.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return loaded;
    }

    Lesson lesson(String language, String title) => Lesson(
      targetLanguage: language,
      title: title,
      vocabularies: [
        for (final n in [1, 2])
          VocabItem(
            targetWord: '$title$n',
            translation: '$title$n',
            pos: 'noun',
          ),
      ],
    );

    /// The lessons of the main review's new cards, in the order they come.
    List<String> newCardLessons(AppProvider p) {
      final titles = <String>[];
      for (final item in p.getStudyQueue()) {
        if (!item.card.isNewCard) continue;
        if (titles.isEmpty || titles.last != item.lesson.title) {
          titles.add(item.lesson.title);
        }
      }
      return titles;
    }

    /// Starts the first new card of [lesson], in a review opened from
    /// [fromLessonId] (null: the review of every lesson).
    Future<void> startNewCard(Lesson lesson, {String? fromLessonId}) =>
        provider.recordCardReview(
          lesson.vocabularies.first.cardTargetToNative,
          SrsRating.good,
          language: lesson.languageKey,
          fromLessonId: fromLessonId,
        );

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_max_new_cards_24h': -1,
      });
      provider = await load();
      korean = [
        for (final t in ['K1', 'K2', 'K3']) lesson('ko', t),
      ];
      provider.lessons.addAll(korean);
      await provider.saveState();
      await provider.setActiveLanguage(korean.first.languageKey);
    });

    tearDown(() => provider.dispose());

    test('never studied directly: the topmost lesson first', () {
      expect(newCardLessons(provider), ['K1', 'K2', 'K3']);
    });

    test(
      'starts at the lesson studied directly, then goes down and wraps',
      () async {
        await startNewCard(korean[1], fromLessonId: korean[1].id);

        expect(newCardLessons(provider), ['K2', 'K3', 'K1']);
      },
    );

    test('studying the topmost lesson directly brings it back first', () async {
      await startNewCard(korean[1], fromLessonId: korean[1].id);
      await startNewCard(korean[0], fromLessonId: korean[0].id);

      expect(newCardLessons(provider), ['K1', 'K2', 'K3']);
    });

    test(
      'a spill-over in the review of every lesson does not move it',
      () async {
        await startNewCard(korean[1], fromLessonId: korean[1].id);
        await startNewCard(korean[2]);

        expect(newCardLessons(provider), ['K2', 'K3', 'K1']);
      },
    );

    test('an imported lesson\'s history does not move it', () async {
      await startNewCard(korean[0], fromLessonId: korean[0].id);
      // As a Pleco import or a sync sets it: started later, but not here.
      final imported = korean[2].vocabularies.first.cardNativeToTarget;
      imported.introducedAt = DateTime.now().add(const Duration(minutes: 1));

      expect(newCardLessons(provider), ['K1', 'K2', 'K3']);
    });

    test('each language keeps its own', () async {
      final chinese = [lesson('zh', 'Z1'), lesson('zh', 'Z2')];
      provider.lessons.addAll(chinese);
      await startNewCard(korean[2], fromLessonId: korean[2].id);
      await startNewCard(chinese[0], fromLessonId: chinese[0].id);

      expect(newCardLessons(provider), ['K3', 'K1', 'K2']);
    });

    Future<void> reorder(List<Lesson> lessons) => provider
        .saveLessonHierarchyOrder([for (final l in lessons) 'lesson:${l.id}']);

    test('reordered, never studied directly: the new topmost first', () async {
      await reorder([korean[2], korean[0], korean[1]]);

      expect(newCardLessons(provider), ['K3', 'K1', 'K2']);
    });

    test('reordered: goes on down the new order', () async {
      await startNewCard(korean[0], fromLessonId: korean[0].id);
      await reorder([korean[1], korean[0], korean[2]]);

      expect(newCardLessons(provider), ['K1', 'K3', 'K2']);
    });

    Future<void> restart() async {
      provider.dispose();
      provider = await load();
      await provider.setActiveLanguage(korean.first.languageKey);
    }

    test(
      'after the update, guessed once from where cards were started',
      () async {
        // Started in the review of every lesson, before the start was kept.
        await startNewCard(korean[1]);
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('lingua_srs_new_card_lessons_guessed');
        await restart();

        expect(newCardLessons(provider), ['K2', 'K3', 'K1']);

        // Not again: a lesson started later outside a lesson's review, as
        // by an import's history, doesn't take it.
        await startNewCard(korean[2]);
        await restart();

        expect(newCardLessons(provider), ['K2', 'K3', 'K1']);
      },
    );

    test('a new install guesses nothing later', () async {
      await startNewCard(korean[1]);
      await restart();

      expect(newCardLessons(provider), ['K1', 'K2', 'K3']);
    });

    test('a pulled record moves it and is kept', () async {
      await startNewCard(korean[0], fromLessonId: korean[0].id);

      await provider.apply('device-a', {
        SyncRecordKey(SyncKinds.newCardLesson, korean.first.languageKey): {
          'lessonId': korean[2].id,
          'at': DateTime.now()
              .add(const Duration(minutes: 1))
              .toUtc()
              .toIso8601String(),
        },
      });
      expect(newCardLessons(provider), ['K3', 'K1', 'K2']);

      await restart();
      expect(newCardLessons(provider), ['K3', 'K1', 'K2']);
    });

    test('is synced as a record of its language', () async {
      await startNewCard(korean[1], fromLessonId: korean[1].id);

      final record = provider.syncSnapshot(
        'device-a',
      )[SyncRecordKey(SyncKinds.newCardLesson, korean.first.languageKey)];

      expect(record?['lessonId'], korean[1].id);
    });

    test('is kept after a restart', () async {
      await startNewCard(korean[1], fromLessonId: korean[1].id);
      provider.dispose();

      provider = await load();
      await provider.setActiveLanguage(korean.first.languageKey);

      expect(newCardLessons(provider), ['K2', 'K3', 'K1']);
    });
  });

  group('new Chinese words of known characters first', () {
    late AppProvider provider;
    late Lesson lesson;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_max_new_cards_24h': 1,
      });
      provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      VocabItem noun(String word) =>
          VocabItem(targetWord: word, translation: word, pos: 'noun');
      // Reviewed in another lesson, as by a Pleco import: 安 and 心 known.
      final reviewed = noun('安心');
      reviewed.cardTargetToNative
        ..status = SrsStatus.review
        ..interval = 30
        ..lastReviewed = DateTime.now()
        ..dueDate = DateTime.now().add(const Duration(days: 30));
      lesson = Lesson(
        targetLanguage: 'zh-CN',
        title: 'Level 7-9',
        vocabularies: [
          for (final word in ['猫', '小狗', '安静', '心安']) noun(word),
        ],
      );
      provider.lessons.addAll([
        Lesson(
          targetLanguage: 'zh-CN',
          title: 'Pleco',
          vocabularies: [reviewed],
        ),
        lesson,
      ]);
      await provider.saveState();
      await provider.setActiveLanguage(lesson.languageKey);
    });

    tearDown(() => provider.dispose());

    List<String> newWords(List<StudyCardItem> queue) => [
      for (final item in queue)
        if (item.card.isNewCard) item.vocab.targetWord,
    ];

    test('the review takes the word whose characters are all known', () {
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getStudyQueue()), ['心安']);
      }
    });

    test('Learn New Words does too, then the half-known word', () async {
      await provider.setMaxNewCards24h(2);
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getLearnNewQueue(lesson.id)), ['心安', '安静']);
      }
    });

    test('a word learned now makes its characters known', () async {
      final quiet = lesson.vocabularies.firstWhere(
        (word) => word.targetWord == '安静',
      );
      await provider.recordCardReview(
        quiet.cardTargetToNative,
        SrsRating.good,
        language: lesson.languageKey,
      );
      final heart = lesson.vocabularies.firstWhere(
        (word) => word.targetWord == '心安',
      );
      await provider.recordCardReview(
        heart.cardTargetToNative,
        SrsRating.good,
        language: lesson.languageKey,
      );
      await provider.setMaxNewCards24h(null);
      // 静 is known now, but no word left has it; 小狗 and 猫 tie.
      expect(newWords(provider.getStudyQueue()), unorderedEquals(['猫', '小狗']));
    });
  });
}
