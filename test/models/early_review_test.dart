import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/secret_storage_mock.dart';

/// Cards a review takes shortly before they are due (#666).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  final storageDirectory = Directory.systemTemp.createTempSync(
    'lingua_srs_early_review_test_',
  );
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

  /// A card due in [left], scheduled [wait] after its last review.
  SrsCard cardDueIn(Duration left, {Duration wait = const Duration(days: 6)}) {
    final due = DateTime.now().add(left);
    return SrsCard(
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      interval: wait.inDays,
      repetitions: 3,
      lastReviewed: due.subtract(wait),
      dueDate: due,
    );
  }

  group('SrsCard.canReviewEarly', () {
    final now = DateTime(2026, 1, 10, 12);
    bool early(Duration wait, Duration left) => SrsCard(
      direction: CardDirection.targetToNative,
      status: SrsStatus.review,
      lastReviewed: now.add(left).subtract(wait),
      dueDate: now.add(left),
    ).canReviewEarly(now);

    for (final (name, wait, lead) in const [
      ('Again', Duration(hours: 1), Duration(minutes: 10)),
      ('Hard', Duration(hours: 12), Duration(hours: 1)),
      ('1 day', Duration(days: 1), Duration(hours: 1)),
      ('30 days', Duration(days: 30), Duration(hours: 1)),
    ]) {
      test('$name: from ${lead.inMinutes} minutes before it is due', () {
        expect(early(wait, lead), isTrue);
        expect(early(wait, lead + const Duration(minutes: 1)), isFalse);
      });
    }

    test('a due card is not early', () {
      expect(early(const Duration(days: 6), Duration.zero), isFalse);
    });

    test('nor is a new, suspended or never reviewed card', () {
      final due = now.add(const Duration(minutes: 1));
      final reviewed = now.subtract(const Duration(days: 6));
      SrsCard card({
        SrsStatus status = SrsStatus.review,
        DateTime? lastReviewed,
      }) => SrsCard(
        direction: CardDirection.targetToNative,
        status: status,
        lastReviewed: lastReviewed,
        dueDate: due,
      );

      expect(card(lastReviewed: reviewed).canReviewEarly(now), isTrue);
      expect(
        card(
          status: SrsStatus.isNew,
          lastReviewed: reviewed,
        ).canReviewEarly(now),
        isFalse,
      );
      expect(card().canReviewEarly(now), isFalse);
      final suspended = card(lastReviewed: reviewed)..isSuspended = true;
      expect(suspended.canReviewEarly(now), isFalse);
    });
  });

  group('review queue', () {
    Future<AppProvider> newProvider({int maxReviews = 100}) async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
        'lingua_srs_max_reviews_24h': maxReviews,
      });
      final provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      provider.lessons.clear();
      return provider;
    }

    Lesson addCards(AppProvider provider, List<SrsCard> cards) {
      final lesson = Lesson(targetLanguage: 'ja', title: 'L');
      for (final (i, card) in cards.indexed) {
        lesson.vocabularies.add(
          VocabItem(
            targetWord: 'w$i',
            translation: 't$i',
            pos: 'nouns',
            cardTargetToNative: card,
          ),
        );
      }
      provider.lessons.add(lesson);
      return lesson;
    }

    List<String> queueIds(AppProvider provider) => [
      for (final item in provider.getStudyQueue()) item.card.id,
    ];

    const overdue = Duration(minutes: -5);
    const soon = Duration(minutes: 45);

    test('takes cards about to come due after the due ones', () async {
      final provider = await newProvider();
      final early = cardDueIn(soon);
      final due = cardDueIn(overdue);
      final later = cardDueIn(const Duration(minutes: 75));
      final lesson = addCards(provider, [early, due, later]);

      expect(queueIds(provider), [due.id, early.id]);
      expect(lesson.reviewCardsCount(remainingNewCards: 0), 2);
    });

    test('is empty while no card is due', () async {
      final provider = await newProvider();
      final lesson = addCards(provider, [cardDueIn(soon)]);

      expect(queueIds(provider), isEmpty);
      expect(lesson.reviewCardsCount(remainingNewCards: 10), 0);
    });

    test('takes cards about to come due along with new cards', () async {
      final provider = await newProvider();
      final early = cardDueIn(soon);
      final fresh = SrsCard(direction: CardDirection.targetToNative);
      final lesson = addCards(provider, [fresh, early]);

      expect(queueIds(provider), unorderedEquals([fresh.id, early.id]));
      expect(lesson.reviewCardsCount(remainingNewCards: 10), 1);
    });

    test('is empty when the new-card limit is used up', () async {
      final provider = await newProvider();
      await provider.setMaxNewCards24h(0);
      final lesson = addCards(provider, [
        SrsCard(direction: CardDirection.targetToNative),
        cardDueIn(soon),
      ]);

      expect(queueIds(provider), isEmpty);
      expect(lesson.reviewCardsCount(remainingNewCards: 0), 0);
    });

    test('stays empty after a review answered right', () async {
      final provider = await newProvider();
      final lesson = addCards(provider, [
        cardDueIn(overdue),
        for (var minutes = 1; minutes <= 30; minutes++)
          cardDueIn(Duration(minutes: minutes)),
      ]);

      final queue = provider.getStudyQueue();
      expect(queue, hasLength(31));
      for (final item in queue) {
        await provider.recordCardReview(item.card, SrsRating.good);
      }

      expect(queueIds(provider), isEmpty);
      final quietUntil = DateTime.now().add(SrsCard.maxEarlyReview);
      for (final vocab in lesson.vocabularies) {
        expect(vocab.cardTargetToNative.dueDate.isAfter(quietUntil), isTrue);
      }
    });

    test('gives due cards the review limit first', () async {
      final provider = await newProvider(maxReviews: 2);
      final due = [cardDueIn(overdue), cardDueIn(overdue)];
      addCards(provider, [cardDueIn(soon), ...due]);

      expect(queueIds(provider), unorderedEquals(due.map((card) => card.id)));
    });

    test(
      'takes no early cards when the limit holds back every due one',
      () async {
        final provider = await newProvider(maxReviews: 0);
        final retry = cardDueIn(
          const Duration(minutes: 5),
          wait: const Duration(hours: 1),
        );
        addCards(provider, [cardDueIn(overdue), retry]);

        expect(queueIds(provider), isEmpty);
      },
    );
  });
}
