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

  group('Directions from Edit card', () {
    testWidgets('Copy as new word waits for the answer, like Edit', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(tester, provider, 'L', 'nouns', '단어', 'word');
      await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      final entry = tester.widget<PopupMenuItem<String>>(
        find.widgetWithText(PopupMenuItem<String>, 'Copy as new word'),
      );
      expect(entry.enabled, isFalse);
    });

    testWidgets('suspending the other direction takes it out of the session', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);
      // The direction chip on the card says which one is on screen.
      final onScreenToNative = find
          .textContaining('KO ➔ EN')
          .evaluate()
          .isNotEmpty;
      final other = onScreenToNative
          ? word.cardNativeToTarget
          : word.cardTargetToNative;

      await tester.tap(find.byTooltip('Edit card'));
      await tester.pumpAndSettle();
      final checkbox = find.byKey(ValueKey('suspend-${other.direction.name}'));
      await tester.ensureVisible(checkbox);
      await tester.pumpAndSettle();
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(other.isSuspended, isFalse, reason: 'applied on Save');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleSave(tester);

      expect(other.isSuspended, isTrue);
      expect(other.isEnabled, isTrue);
      expect(other.suspendedAt, isNotNull);
      expect(find.textContaining('(1/1)'), findsOneWidget);
    });

    testWidgets('a direction turned off leaves the session too', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);
      final onScreenToNative = find
          .textContaining('KO ➔ EN')
          .evaluate()
          .isNotEmpty;
      final other = onScreenToNative
          ? word.cardNativeToTarget
          : word.cardTargetToNative;

      await tester.tap(find.byTooltip('Edit card'));
      await tester.pumpAndSettle();
      final switches = find.byType(SwitchListTile);
      final toggle = onScreenToNative ? switches.last : switches.first;
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('suspend-${other.direction.name}')),
        findsNothing,
        reason: 'a hidden direction has no Suspended box',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleSave(tester);

      expect(other.isEnabled, isFalse);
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
