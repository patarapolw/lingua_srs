import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/unsaved_changes_scope.dart';
import 'package:material_ui/material_ui.dart';

/// A page with a text field that is "saved" as [saved].
class _Editor extends StatefulWidget {
  final String saved;
  const _Editor({this.saved = ''});

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _controller = TextEditingController(text: widget.saved);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, child) => UnsavedChangesScope(
        hasChanges: value.text != widget.saved,
        child: child!,
      ),
      child: Scaffold(
        appBar: AppBar(title: const Text('Editor')),
        body: TextField(controller: _controller),
      ),
    );
  }
}

void main() {
  Future<void> openPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                ElevatedButton(
                  onPressed: () =>
                      Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => page)),
                  child: const Text('Open page'),
                ),
                ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(child: page),
                  ),
                  child: const Text('Open dialog'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> pressBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  group('UnsavedChangesScope on a page', () {
    Future<void> open(WidgetTester tester) async {
      await openPage(tester, const _Editor(saved: 'saved'));
      await tester.tap(find.text('Open page'));
      await tester.pumpAndSettle();
    }

    testWidgets('back with no changes leaves without asking', (tester) async {
      await open(tester);

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(_Editor), findsNothing);
    });

    testWidgets('back after an edit that is undone leaves without asking', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'edited');
      await tester.enterText(find.byType(TextField), 'saved');
      await tester.pump();

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(_Editor), findsNothing);
    });

    testWidgets('back with changes asks, and Keep editing keeps the text', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'edited');
      await tester.pump();

      await pressBack(tester);

      expect(find.text('Discard changes?'), findsOneWidget);
      expect(find.text('Keep editing'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Discard'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(_Editor), findsOneWidget);
      expect(find.widgetWithText(TextField, 'edited'), findsOneWidget);
    });

    testWidgets('the app bar back arrow asks too, and Discard leaves', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'edited');
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(_Editor), findsNothing);
      expect(find.text('Open page'), findsOneWidget);
    });

    testWidgets('a pop by the screen itself, as after Save, is not asked', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'edited');
      await tester.pump();

      Navigator.of(tester.element(find.byType(TextField))).pop();
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(_Editor), findsNothing);
    });

    testWidgets('hasChangesIn tells another guard of the route', (
      tester,
    ) async {
      await open(tester);
      final context = tester.element(find.byType(TextField));
      expect(UnsavedChangesScope.hasChangesIn(context), isFalse);

      await tester.enterText(find.byType(TextField), 'edited');
      await tester.pump();

      expect(UnsavedChangesScope.hasChangesIn(context), isTrue);
      // The page below is another route.
      expect(
        UnsavedChangesScope.hasChangesIn(
          tester.element(find.text('Open page', skipOffstage: false)),
        ),
        isFalse,
      );
    });
  });

  group('UnsavedChangesScope in a dialog', () {
    Future<void> open(WidgetTester tester) async {
      await openPage(tester, const _Editor());
      await tester.tap(find.text('Open dialog'));
      await tester.pumpAndSettle();
    }

    testWidgets('a tap outside with no changes closes it', (tester) async {
      await open(tester);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(_Editor), findsNothing);
    });

    testWidgets('a tap outside with changes asks instead of closing', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'typed');
      await tester.pump();

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(_Editor), findsOneWidget);
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'typed'), findsOneWidget);
    });

    testWidgets('Esc with changes asks, and Discard closes the dialog', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'typed');
      await tester.pump();

      // A focused text field keeps Esc to itself; out of it, Esc dismisses
      // the dialog.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(_Editor), findsNothing);
      expect(find.text('Open dialog'), findsOneWidget);
    });
  });
}
