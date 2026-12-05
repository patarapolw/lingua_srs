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

  testWidgets('with nothing left behind, it only confirms', (tester) async {
    LeftoverChoice? result;
    await open(tester, Leftovers.none, (choice) => result = choice);

    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Also remove:'), findsNothing);

    await tester.tap(find.text('Delete lesson'));
    await tester.pumpAndSettle();
    expect(result, (removeSentences: false, removeChats: false));
  });

  testWidgets('offers sentences and chats, unticked', (tester) async {
    LeftoverChoice? result;
    await open(tester, both, (choice) => result = choice);

    expect(find.text('2 sentences used only by this lesson'), findsOneWidget);
    expect(find.textContaining('2 KB.'), findsOneWidget);
    expect(find.text('1 AI chat on words in no other lesson'), findsOneWidget);
    expect(find.textContaining('300 B.'), findsOneWidget);
    for (final box in tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    )) {
      expect(box.value, isFalse);
    }

    await tester.tap(find.text('2 sentences used only by this lesson'));
    await tester.pump();
    await tester.tap(find.text('Delete lesson'));
    await tester.pumpAndSettle();
    expect(result, (removeSentences: true, removeChats: false));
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
