import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/seen_sentence.dart';
import 'package:lingua_srs/models/sentence.dart';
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

  test('new Korean words of known Hanja come first, and those without '
      'Hanja are shuffled with those of new Hanja', () async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_max_new_cards_24h': 2,
    });
    final provider = AppProvider();
    addTearDown(provider.dispose);
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    VocabItem noun(String word, [String hanja = '']) => VocabItem(
      targetWord: word,
      hanja: hanja,
      translation: word,
      pos: 'noun',
    );
    void review(VocabItem word) => word.cardTargetToNative
      ..status = SrsStatus.review
      ..lastReviewed = DateTime.now()
      ..dueDate = DateTime.now().add(const Duration(days: 30));
    final student = noun('학생', '學生');
    review(student);
    // A reviewed Chinese word: its characters are not known in Korean.
    final chinese = noun('電話');
    review(chinese);
    final lesson = Lesson(
      targetLanguage: 'ko',
      title: 'New',
      vocabularies: [
        noun('나무'),
        noun('전화', '電話'),
        noun('학교', '學校'),
        noun('생학', '生學'),
      ],
    );
    provider.lessons.addAll([
      Lesson(targetLanguage: 'ko', title: 'Old', vocabularies: [student]),
      Lesson(targetLanguage: 'zh-TW', title: 'Zh', vocabularies: [chinese]),
      lesson,
    ]);
    // Sentences in Hangul have no Hanja, so they say nothing of the words.
    final sentence = await provider.addSentenceToPool(
      Sentence(targetText: '나무가 있어요.', translationText: 'A tree.'),
    );
    await provider.linkSentenceToVocab(lesson.vocabularies.first, sentence.id);
    await provider.saveState();
    await provider.setActiveLanguage(lesson.languageKey);
    List<String> newWords(List<StudyCardItem> queue) => [
      for (final item in queue)
        if (item.card.isNewCard) item.vocab.targetWord,
    ];

    for (var i = 0; i < 10; i++) {
      expect(newWords(provider.getStudyQueue()), ['생학', '학교']);
      expect(newWords(provider.getLearnNewQueue(lesson.id)), ['생학', '학교']);
    }

    await provider.setMaxNewCards24h(null);
    final thirds = <String>{};
    for (var i = 0; i < 60; i++) {
      final words = newWords(provider.getStudyQueue());
      expect(words.take(2), ['생학', '학교']);
      thirds.add(words[2]);
    }
    expect(thirds, {'나무', '전화'});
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

    /// Adds [text] to the pool, linked to [word] of the lesson if given.
    Future<Sentence> addSentence(String text, {String? word}) async {
      final sentence = await provider.addSentenceToPool(
        Sentence(targetText: text, translationText: 'meaning of $text'),
      );
      if (word != null) {
        await provider.linkSentenceToVocab(
          lesson.vocabularies.firstWhere((v) => v.targetWord == word),
          sentence.id,
        );
      }
      return sentence;
    }

    test('a word of a sentence seen on a review card comes first', () async {
      final sentence = await addSentence('安心的小狗。');
      await provider.setMaxNewCards24h(2);
      expect(newWords(provider.getStudyQueue()), ['心安', '安静']);

      await provider.recordSentenceShown(
        sentence,
        language: lesson.languageKey,
      );
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getStudyQueue()), ['小狗', '心安']);
        expect(newWords(provider.getLearnNewQueue(lesson.id)), ['小狗', '心安']);
      }
    });

    test('a one-character word in a seen sentence does not', () async {
      final sentence = await addSentence('猫头鹰。');
      await provider.recordSentenceShown(
        sentence,
        language: lesson.languageKey,
      );
      expect(newWords(provider.getStudyQueue()), ['心安']);
    });

    test('another card of a reviewed word does not', () async {
      final pleco = provider.lessons.first;
      pleco.vocabularies.single.cardNativeToTarget.isEnabled = true;
      pleco.vocabularies.add(
        VocabItem(targetWord: '小狗', translation: 'dog', pos: 'noun'),
      );
      for (final text in ['我安心了。', '一只小狗。']) {
        await provider.recordSentenceShown(
          await addSentence(text),
          language: lesson.languageKey,
        );
      }
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getLearnNewQueue(pleco.id)), ['小狗']);
      }
    });

    test('of words of known characters, one whose sentence is of known '
        'characters comes first', () async {
      lesson.vocabularies.add(
        VocabItem(targetWord: '安安心心', translation: 'calm', pos: 'noun'),
      );
      await addSentence('他很心安。', word: '心安');
      await addSentence('安安心心，安心！', word: '安安心心');
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getStudyQueue()), ['安安心心']);
      }
    });

    test('seen sentences are counted, and kept after a restart', () async {
      final sentence = await addSentence('安心的小狗。');
      final gone = await addSentence('再见。');
      final language = lesson.languageKey;
      final first = DateTime.utc(2026, 12, 21, 10);
      final last = DateTime.utc(2026, 12, 22, 10);
      for (final at in [first, last]) {
        await provider.recordSentenceShown(
          sentence,
          language: language,
          at: at,
        );
      }
      await provider.recordSentenceShown(gone, language: language, at: last);
      await provider.deleteSentenceFromPool(gone);

      final restarted = AppProvider();
      addTearDown(restarted.dispose);
      while (restarted.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // Without the deleted sentence's.
      expect(restarted.seenSentencesOf(language), {
        sentence.id: SeenSentence(lastShown: last.toLocal(), count: 2),
      });
    });

    test('a sentence merged into another takes its record along', () async {
      final language = lesson.languageKey;
      final a = await addSentence('安心的小狗。');
      final b = await addSentence('安心的小猫。');
      final first = DateTime(2026, 12, 21);
      final last = DateTime(2026, 12, 22);
      await provider.recordSentenceShown(a, language: language, at: last);
      await provider.recordSentenceShown(b, language: language, at: first);

      // Edited to be the same sentence, the two become one.
      final kept = await provider.updateSentenceInPool(
        b
          ..targetText = a.targetText
          ..translationText = a.translationText,
      );
      expect(provider.seenSentencesOf(language), {
        kept.id: SeenSentence(lastShown: last, count: 2),
      });
    });

    test('a sentence seen on another device counts here', () async {
      final sentence = await addSentence('安心的小狗。');
      final language = lesson.languageKey;
      final seen = SeenSentence(lastShown: DateTime(2026, 12, 22), count: 1);
      expect(newWords(provider.getStudyQueue()), ['心安']);

      await provider.apply('device-a', {
        SyncRecordKey(
          SyncKinds.seenSentence,
          SyncKinds.seenSentenceId(language, sentence.id),
        ): seen
            .toJson(),
      });

      expect(newWords(provider.getStudyQueue()), ['小狗']);
      expect(provider.seenSentencesOf(language), {sentence.id: seen});
      expect(await StorageService.loadSeenSentences(), {
        language: {sentence.id: seen},
      });
    });

    test('each language keeps its own seen sentences', () async {
      final taiwan = Lesson(
        targetLanguage: 'zh-TW',
        title: 'Taiwan',
        vocabularies: [
          for (final word in ['安心', '小狗'])
            VocabItem(targetWord: word, translation: word, pos: 'noun'),
        ],
      );
      taiwan.vocabularies.first.cardTargetToNative
        ..status = SrsStatus.review
        ..lastReviewed = DateTime.now()
        ..dueDate = DateTime.now().add(const Duration(days: 30));
      taiwan.vocabularies.add(
        VocabItem(targetWord: '心安', translation: 'x', pos: 'noun'),
      );
      provider.lessons.add(taiwan);
      final sentence = await addSentence('安心的小狗。');
      final at = DateTime.utc(2026, 12, 22, 10);
      await provider.recordSentenceShown(
        sentence,
        language: lesson.languageKey,
        at: at,
      );

      expect(provider.seenSentencesOf(taiwan.languageKey), isEmpty);
      expect(newWords(provider.getLearnNewQueue(taiwan.id)), ['心安']);
      expect(newWords(provider.getLearnNewQueue(lesson.id)), ['小狗']);
    });
  });

  group('new words of seen sentences first, in any language', () {
    late AppProvider provider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_max_new_cards_24h': 1,
      });
      provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });

    tearDown(() => provider.dispose());

    Future<Lesson> addLesson(String language, List<VocabItem> words) async {
      final lesson = Lesson(
        targetLanguage: language,
        title: language,
        vocabularies: words,
      );
      provider.lessons.add(lesson);
      await provider.saveState();
      return lesson;
    }

    VocabItem noun(String word, {String kanji = ''}) => VocabItem(
      targetWord: word,
      translation: word,
      pos: 'noun',
      kanji: kanji,
    );

    Future<void> see(Lesson lesson, String text) async =>
        provider.recordSentenceShown(
          await provider.addSentenceToPool(
            Sentence(targetText: text, translationText: 'meaning of $text'),
          ),
          language: lesson.languageKey,
        );

    List<String> newWords(List<StudyCardItem> queue) => [
      for (final item in queue)
        if (item.card.isNewCard) item.vocab.targetWord,
    ];

    for (final (language, words, sentence, first) in [
      ('ja', ['犬', '猫', '飲む', '山'], '水を飲んだ。', '飲む'),
      ('ko', ['가방', '가수', '가다', '가족'], '집에 갔어요.', '가다'),
      ('en', ['cat', 'dog', 'art', 'hen'], 'Then the ART party', 'art'),
    ]) {
      test('$language: in a review and in Learn New Words', () async {
        final lesson = await addLesson(language, words.map(noun).toList());
        await provider.setActiveLanguage(lesson.languageKey);
        await see(lesson, sentence);
        for (var i = 0; i < 10; i++) {
          expect(newWords(provider.getStudyQueue()), [first]);
          expect(newWords(provider.getLearnNewQueue(lesson.id)), [first]);
        }
      });
    }

    test('a word in kana is found by its kanji', () async {
      final lesson = await addLesson('ja', [
        for (final word in ['いぬ', 'ねこ', 'やま']) noun(word),
        noun('すし', kanji: '寿司'),
      ]);
      await provider.setActiveLanguage(lesson.languageKey);
      await see(lesson, '寿司を食べた。');
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getStudyQueue()), ['すし']);
      }
    });

    test('a sentence seen in one language does not count in another', () async {
      final japanese = await addLesson('ja', [noun('学校'), noun('先生')]);
      final english = await addLesson('en', [noun('school'), noun('teacher')]);
      await see(japanese, '学校の先生 (school)');
      await see(english, 'a teacher 学校');
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getLearnNewQueue(english.id)), ['teacher']);
      }
      expect(provider.seenSentencesOf(japanese.languageKey), hasLength(1));
      expect(provider.seenSentencesOf(english.languageKey), hasLength(1));
    });

    test('another card of a reviewed word does not come first', () async {
      final reviewed = noun('飲む')..cardNativeToTarget.isEnabled = true;
      reviewed.cardTargetToNative
        ..status = SrsStatus.review
        ..lastReviewed = DateTime.now()
        ..dueDate = DateTime.now().add(const Duration(days: 30));
      final lesson = await addLesson('ja', [reviewed, noun('お茶')]);
      await see(lesson, 'お茶を飲んだ。');
      for (var i = 0; i < 10; i++) {
        expect(newWords(provider.getLearnNewQueue(lesson.id)), ['お茶']);
      }
    });
  });
}
