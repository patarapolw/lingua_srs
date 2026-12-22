import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/leftover_data.dart';
import 'package:lingua_srs/widgets/lesson/delete_with_leftovers_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Leftovers leftovers,
    void Function(LeftoverChoice?) onResult,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => onResult(
              await showDeleteWithLeftoversDialog(
                context,
                title: 'Delete "Lesson 1"?',
                message: 'This cannot be undone.',
                confirmLabel: 'Delete lesson',
                owner: 'this lesson',
                leftovers: leftovers,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  const both = Leftovers(
    sentenceIds: {'a', 'b'},
    discussionIds: {'w:no-sentence'},
    sentenceBytes: 2400,
    discussionBytes: 300,
  );

  testWidgets('fits a narrow phone, with large text, without cutting text', (
    tester,
  ) async {
    // A 360 dp phone with the system font at 130%.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await open(tester, both, (_) {});

    // An overflow would have been reported as an exception.
    expect(tester.takeException(), isNull);
    final screen = Offset.zero & const Size(360, 640);
    for (final label in [
      '2 sentences used only by this lesson',
      '1 AI chat on words in no other lesson',
    ]) {
      final text = find.text(label);
      await tester.ensureVisible(text);
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      expect(screen.contains(tester.getTopLeft(text)), isTrue, reason: label);
      expect(
        tester.getBottomRight(text).dx,
        lessThanOrEqualTo(360),
        reason: label,
      );
    }
    for (final size in ['(2 KB)', '(300 B)']) {
      final text = find.textContaining(size);
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
    }
    await tester.ensureVisible(find.text('Delete lesson'));
    expect(tester.getBottomRight(find.text('Delete lesson')).dx, lessThan(360));
  });

  testWidgets('with nothing left behind, it only confirms', (tester) async {
    LeftoverChoice? result;
    await open(tester, Leftovers.none, (choice) => result = choice);

    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Also remove:'), findsNothing);

    await tester.tap(find.text('Delete lesson'));
    await tester.pumpAndSettle();
    expect(result, (removeSentences: false, removeChats: false));
  });

  testWidgets('offers sentences, ticked, and chats, unticked', (tester) async {
    LeftoverChoice? result;
    await open(tester, both, (choice) => result = choice);

    expect(find.text('2 sentences used only by this lesson'), findsOneWidget);
    expect(find.textContaining('(2 KB)'), findsOneWidget);
    expect(find.text('1 AI chat on words in no other lesson'), findsOneWidget);
    expect(find.textContaining('(300 B)'), findsOneWidget);
    expect(
      tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .map((box) => box.value),
      [true, false],
    );

    await tester.tap(find.text('Delete lesson'));
    await tester.pumpAndSettle();
    expect(result, (removeSentences: true, removeChats: false));
  });

  testWidgets('the sentences can be kept', (tester) async {
    LeftoverChoice? result;
    await open(tester, both, (choice) => result = choice);

    await tester.tap(find.text('2 sentences used only by this lesson'));
    await tester.pump();
    await tester.tap(find.text('Delete lesson'));
    await tester.pumpAndSettle();
    expect(result, (removeSentences: false, removeChats: false));
  });

  testWidgets('the line under a box says what will happen as it is ticked', (
    tester,
  ) async {
    await open(tester, both, (_) {});

    expect(
      find.text('They will be deleted from the Sentence Pool (2 KB).'),
      findsOneWidget,
    );
    expect(
      find.text(
        'It will stay, and come back with the words if you import them '
        'again (300 B).',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('2 sentences used only by this lesson'));
    await tester.tap(find.text('1 AI chat on words in no other lesson'));
    await tester.pump();

    expect(
      find.text('They will stay in the Sentence Pool (2 KB).'),
      findsOneWidget,
    );
    expect(find.text('It will be deleted (300 B).'), findsOneWidget);
  });

  testWidgets('only the kinds left behind get a box', (tester) async {
    await open(
      tester,
      const Leftovers(discussionIds: {'w:no-sentence'}, discussionBytes: 10),
      (_) {},
    );

    expect(find.byType(CheckboxListTile), findsOneWidget);
    expect(find.textContaining('sentence'), findsNothing);
  });

  testWidgets('Cancel returns null', (tester) async {
    LeftoverChoice? result = (removeSentences: true, removeChats: true);
    await open(tester, both, (choice) => result = choice);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
