import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  /// A lesson with one noun whose two directions are both studied, both new.
  Future<(AppProvider, Lesson)> openBothDirections(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(tester, provider, 'L', 'nouns', '단어', 'word');
    only(lesson).cardNativeToTarget.isEnabled = true;
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await tester.pumpAndSettle();
    expect(find.textContaining('(1/2)'), findsOneWidget);
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    return (provider, lesson);
  }

  Future<void> chooseFromMenu(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, item));
    await tester.pumpAndSettle();
  }

  /// Lets the save started by the last change finish.
  Future<void> settleSave(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  group('Cards of this word', () {
    testWidgets('waits for the answer, like Edit', (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(tester, provider, 'L', 'nouns', '단어', 'word');
      await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      for (final item in ['Cards of this word', 'Copy as new word']) {
        final entry = tester.widget<PopupMenuItem<String>>(
          find.widgetWithText(PopupMenuItem<String>, item),
        );
        expect(entry.enabled, isFalse, reason: item);
      }
    });

    testWidgets('turning the other direction off takes it out of the session', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);

      await chooseFromMenu(tester, 'Cards of this word');
      expect(find.text('Cards of "단어"'), findsOneWidget);
      expect(find.textContaining('On screen'), findsOneWidget);

      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await settleSave(tester);

      final other = [
        word.cardTargetToNative,
        word.cardNativeToTarget,
      ].singleWhere((card) => !card.isEnabled);
      expect(other.isEnabled, isFalse);
      expect(other.isSuspended, isFalse);
      expect(find.textContaining('(1/1)'), findsOneWidget);
    });

    testWidgets('suspending the other direction keeps it shown, set aside', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);

      await chooseFromMenu(tester, 'Cards of this word');
      await tester.tap(find.text('Suspended'));
      await tester.pumpAndSettle();

      final other = [
        word.cardTargetToNative,
        word.cardNativeToTarget,
      ].singleWhere((card) => card.isSuspended);
      expect(other.isEnabled, isTrue);
      expect(other.suspendedAt, isNotNull);

      // Turned back on, it waits for the next session.
      await tester.tap(find.text('On'));
      await tester.pumpAndSettle();
      expect(other.isActive, isTrue);
      await tester.tap(find.text('Done'));
      await settleSave(tester);
      expect(find.textContaining('(1/1)'), findsOneWidget);
    });
  });

  group('Copy as new word', () {
    testWidgets('opens every field filled in, and needs a change to save', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);

      await chooseFromMenu(tester, 'Copy as new word');
      expect(find.text('Copy of 단어'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Korean *'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'word'),
        findsOneWidget,
        reason: 'the meaning is filled in',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Change the word or its meaning'), findsOne);
      expect(lesson.vocabularies, hasLength(1));

      await tester.enterText(
        find.widgetWithText(TextField, 'word'),
        'vocabulary item',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleSave(tester);

      expect(find.byType(VocabEditDialog), findsNothing);
      expect(lesson.vocabularies, hasLength(2));
      final copy = lesson.vocabularies.last;
      expect(copy.targetWord, '단어');
      expect(copy.translation, 'vocabulary item');
      expect(copy.id, isNot(word.id));
      expect(copy.cardTargetToNative.status, SrsStatus.isNew);
      expect(copy.cardNativeToTarget.isEnabled, isTrue);
      expect(word.translation, 'word', reason: 'the original is unchanged');
      expect(find.textContaining('as a new word'), findsOneWidget);
    });
  });
}
