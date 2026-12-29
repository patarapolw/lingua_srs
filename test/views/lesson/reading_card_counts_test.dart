import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/study/study_stats.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// The counts of a lesson, and of all of them, have the reading cards a
/// review has, and no others (#668).
void main() {
  setUpAppHarness();

  const yaml = '''
target: ja
meaning: en
title: Verbs
cards: reading
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
    - target: 飲む
      reading: のむ
      meaning: to drink
''';

  /// A lesson of two words with only their reading cards turned on: one new,
  /// one due.
  Future<(AppProvider, Lesson)> onlyReadingCards(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
    for (final vocab in lesson.vocabularies) {
      vocab.cardTargetToNative.isEnabled = false;
      vocab.cardNativeToTarget.isEnabled = false;
    }
    final now = DateTime.now();
    lesson.vocabularies.last.cardOf(CardDirection.wordToReading)!
      ..status = SrsStatus.review
      ..lastReviewed = now.subtract(const Duration(days: 3))
      ..dueDate = now.subtract(const Duration(hours: 1));
    return (provider, lesson);
  }

  testWidgets('the lesson list counts reading cards', (tester) async {
    final (provider, _) = await onlyReadingCards(tester);
    await pumpWith(tester, provider, const LessonListView());
    await tester.pumpAndSettle();

    expect(find.text('Study (2)'), findsOneWidget);
    expect(find.text('1 Due'), findsOneWidget);
    expect(find.text('1 New'), findsOneWidget);
    expect(provider.getStudyQueue(), hasLength(2));
  });

  testWidgets('a lesson with only reading cards on can be studied', (
    tester,
  ) async {
    final (provider, lesson) = await onlyReadingCards(tester);
    expect(lesson.activeCardsCount, 2);
    expect(provider.learnableNewCardCount(lesson.id), 1);
    await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));
    await tester.pumpAndSettle();

    final button = find.ancestor(
      of: find.text('Study (2)'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets('a reading card with nothing to ask is not counted', (
    tester,
  ) async {
    final (provider, lesson) = await onlyReadingCards(tester);
    // The cards stay on when a word loses its reading.
    for (final vocab in lesson.vocabularies) {
      vocab.reading = '';
    }
    expect(provider.getStudyQueue(), isEmpty);
    expect(lesson.activeCardsCount, 0);
    expect(newCardsLeft([lesson]), 0);
    expect(dueTimes([lesson]), isEmpty);

    await pumpWith(tester, provider, const LessonListView());
    await tester.pumpAndSettle();
    expect(find.textContaining('Study ('), findsNothing);
    expect(find.text('1 Due'), findsNothing);
    expect(find.text('1 New'), findsNothing);
  });
}
