import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/study/srs_service.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/widgets/card_direction_chip.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/library_files.dart';
import '../support/secret_storage_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  final storageDirectory = Directory.systemTemp.createTempSync(
    'lingua_srs_new_vs_due_test_',
  );
  setUp(() => deleteLibraryFiles(storageDirectory));
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(pathProviderChannel, (call) async {
        if (call.method == 'getApplicationSupportDirectory') {
          return storageDirectory.path;
        }
        throw MissingPluginException('Unexpected method: ${call.method}');
      });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await storageDirectory.delete(recursive: true);
  });

  group('SrsCard: new is not due', () {
    test('a fresh card is new and available, but not due', () {
      final card = SrsCard(direction: CardDirection.targetToNative);

      expect(card.isNewCard, isTrue);
      expect(card.isDue, isFalse);
      expect(card.isAvailable, isTrue);
      expect(card.introducedAt, isNull);
    });

    test('a disabled card is neither new nor due nor available', () {
      final card = SrsCard(
        direction: CardDirection.targetToNative,
        isEnabled: false,
      );

      expect(card.isNewCard, isFalse);
      expect(card.isDue, isFalse);
      expect(card.isAvailable, isFalse);
    });

    test('a reviewed card is due only once its due date has passed', () {
      final now = DateTime.now();
      final scheduled = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        dueDate: now.add(const Duration(hours: 5)),
      );
      final overdue = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        dueDate: now.subtract(const Duration(minutes: 1)),
      );

      expect(scheduled.isDue, isFalse);
      expect(scheduled.isNewCard, isFalse);
      expect(scheduled.isAvailable, isFalse);
      expect(overdue.isDue, isTrue);
      expect(overdue.isNewCard, isFalse);
      expect(overdue.isAvailable, isTrue);
    });

    test('the first review introduces the card, later ones keep the time', () {
      final card = SrsCard(direction: CardDirection.targetToNative);

      SrsService.processReview(card, SrsRating.good);
      final introducedAt = card.introducedAt;

      expect(introducedAt, isNotNull);
      expect(card.isNewCard, isFalse);
      expect(card.isDue, isFalse);

      SrsService.processReview(card, SrsRating.good);
      expect(card.introducedAt, introducedAt);
    });

    test('Again on a new card introduces it and makes it due in an hour', () {
      final card = SrsCard(direction: CardDirection.targetToNative);

      SrsService.processReview(card, SrsRating.again);

      expect(card.introducedAt, isNotNull);
      expect(card.status, SrsStatus.learning);
      expect(card.isNewCard, isFalse);
      expect(card.isDue, isFalse);

      card.dueDate = DateTime.now().subtract(const Duration(minutes: 1));
      expect(card.isDue, isTrue);
    });

    test('previewing the interval buttons does not introduce the card', () {
      final card = SrsCard(direction: CardDirection.targetToNative);

      for (final rating in SrsRating.values) {
        SrsService.previewInterval(card, rating);
      }

      expect(card.introducedAt, isNull);
      expect(card.status, SrsStatus.isNew);
      expect(card.isNewCard, isTrue);
    });

    test('resetting progress makes the card new again', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(card, SrsRating.good);

      card.resetProgress();

      expect(card.introducedAt, isNull);
      expect(card.isNewCard, isTrue);
    });

    test('introducedAt survives JSON, and old saves without it still load', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      SrsService.processReview(card, SrsRating.good);

      final restored = SrsCard.fromJson(card.toJson());
      expect(restored.introducedAt, card.introducedAt);

      final legacy = card.toJson()..remove('introducedAt');
      expect(SrsCard.fromJson(legacy).introducedAt, isNull);
    });

    test('restoring a history record takes the card back to new', () {
      final card = SrsCard(direction: CardDirection.targetToNative);
      final record = ReviewHistoryRecord.capture(
        queueIndex: 0,
        card: card,
        rating: SrsRating.good,
      );
      SrsService.processReview(card, SrsRating.good);
      expect(card.introducedAt, isNotNull);

      record.restore();

      expect(card.introducedAt, isNull);
      expect(card.status, SrsStatus.isNew);
      expect(card.isNewCard, isTrue);
    });
  });

  group('Lesson counts', () {
    test('new cards are counted as new, not as due', () {
      final lesson = Lesson(targetLanguage: 'ko', title: 'Counts');
      lesson.vocabularies.addAll([
        VocabItem(targetWord: '새1', translation: 'new 1', pos: 'nouns'),
        VocabItem(targetWord: '새2', translation: 'new 2', pos: 'nouns'),
        VocabItem(
          targetWord: '복습',
          translation: 'due',
          pos: 'nouns',
          cardTargetToNative: SrsCard(
            direction: CardDirection.targetToNative,
            status: SrsStatus.review,
            dueDate: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ),
      ]);

      expect(lesson.newCardsCount, 2);
      expect(lesson.dueCardsCount, 1);
      expect(lesson.activeCardsCount, 3);
    });
  });

  group('Study queue and daily limits', () {
    Future<AppProvider> newProvider({
      int? maxReviews,
      int? maxNewCards,
      String? remoteActivity,
    }) async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
        'lingua_srs_max_reviews_24h': ?maxReviews,
        'lingua_srs_max_new_cards_24h': ?maxNewCards,
        'lingua_srs_sync_remote_activity': ?remoteActivity,
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      provider.lessons.clear();
      return provider;
    }

    VocabItem newVocab(String name) =>
        VocabItem(targetWord: name, translation: name, pos: 'nouns');

    VocabItem dueVocab(String name) => VocabItem(
      targetWord: name,
      translation: name,
      pos: 'nouns',
      cardTargetToNative: SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        dueDate: DateTime.now().subtract(const Duration(days: 1)),
      ),
    );

    Lesson lessonWith(
      String title,
      List<VocabItem> vocab, {
      String? unitTitle,
    }) {
      final lesson = Lesson(
        targetLanguage: 'ko',
        title: title,
        unitTitle: unitTitle,
      );
      lesson.vocabularies.addAll(vocab);
      return lesson;
    }

    test('defaults are 100 reviews and 10 new cards per 24 hours', () async {
      final provider = await newProvider();

      expect(provider.maxReviews24h, 100);
      expect(provider.maxNewCards24h, 10);
      expect(provider.remainingReviews24h, 100);
      expect(provider.remainingNewCards24h, 10);
    });

    test('the new-card limit is saved and loaded', () async {
      final provider = await newProvider();

      await provider.setMaxNewCards24h(5);

      expect(provider.maxNewCards24h, 5);
      expect(await StorageService.loadMaxNewCards24h(), 5);
    });

    test('a fresh day starts with reviews before new cards', () async {
      final provider = await newProvider();
      provider.lessons.add(
        lessonWith('Mixed', [
          newVocab('새1'),
          newVocab('새2'),
          dueVocab('복습1'),
          dueVocab('복습2'),
          newVocab('새3'),
        ]),
      );

      final queue = provider.getStudyQueue(dueOnly: true);

      expect(queue, hasLength(5));
      expect(queue.take(2).every((item) => item.card.isDue), isTrue);
      expect(queue.skip(2).every((item) => item.card.isNewCard), isTrue);
    });

    test('new cards are mixed in after the first 10 reviews', () async {
      final provider = await newProvider();
      provider.lessons.add(
        lessonWith('Lead-in', [
          for (var i = 0; i < 20; i++) dueVocab('복습$i'),
          for (var i = 0; i < 2; i++) newVocab('새$i'),
        ]),
      );

      final queue = provider.getStudyQueue(dueOnly: true);
      final newPositions = [
        for (var i = 0; i < queue.length; i++)
          if (queue[i].card.isNewCard) i,
      ];

      expect(queue, hasLength(22));
      expect(queue.take(10).every((item) => item.card.isDue), isTrue);
      // 10 reviews left after the lead-in: one new card every 5.
      expect(newPositions, [10, 16]);
    });

    test("today's reviews shorten the lead-in", () async {
      final provider = await newProvider();
      provider.lessons.add(
        lessonWith('Later today', [
          for (var i = 0; i < 15; i++) dueVocab('복습$i'),
          newVocab('새'),
        ]),
      );
      final first = provider.getStudyQueue(dueOnly: true);
      for (final item in first.take(3)) {
        await provider.recordCardReview(item.card, SrsRating.good);
      }

      expect(provider.seenCardReviewsToday, 3);
      final queue = provider.getStudyQueue(dueOnly: true);
      expect(queue, hasLength(13));
      expect(queue.indexWhere((item) => item.card.isNewCard), 7);
    });

    test("another device's reviews count toward today's lead-in on their "
        'day only', () async {
      String dayOf(DateTime time) =>
          time.toIso8601String().substring(0, 'yyyy-mm-dd'.length);
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      final provider = await newProvider(
        remoteActivity: jsonEncode({
          'phone:${dayOf(now)}': {
            'day': dayOf(now),
            'count': 5,
            'newCards': 1,
            'reviews': <String>[],
          },
          'phone:${dayOf(yesterday)}': {
            'day': dayOf(yesterday),
            'count': 9,
            'reviews': <String>[],
          },
        }),
      );
      provider.lessons.add(lessonWith('Synced', [dueVocab('복습')]));

      expect(provider.seenCardReviewsToday, 4);
      expect(provider.dailyReviewCounts[yesterday], 9);
    });

    test('new cards started today do not count toward the lead-in', () async {
      final provider = await newProvider();
      provider.lessons.add(
        lessonWith('New only', [for (var i = 0; i < 3; i++) newVocab('새$i')]),
      );
      final first = provider.getStudyQueue(dueOnly: true);
      await provider.recordCardReview(first.first.card, SrsRating.good);

      expect(provider.seenCardReviewsToday, 0);
    });

    test('reviews are shuffled across lessons', () async {
      final provider = await newProvider();
      final first = lessonWith('First', [
        for (var i = 0; i < 10; i++) dueVocab('하나$i'),
      ]);
      final second = lessonWith('Second', [
        for (var i = 0; i < 10; i++) dueVocab('둘$i'),
      ]);
      provider.lessons.addAll([first, second]);

      final lessonIds = provider
          .getStudyQueue(dueOnly: true)
          .map((item) => item.lesson.id)
          .toList();

      expect(lessonIds, hasLength(20));
      // Lesson blocks would switch lessons once; a shuffle switches more
      // (both blocks by chance is about 1 in 92,000).
      var switches = 0;
      for (var i = 1; i < lessonIds.length; i++) {
        if (lessonIds[i] != lessonIds[i - 1]) switches++;
      }
      expect(switches, greaterThan(1));
    });

    test(
      'the new-card limit caps new cards without touching due ones',
      () async {
        final provider = await newProvider(maxNewCards: 3);
        provider.lessons.add(
          lessonWith('Capped', [
            for (var i = 0; i < 5; i++) newVocab('새$i'),
            for (var i = 0; i < 2; i++) dueVocab('복습$i'),
          ]),
        );

        final queue = provider.getStudyQueue(dueOnly: true);

        expect(queue, hasLength(5));
        expect(queue.where((item) => item.card.isDue), hasLength(2));
        expect(queue.where((item) => item.card.isNewCard), hasLength(3));
      },
    );

    test('new cards follow saved lesson ordering', () async {
      final provider = await newProvider(maxNewCards: 1);
      final first = lessonWith('First', [newVocab('하나')]);
      final movedUp = lessonWith('Moved up', [newVocab('둘')]);
      provider.lessons.addAll([first, movedUp]);
      await provider.saveLessonHierarchyOrder([
        'lesson:${movedUp.id}',
        'lesson:${first.id}',
      ]);

      expect(
        provider.getStudyQueue(dueOnly: true).single.lesson.id,
        movedUp.id,
      );
    });

    test('new cards follow saved unit ordering', () async {
      final provider = await newProvider(maxNewCards: 1);
      final laterUnit = lessonWith('Later', [
        newVocab('나중'),
      ], unitTitle: 'Later Unit');
      final movedUnit = lessonWith('Moved', [
        newVocab('먼저'),
      ], unitTitle: 'Moved Unit');
      provider.lessons.addAll([laterUnit, movedUnit]);
      await provider.saveLessonHierarchyOrder([
        'folder:moved unit',
        'folder:later unit',
      ]);

      expect(
        provider.getStudyQueue(dueOnly: true).single.lesson.id,
        movedUnit.id,
      );
    });

    test('new cards finish an already-started lesson first', () async {
      final provider = await newProvider(maxNewCards: 1);
      final notStarted = lessonWith('Not started', [newVocab('새')]);
      final started = lessonWith('Started', [
        VocabItem(
          targetWord: '진행',
          translation: 'in progress',
          pos: 'nouns',
          cardTargetToNative: SrsCard(
            direction: CardDirection.targetToNative,
            status: SrsStatus.review,
            dueDate: DateTime.now().add(const Duration(days: 1)),
            introducedAt: DateTime.now().subtract(const Duration(days: 2)),
          ),
        ),
        newVocab('계속'),
      ]);
      provider.lessons.addAll([notStarted, started]);

      expect(
        provider.getStudyQueue(dueOnly: true).single.lesson.id,
        started.id,
      );
    });

    test('new cards go on into the next lesson when the started one runs '
        'out', () async {
      final provider = await newProvider(maxNewCards: 3);
      final notStarted = lessonWith('Not started', [newVocab('앞')]);
      final started = lessonWith('Started', [
        VocabItem(
          targetWord: '진행',
          translation: 'in progress',
          pos: 'nouns',
          cardTargetToNative: SrsCard(
            direction: CardDirection.targetToNative,
            status: SrsStatus.review,
            dueDate: DateTime.now().add(const Duration(days: 1)),
            introducedAt: DateTime.now().subtract(const Duration(days: 2)),
          ),
          cardNativeToTarget: SrsCard(
            direction: CardDirection.nativeToTarget,
            status: SrsStatus.review,
            dueDate: DateTime.now().add(const Duration(days: 1)),
          ),
        ),
        newVocab('계속'),
      ]);
      final next = lessonWith('Next', [
        for (var i = 0; i < 5; i++) newVocab('다음$i'),
      ]);
      provider.lessons.addAll([notStarted, started, next]);

      final queue = provider.getStudyQueue(dueOnly: true);

      // The started lesson's last new card, then two of the next lesson's;
      // the lesson before them waits for its turn.
      expect(
        [for (final item in queue) item.lesson.id],
        [started.id, next.id, next.id],
      );
    });

    test('made in steps, the queue has the same cards', () async {
      final provider = await newProvider();
      provider.lessons.addAll([
        lessonWith('One', [
          for (var i = 0; i < 300; i++) dueVocab('복습$i'),
          newVocab('새'),
        ]),
        lessonWith('Two', [dueVocab('둘'), newVocab('넷')]),
      ]);
      Set<String> idsOf(List<StudyCardItem> queue) => {
        for (final item in queue) item.card.id,
      };

      // A step time of zero lets the event loop in at every step.
      var otherWorkRan = false;
      Timer.run(() => otherWorkRan = true);
      final inSteps = await provider.getStudyQueueInSteps(
        stepTime: Duration.zero,
      );

      expect(otherWorkRan, isTrue);
      final atOnce = provider.getStudyQueue(dueOnly: true);
      expect(inSteps, hasLength(atOnce.length));
      // 100 of the 301 reviews, picked at random, and both new cards.
      expect(inSteps.where((item) => item.card.isNewCard), hasLength(2));
      expect(
        idsOf(inSteps.where((item) => item.card.isNewCard).toList()),
        idsOf(atOnce.where((item) => item.card.isNewCard).toList()),
      );
    });

    test('a word in two lessons is queued once, under the first', () async {
      final provider = await newProvider();
      final sharedDue = dueVocab('공유');
      final sharedNew = newVocab('함께');
      final first = lessonWith('First', [sharedDue, sharedNew]);
      final second = lessonWith('Second', [sharedNew, sharedDue]);
      provider.lessons.addAll([first, second]);

      final queue = provider.getStudyQueue(dueOnly: true);

      expect(queue, hasLength(2));
      expect(queue.map((item) => item.card).toSet(), hasLength(2));
      expect(queue.every((item) => item.lesson.id == first.id), isTrue);
    });

    test('the review limit caps due cards without touching new ones', () async {
      final provider = await newProvider(maxReviews: 1);
      provider.lessons.add(
        lessonWith('Capped', [
          for (var i = 0; i < 4; i++) dueVocab('복습$i'),
          for (var i = 0; i < 2; i++) newVocab('새$i'),
        ]),
      );

      final queue = provider.getStudyQueue(dueOnly: true);

      expect(queue.where((item) => item.card.isDue), hasLength(1));
      expect(queue.where((item) => item.card.isNewCard), hasLength(2));
    });

    test('no limit starts every new card', () async {
      // No limit is saved as -1.
      final provider = await newProvider(maxNewCards: -1);
      provider.lessons.add(
        lessonWith('Unlimited', [for (var i = 0; i < 25; i++) newVocab('새$i')]),
      );

      expect(provider.maxNewCards24h, isNull);
      expect(provider.remainingNewCards24h, greaterThan(1000));
      expect(provider.getStudyQueue(dueOnly: true), hasLength(25));
    });

    test('a new-card limit of 0 starts none', () async {
      final provider = await newProvider(maxNewCards: 0);
      provider.lessons.add(
        lessonWith('None', [for (var i = 0; i < 3; i++) newVocab('새$i')]),
      );

      expect(provider.maxNewCards24h, 0);
      expect(provider.remainingNewCards24h, 0);
      expect(provider.getStudyQueue(dueOnly: true), isEmpty);
    });

    test('a review limit of 0 leaves only short repeats', () async {
      final provider = await newProvider(maxReviews: 0);
      expect(provider.maxReviews24h, 0);
      expect(provider.remainingReviews24h, 0);
    });

    test(
      'a first review uses the new-card quota, not the review quota',
      () async {
        final provider = await newProvider(maxReviews: 5, maxNewCards: 2);
        provider.lessons.add(
          lessonWith('Quota', [
            for (var i = 0; i < 4; i++) newVocab('새$i'),
            dueVocab('복습'),
          ]),
        );

        final queue = provider.getStudyQueue(dueOnly: true);
        final firstNew = queue.firstWhere((item) => item.card.isNewCard);
        await provider.recordCardReview(firstNew.card, SrsRating.good);

        expect(provider.reviewsInLast24Hours, 1);
        expect(provider.newCardsIntroducedLast24h, 1);
        expect(provider.reviewsOfSeenCardsInLast24Hours, 0);
        expect(provider.remainingReviews24h, 5);
        expect(provider.remainingNewCards24h, 1);
      },
    );

    test('reviewing a due card does not use the new-card quota', () async {
      final provider = await newProvider(maxReviews: 5, maxNewCards: 2);
      provider.lessons.add(
        lessonWith('Quota', [dueVocab('복습'), newVocab('새')]),
      );

      final queue = provider.getStudyQueue(dueOnly: true);
      final due = queue.firstWhere((item) => item.card.isDue);
      await provider.recordCardReview(due.card, SrsRating.good);

      expect(provider.newCardsIntroducedLast24h, 0);
      expect(provider.remainingNewCards24h, 2);
      expect(provider.remainingReviews24h, 4);
    });

    test(
      'once the new-card limit is used up no new cards are queued',
      () async {
        final provider = await newProvider(maxNewCards: 1);
        provider.lessons.add(
          lessonWith('Limit', [newVocab('새1'), newVocab('새2'), dueVocab('복습')]),
        );

        final queue = provider.getStudyQueue(dueOnly: true);
        expect(queue.where((item) => item.card.isNewCard), hasLength(1));
        await provider.recordCardReview(
          queue.firstWhere((item) => item.card.isNewCard).card,
          SrsRating.good,
        );

        final after = provider.getStudyQueue(dueOnly: true);
        expect(provider.remainingNewCards24h, 0);
        expect(after.where((item) => item.card.isNewCard), isEmpty);
        expect(after.where((item) => item.card.isDue), hasLength(1));
      },
    );

    test('the new-card limit refills 16 hours after a card started', () async {
      final provider = await newProvider(maxNewCards: 3);
      final recent = dueVocab('최근');
      final old = dueVocab('예전');
      recent.cardTargetToNative.introducedAt = DateTime.now().subtract(
        const Duration(hours: 15),
      );
      old.cardTargetToNative.introducedAt = DateTime.now().subtract(
        const Duration(hours: 17),
      );
      provider.lessons.add(lessonWith('Refill', [recent, old]));

      expect(provider.newCardsIntroducedLast24h, 2);
      expect(provider.remainingNewCards24h, 2);
    });

    test('a full batch 16 hours after the last one is allowed', () async {
      final provider = await newProvider(maxNewCards: 2);
      final started = [dueVocab('하나'), dueVocab('둘')];
      for (final vocab in started) {
        vocab.cardTargetToNative.introducedAt = DateTime.now().subtract(
          const Duration(hours: 16, minutes: 1),
        );
      }
      provider.lessons.add(
        lessonWith('Early', [...started, newVocab('셋'), newVocab('넷')]),
      );

      expect(provider.remainingNewCards24h, 2);
      expect(
        provider
            .getStudyQueue(dueOnly: true)
            .where((item) => item.card.isNewCard),
        hasLength(2),
      );
    });

    test('undoing a first review gives the new-card slot back', () async {
      final provider = await newProvider(maxNewCards: 1);
      provider.lessons.add(lessonWith('Undo', [newVocab('새')]));

      final item = provider.getStudyQueue(dueOnly: true).single;
      final record = ReviewHistoryRecord.capture(
        queueIndex: 0,
        card: item.card,
        rating: SrsRating.good,
      );
      await provider.recordCardReview(item.card, SrsRating.good);
      expect(provider.remainingNewCards24h, 0);
      expect(provider.getStudyQueue(dueOnly: true), isEmpty);

      record.restore();

      expect(provider.newCardsIntroducedLast24h, 0);
      expect(provider.remainingNewCards24h, 1);
      expect(provider.getStudyQueue(dueOnly: true), hasLength(1));
    });

    test('re-rating a first review counts the card once', () async {
      final provider = await newProvider(maxNewCards: 2);
      provider.lessons.add(lessonWith('Rerate', [newVocab('새')]));

      final item = provider.getStudyQueue(dueOnly: true).single;
      final record = ReviewHistoryRecord.capture(
        queueIndex: 0,
        card: item.card,
        rating: SrsRating.again,
      );
      await provider.recordCardReview(item.card, SrsRating.again);

      record.restore();
      SrsService.processReview(item.card, SrsRating.good);

      expect(provider.newCardsIntroducedLast24h, 1);
      expect(provider.remainingNewCards24h, 1);
    });

    test('the all-cards queue ignores both daily limits', () async {
      final provider = await newProvider(maxReviews: 1, maxNewCards: 1);
      provider.lessons.add(
        lessonWith('Cram', [
          for (var i = 0; i < 3; i++) newVocab('새$i'),
          for (var i = 0; i < 3; i++) dueVocab('복습$i'),
        ]),
      );

      expect(provider.getStudyQueue(dueOnly: false), hasLength(6));
    });

    test('recent mistakes ignore both daily limits', () async {
      final provider = await newProvider(maxReviews: 1, maxNewCards: 1);
      final now = DateTime.now();
      provider.lessons.add(
        lessonWith('Mistakes', [
          for (var i = 0; i < 3; i++)
            VocabItem(
              targetWord: '실수$i',
              translation: 'mistake $i',
              pos: 'nouns',
              cardTargetToNative: SrsCard(
                direction: CardDirection.targetToNative,
                status: SrsStatus.learning,
                dueDate: now.add(const Duration(hours: 1)),
                lastMistakeDate: now,
                lastRating: SrsRating.again,
              ),
            ),
        ]),
      );

      expect(provider.getStudyQueue(mistakesOnly: true), hasLength(3));
    });

    test('studying one lesson uses the same global new-card quota', () async {
      final provider = await newProvider(maxNewCards: 3);
      final first = lessonWith('First', [
        for (var i = 0; i < 2; i++) newVocab('하나$i'),
      ]);
      final second = lessonWith('Second', [
        for (var i = 0; i < 5; i++) newVocab('둘$i'),
      ]);
      provider.lessons.addAll([first, second]);

      final queue = provider.getStudyQueue(lessonId: second.id, dueOnly: true);
      expect(queue, hasLength(3));

      await provider.recordCardReview(queue.first.card, SrsRating.good);
      await provider.recordCardReview(queue[1].card, SrsRating.good);

      // Two slots are used up; one remains for any lesson.
      expect(provider.remainingNewCards24h, 1);
      expect(
        provider.getStudyQueue(lessonId: first.id, dueOnly: true),
        hasLength(1),
      );
    });
  });

  group('Labels', () {
    test('card chips say Hidden, New, Due, or the interval', () {
      final hidden = SrsCard(
        direction: CardDirection.targetToNative,
        isEnabled: false,
      );
      final fresh = SrsCard(direction: CardDirection.targetToNative);
      final due = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        dueDate: DateTime.now().subtract(const Duration(days: 1)),
      );
      final scheduled = SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        interval: 6,
        dueDate: DateTime.now().add(const Duration(days: 6)),
      );

      expect(cardStatusLabel(hidden), 'Hidden');
      expect(cardStatusLabel(fresh), 'New');
      expect(cardStatusLabel(due), 'Due');
      expect(cardStatusLabel(scheduled), '6d');
    });

    test('the lesson Study button counts the cards the session will hold', () {
      String label(int due, int fresh, int remaining) => lessonStudyLabel(
        due: due,
        newCards: fresh,
        remainingNewCards: remaining,
      );

      expect(label(3, 20, 10), 'Study (13)');
      expect(label(3, 4, 10), 'Study (7)');
      expect(label(3, 20, 0), 'Study (3)');
      expect(label(0, 5, 0), 'Study');
      expect(label(0, 0, 10), 'Study');
    });

    test('a lesson row says how many words it has', () {
      expect(lessonWordsLabel(12), '12 words');
      expect(lessonWordsLabel(1), '1 word');
      expect(lessonWordsLabel(0), '0 words');
    });
  });
}
