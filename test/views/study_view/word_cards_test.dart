import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/views/vocab/split_update_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  /// A lesson with one noun whose two directions are both studied, both new.
  Future<(AppProvider, Lesson)> openBothDirections(WidgetTester tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(
      tester,
      provider,
      'L',
      'nouns',
      '単語',
      'word',
      reading: 'たんご',
    );
    only(lesson).cardNativeToTarget.isEnabled = true;
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await tester.pumpAndSettle();
    expect(find.textContaining('(1/2)'), findsOneWidget);
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    return (provider, lesson);
  }

  /// The edit dialog's switch of [direction]'s card. Reading cards' switches
  /// follow the two cards every word has (#470).
  Finder switchOf(CardDirection direction) =>
      find.byKey(ValueKey('card-switch-${direction.name}'));

  /// Lets the save started by the last change finish.
  Future<void> settleSave(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  group('Directions from Edit card', () {
    testWidgets('a direction turned off leaves the session', (tester) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);
      final onScreenToNative = find
          .textContaining('JA ➔ EN')
          .evaluate()
          .isNotEmpty;
      final other = onScreenToNative
          ? word.cardNativeToTarget
          : word.cardTargetToNative;

      await tester.tap(find.byTooltip('Edit card'));
      await tester.pumpAndSettle();
      final toggle = onScreenToNative
          ? switchOf(CardDirection.nativeToTarget)
          : switchOf(CardDirection.targetToNative);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleSave(tester);

      expect(other.isEnabled, isFalse);
      expect(find.textContaining('(1/1)'), findsOneWidget);
    });
  });

  group('Turning the card on screen off in Edit card', () {
    testWidgets('moves on to the next card, and going back offers Undo', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);
      final onScreenToNative = find
          .textContaining('JA ➔ EN')
          .evaluate()
          .isNotEmpty;
      final onScreen = onScreenToNative
          ? word.cardTargetToNative
          : word.cardNativeToTarget;

      await tester.tap(find.byTooltip('Edit card'));
      await tester.pumpAndSettle();
      final toggle = onScreenToNative
          ? switchOf(CardDirection.targetToNative)
          : switchOf(CardDirection.nativeToTarget);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleSave(tester);

      expect(onScreen.isEnabled, isFalse);
      // The other direction is up, unrevealed, and the turned-off card has
      // left the count (#390).
      expect(find.textContaining('(1/1)'), findsOneWidget);
      expect(find.textContaining('Show Answer'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      // Let the snackbar close; it covers the button.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.textContaining('(1/1)'), findsOneWidget);
      expect(find.text('Turned off'), findsOneWidget);
      expect(find.textContaining('Good'), findsNothing);

      await tester.tap(find.text('Undo'));
      await settleSave(tester);
      expect(onScreen.isEnabled, isTrue);
      expect(find.text('Turned off'), findsNothing);
      expect(find.textContaining('(1/2)'), findsOneWidget);
      expect(find.textContaining('Show Answer'), findsOneWidget);
    });
  });

  group('Turning a turned-off card back on in Edit card', () {
    testWidgets('counts it in the session again', (tester) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);
      final onScreenToNative = find
          .textContaining('JA ➔ EN')
          .evaluate()
          .isNotEmpty;
      final onScreen = onScreenToNative
          ? word.cardTargetToNative
          : word.cardNativeToTarget;

      Future<void> toggleOnScreenDirection() async {
        await tester.tap(find.byTooltip('Edit card'));
        await tester.pumpAndSettle();
        final toggle = onScreenToNative
            ? switchOf(CardDirection.targetToNative)
            : switchOf(CardDirection.nativeToTarget);
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await settleSave(tester);
      }

      await toggleOnScreenDirection();
      expect(onScreen.isEnabled, isFalse);
      expect(find.textContaining('(1/1)'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Turned off'), findsOneWidget);

      await toggleOnScreenDirection();
      expect(onScreen.isEnabled, isTrue);
      expect(find.textContaining('(1/2)'), findsOneWidget);
    });
  });

  group('Copy as new word', () {
    testWidgets('opens every field filled in, and needs a change to save', (
      tester,
    ) async {
      final (_, lesson) = await openBothDirections(tester);
      final word = only(lesson);

      await tester.tap(find.byTooltip('Edit card'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More word actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy as new word'));
      await tester.pumpAndSettle();
      expect(find.text('Copy of 単語'), findsOneWidget);
      // The copy opens over the word's own editor.
      Finder inCopy(Type type, String text) => find.descendant(
        of: find.byType(VocabEditDialog).last,
        matching: find.widgetWithText(type, text),
      );
      expect(inCopy(TextField, 'Japanese *'), findsOneWidget);
      expect(
        inCopy(TextField, 'たんご'),
        findsOneWidget,
        reason: 'the reading is filled in',
      );
      expect(
        inCopy(TextField, 'word'),
        findsOneWidget,
        reason: 'the meaning is filled in',
      );

      await tester.tap(inCopy(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Change the word or its meaning'), findsOne);
      expect(lesson.vocabularies, hasLength(1));

      await tester.enterText(inCopy(TextField, 'word'), 'vocabulary item');
      await tester.tap(inCopy(FilledButton, 'Save'));
      await settleSave(tester);
      // The offer to update the word copied from (#478), skipped.
      await tester.tap(
        find.descendant(
          of: find.byType(SplitUpdateDialog),
          matching: find.widgetWithText(TextButton, 'Skip'),
        ),
      );
      await tester.pumpAndSettle();

      // Back in the editor of the word copied.
      expect(find.byType(VocabEditDialog), findsOneWidget);
      expect(find.text('Copy of 単語'), findsNothing);
      expect(lesson.vocabularies, hasLength(2));
      final copy = lesson.vocabularies.last;
      expect(copy.targetWord, '単語');
      expect(copy.translation, 'vocabulary item');
      expect(copy.id, isNot(word.id));
      expect(copy.cardTargetToNative.status, SrsStatus.isNew);
      expect(copy.cardNativeToTarget.isEnabled, isTrue);
      expect(word.translation, 'word', reason: 'the original is unchanged');
      expect(find.textContaining('as a new word'), findsOneWidget);
    });
  });
}
