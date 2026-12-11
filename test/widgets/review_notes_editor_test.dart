import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/widgets/review_notes_editor.dart';

Future<void> pumpEditor(
  WidgetTester tester,
  SrsCard card,
  ValueChanged<String> onSave,
) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => ReviewNotesEditor(
              card: card,
              onSave: (text) {
                card.backNotes = text;
                onSave(text);
                setState(() {});
              },
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('ReviewNotesEditor', () {
    testWidgets('an empty note only offers a small add button', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative);
      await pumpEditor(tester, card, (_) {});

      expect(find.text('Add review note'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Review notes'), findsNothing);
    });

    testWidgets('names the direction in its lesson languages (#309)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReviewNotesEditor(
              card: SrsCard(direction: CardDirection.nativeToTarget),
              lesson: Lesson(
                title: 'L',
                targetLanguage: 'zh-TW',
                meaningLanguage: 'en',
              ),
              onSave: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('Add review note'));
      await tester.pumpAndSettle();

      expect(find.text('Review notes · EN ➔ ZH-TW'), findsOneWidget);
    });

    testWidgets('adds a note for this card only, with Markdown', (
      tester,
    ) async {
      final card = SrsCard(direction: CardDirection.nativeToTarget);
      final other = SrsCard(direction: CardDirection.targetToNative);
      String? saved;
      await pumpEditor(tester, card, (text) => saved = text);

      await tester.tap(find.text('Add review note'));
      await tester.pumpAndSettle();
      expect(find.text('Review notes · Meaning'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  Use **polite** form  ');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(saved, 'Use **polite** form');
      expect(card.backNotes, 'Use **polite** form');
      expect(other.backNotes, isEmpty);
      expect(find.byTooltip('Edit review note'), findsOneWidget);
      expect(find.text('Review notes · Meaning'), findsOneWidget);
    });

    testWidgets('preview toggle renders without changing the note', (
      tester,
    ) async {
      final card = SrsCard(direction: CardDirection.targetToNative)
        ..backNotes = 'old';
      await pumpEditor(tester, card, (_) {});

      await tester.tap(find.byTooltip('Edit review note'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'old',
      );

      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Edit'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(card.backNotes, 'old');
    });

    testWidgets('the note and its Preview are selectable', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative)
        ..backNotes = 'Saved note';
      await pumpEditor(tester, card, (_) {});

      await tester.longPress(find.text('Saved note'));
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Edit review note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Previewed note');
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Previewed note'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Copy'), findsOneWidget);
    });

    testWidgets('cancel keeps the existing note', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative)
        ..backNotes = 'keep me';
      var saves = 0;
      await pumpEditor(tester, card, (_) => saves++);

      await tester.tap(find.byTooltip('Edit review note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'changed');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(card.backNotes, 'keep me');
      expect(saves, 0);
    });

    testWidgets('clearing the text removes the note', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative)
        ..backNotes = 'remove me';
      await pumpEditor(tester, card, (_) {});

      await tester.tap(find.byTooltip('Edit review note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(card.backNotes, isEmpty);
      expect(find.text('Add review note'), findsOneWidget);
    });

    testWidgets('typing in the note blocks study shortcuts', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative);
      await pumpEditor(tester, card, (_) {});
      expect(isEditingText(), isFalse);

      await tester.tap(find.text('Add review note'));
      await tester.pumpAndSettle();
      expect(isEditingText(), isTrue);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(isEditingText(), isFalse);
    });
  });

  group('leaving with an unsaved note (#280)', () {
    /// The editor on a page of its own, above a home page.
    Future<void> openOnPage(WidgetTester tester, SrsCard card) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(),
                      body: StatefulBuilder(
                        builder: (context, setState) => ReviewNotesEditor(
                          card: card,
                          onSave: (text) =>
                              setState(() => card.backNotes = text),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('back while editing an unchanged note leaves', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative)
        ..backNotes = 'saved';
      await openOnPage(tester, card);
      await tester.tap(find.byTooltip('Edit review note'));
      await tester.pumpAndSettle();

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(ReviewNotesEditor), findsNothing);
    });

    testWidgets('back with a changed note asks; Keep editing keeps it', (
      tester,
    ) async {
      final card = SrsCard(direction: CardDirection.targetToNative);
      await openOnPage(tester, card);
      await tester.tap(find.text('Add review note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'typed');
      await tester.pump();

      await pressBack(tester);
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'typed'), findsOneWidget);
    });

    testWidgets('Discard closes the editor without saving and leaves', (
      tester,
    ) async {
      final card = SrsCard(direction: CardDirection.targetToNative);
      await openOnPage(tester, card);
      await tester.tap(find.text('Add review note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'typed');
      await tester.pump();

      await pressBack(tester);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(ReviewNotesEditor), findsNothing);
      expect(find.text('Open'), findsOneWidget);
      expect(card.backNotes, isEmpty);
    });

    testWidgets('a saved note leaves without asking', (tester) async {
      final card = SrsCard(direction: CardDirection.targetToNative);
      await openOnPage(tester, card);
      await tester.tap(find.text('Add review note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'typed');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(ReviewNotesEditor), findsNothing);
      expect(card.backNotes, 'typed');
    });
  });
}
