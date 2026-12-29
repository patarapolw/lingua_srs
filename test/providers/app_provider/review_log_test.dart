import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/review_log_entry.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/study/review_log.dart';
import 'package:lingua_srs/services/study/srs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

void main() {
  setUpUnitTestStorage();

  late AppProvider provider;
  late VocabItem word;

  setUp(() async {
    ReviewLog.enabled = true;
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
    });
    provider = AppProvider();
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    word = VocabItem(
      id: 'v-apple',
      targetWord: '사과',
      translation: 'apple',
      pos: 'nouns',
    );
    provider.lessons
      ..clear()
      ..add(Lesson(targetLanguage: 'ko', title: 'Words', vocabularies: [word]));
  });

  tearDown(() {
    provider.dispose();
    ReviewLog.enabled = true;
  });

  const context = ReviewLogContext(
    session: ReviewSessionKind.review,
    wordId: 'v-apple',
    thinkMs: 2400,
    answerMs: 900,
    help: ReviewHelp(hint: 5, notes: 3, examples: 2),
  );

  /// A card reviewed Good twice, last 8 days ago: it was scheduled for 6.
  SrsCard reviewedCard() {
    final card = word.cardTargetToNative;
    SrsService.processReview(card, SrsRating.good);
    SrsService.processReview(card, SrsRating.good);
    card.lastReviewed = DateTime.now().subtract(const Duration(days: 8));
    return card;
  }

  test('a rating adds an entry with the scheduled and elapsed days', () async {
    final card = reviewedCard();
    final at = DateTime.now();

    await provider.recordCardReview(card, SrsRating.good, at: at, log: context);

    final entry = provider.reviewLog.single;
    expect(entry.at, at);
    expect(entry.cardId, card.id);
    expect(entry.wordId, 'v-apple');
    expect(entry.direction, CardDirection.targetToNative);
    expect(entry.language, 'ko');
    expect(entry.rating, SrsRating.good);
    expect(entry.session, ReviewSessionKind.review);
    expect(entry.before!.interval, 6);
    expect(entry.elapsedDays, closeTo(8, 0.01));
    expect(entry.before!.ease, 2.5);
    expect(entry.after.interval, 15);
    expect(entry.after.repetitions, 3);
    expect((entry.thinkMs, entry.answerMs), (2400, 900));
    // The first of the two reviews was the new card's, which doesn't count.
    expect(entry.before!.againHistory, '0');
    expect(entry.after.againHistory, '00');
    expect(entry.help!.hint, 5);
  });

  test('a first review has no elapsed days', () async {
    await provider.recordCardReview(
      word.cardNativeToTarget,
      SrsRating.again,
      log: context,
    );

    final entry = provider.reviewLog.single;
    expect(entry.lastReviewed, isNull);
    expect(entry.elapsedDays, isNull);
    expect(entry.before!.status, SrsStatus.isNew);
    expect(entry.after.status, SrsStatus.learning);
    expect(entry.after.lapses, 0); // a new card's Again is no lapse (#424)
    expect(entry.toJson().containsKey('elapsedDays'), isFalse);
  });

  test('undo removes the entry', () async {
    final card = reviewedCard();
    final at = DateTime.now();
    await provider.recordCardReview(
      card,
      SrsRating.again,
      at: at,
      log: context,
    );

    await provider.undoCardReview(at, SrsRating.again, language: 'ko');

    expect(provider.reviewLog, isEmpty);
    expect(await StorageService.loadReviewLog(), isEmpty);
  });

  test('each rating adds a line to the saved log; undo takes back only its '
      'own', () async {
    final first = DateTime.now();
    final second = first.add(const Duration(seconds: 5));
    await provider.recordCardReview(
      word.cardTargetToNative,
      SrsRating.good,
      at: first,
      log: context,
    );
    final one = await StorageService.reviewLogJsonl();
    expect(const LineSplitter().convert(one), hasLength(1));

    await provider.recordCardReview(
      word.cardNativeToTarget,
      SrsRating.again,
      at: second,
      log: context,
    );
    final two = await StorageService.reviewLogJsonl();
    expect(two, startsWith(one));
    expect(const LineSplitter().convert(two), hasLength(2));

    await provider.undoCardReview(second, SrsRating.again, language: 'ko');

    expect(await StorageService.reviewLogJsonl(), one);
    expect(
      (await StorageService.loadReviewLog()).single.toJson(),
      provider.reviewLog.single.toJson(),
    );
  });

  test('re-rating updates the entry to the new rating and schedule', () async {
    final card = reviewedCard();
    final before = card.toJson();
    final at = DateTime.now();
    await provider.recordCardReview(
      card,
      SrsRating.again,
      at: at,
      log: context,
    );
    // The study screen puts the card back and rates it again, as
    // reRateRecord does, before recounting.
    final rerated = SrsCard.fromJson(before);
    SrsService.processReview(rerated, SrsRating.good);

    await provider.recountCardReview(
      at,
      SrsRating.again,
      SrsRating.good,
      language: 'ko',
      card: rerated,
    );

    final entry = provider.reviewLog.single;
    expect(entry.rating, SrsRating.good);
    expect(entry.after.interval, 15);
    expect(entry.after.lapses, 0);
    expect(entry.after.againHistory, '00');
    expect(entry.help!.hint, 5);
    expect(entry.before!.interval, 6);
  });

  group('a repeat in the session (#339)', () {
    const repeatContext = ReviewLogContext(
      session: ReviewSessionKind.review,
      wordId: 'v-apple',
      thinkMs: 1500,
      answerMs: 600,
      help: ReviewHelp(hint: 6, notes: 3, examples: 2),
    );

    test('adds one entry marked as not scheduled, and changes nothing '
        'else', () async {
      final card = reviewedCard();
      final first = DateTime.now();
      await provider.recordCardReview(
        card,
        SrsRating.again,
        at: first,
        log: context,
      );
      final cardAfterFirst = card.toJson();
      final reviewCounts = Map.of(provider.dailyReviewCounts);
      final ratingCounts = provider.dailyRatingCounts.map(
        (day, counts) => MapEntry(day, Map.of(counts)),
      );
      final reviewsLeft = provider.remainingReviews24hOf('ko');
      final repeatAt = first.add(const Duration(minutes: 4));

      await provider.recordRepeatReview(
        card,
        SrsRating.good,
        at: repeatAt,
        log: repeatContext,
      );

      expect(provider.reviewLog, hasLength(2));
      final repeat = provider.reviewLog.last;
      expect(repeat.scheduled, isFalse);
      expect(provider.reviewLog.first.scheduled, isTrue);
      expect(repeat.at, repeatAt);
      expect(repeat.cardId, card.id);
      expect(repeat.wordId, 'v-apple');
      expect(repeat.language, 'ko');
      expect(repeat.rating, SrsRating.good);
      expect(repeat.session, ReviewSessionKind.review);
      expect((repeat.thinkMs, repeat.answerMs), (1500, 600));
      expect(repeat.help!.hint, 6);
      expect(repeat.lastReviewed, first);
      expect(repeat.elapsedDays, closeTo(4 / Duration.minutesPerDay, 0.001));
      // Both states are the schedule the first rating gave.
      expect(repeat.before!.toJson(), provider.reviewLog.first.after.toJson());
      expect(repeat.after.toJson(), repeat.before!.toJson());
      expect(repeat.toJson()['scheduled'], false);

      expect(card.toJson(), cardAfterFirst); // againHistory included
      expect(provider.dailyReviewCounts, reviewCounts);
      expect(provider.dailyRatingCounts, ratingCounts);
      expect(provider.remainingReviews24hOf('ko'), reviewsLeft);
      expect(
        (await StorageService.loadReviewLog()).map((e) => e.toJson()),
        provider.reviewLog.map((e) => e.toJson()),
      );
    });

    test('a second repeat counts its days from the first', () async {
      final card = reviewedCard();
      final first = DateTime.now();
      await provider.recordCardReview(
        card,
        SrsRating.again,
        at: first,
        log: context,
      );
      final repeat1 = first.add(const Duration(minutes: 3));
      await provider.recordRepeatReview(
        card,
        SrsRating.again,
        at: repeat1,
        log: repeatContext,
      );
      await provider.recordRepeatReview(
        card,
        SrsRating.good,
        at: repeat1.add(const Duration(minutes: 2)),
        log: repeatContext,
      );

      expect(provider.reviewLog.last.lastReviewed, repeat1);
    });

    test('undo removes only the repeat, and re-rating replaces its '
        'rating', () async {
      final card = reviewedCard();
      final first = DateTime.now();
      await provider.recordCardReview(
        card,
        SrsRating.again,
        at: first,
        log: context,
      );
      final repeatAt = first.add(const Duration(minutes: 4));
      await provider.recordRepeatReview(
        card,
        SrsRating.again,
        at: repeatAt,
        log: repeatContext,
      );

      await provider.rerateRepeatReview(repeatAt, SrsRating.good);
      expect(provider.reviewLog, hasLength(2));
      expect(provider.reviewLog.last.rating, SrsRating.good);
      expect(provider.reviewLog.last.scheduled, isFalse);
      expect(
        (await StorageService.loadReviewLog()).last.rating,
        SrsRating.good,
      );

      await provider.undoRepeatReview(repeatAt);
      expect(provider.reviewLog.single.at, first);
      expect((await StorageService.loadReviewLog()).single.at, first);
    });

    test('nothing is recorded when the log is off', () async {
      final card = reviewedCard();
      ReviewLog.enabled = false;
      await provider.recordRepeatReview(
        card,
        SrsRating.good,
        log: repeatContext,
      );
      expect(provider.reviewLog, isEmpty);
    });
  });

  test('a review without a log context, as in tests and practice, adds '
      'nothing', () async {
    await provider.recordCardReview(reviewedCard(), SrsRating.good);
    expect(provider.reviewLog, isEmpty);
  });

  test('nothing is recorded when the log is off, as in release '
      'builds', () async {
    ReviewLog.enabled = false;
    await provider.recordCardReview(
      reviewedCard(),
      SrsRating.good,
      log: context,
    );
    expect(provider.reviewLog, isEmpty);
    expect(await StorageService.loadReviewLog(), isEmpty);
  });

  test('the log survives a restart and is not synced', () async {
    await provider.recordCardReview(
      reviewedCard(),
      SrsRating.good,
      log: context,
    );
    final saved = provider.reviewLog.single.toJson();

    final restarted = AppProvider();
    addTearDown(restarted.dispose);
    while (restarted.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(restarted.reviewLog.single.toJson(), saved);

    final records = provider.syncSnapshot('device-a');
    expect(
      records.values.map((value) => '$value'),
      everyElement(isNot(contains('thinkMs'))),
    );
  });
}
