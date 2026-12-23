import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/markdown/markdown_content.dart';
import 'package:lingua_srs/widgets/touch_scroll_over_text.dart';
import 'package:material_ui/material_ui.dart';

/// The platforms where selectable text takes drags in any direction, and
/// Android, where it never took vertical ones.
final platforms = TargetPlatformVariant({
  TargetPlatform.linux,
  TargetPlatform.macOS,
  TargetPlatform.windows,
  TargetPlatform.android,
});

final desktop = TargetPlatformVariant.desktop();

/// Long lines, so that a code block also scrolls sideways.
final lines = [for (var i = 0; i < 20; i++) 'notes: 寿司 $i ${'word ' * 20}']
    .join('\n');

final code = '```yaml\n$lines\n```';

const start = Offset(180, 300);

void main() {
  Future<ScrollController> pump(WidgetTester tester, Widget text) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: controller,
            children: [text, const SizedBox(height: 3000)],
          ),
        ),
      ),
    );
    return controller;
  }

  /// Moves by [step] a frame, as a quick flick does: each is more than the
  /// distance that starts a selection. Lets go only with [release].
  Future<TestGesture> flick(
    WidgetTester tester,
    Offset step, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
    bool release = false,
  }) async {
    final gesture = await tester.startGesture(start, kind: kind);
    for (var i = 1; i <= 4; i++) {
      final time = Duration(milliseconds: 16 * i);
      await gesture.moveBy(step, timeStamp: time);
      await tester.pump(const Duration(milliseconds: 16));
    }
    if (release) {
      await gesture.up(timeStamp: const Duration(milliseconds: 65));
    }
    return gesture;
  }

  String selected(WidgetTester tester) => [
    for (final text in tester.allRenderObjects.whereType<RenderEditable>())
      if (text.selection case final selection? when selection.isValid)
        selection.textInside(text.plainText),
  ].join();

  for (final (name, content) in [('code block', code), ('text', lines)]) {
    testWidgets('a quick flick on a $name scrolls the page (#583)', (
      tester,
    ) async {
      final page = await pump(tester, MarkdownContent(content: content));

      await flick(tester, const Offset(0, -50));

      expect(page.offset, greaterThan(100));
      expect(selected(tester), isEmpty);
    }, variant: platforms);
  }

  testWidgets('a flick down scrolls back, and a slow drag scrolls too', (
    tester,
  ) async {
    final page = await pump(tester, MarkdownContent(content: code));
    page.jumpTo(180);
    await tester.pump();

    await flick(tester, const Offset(0, 40), release: true);
    await tester.pumpAndSettle();
    expect(page.offset, 0);

    final gesture = await tester.startGesture(start);
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, -5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(page.offset, greaterThan(60));
    await gesture.up();
  }, variant: platforms);

  testWidgets('the page keeps going after the finger lifts', (tester) async {
    final page = await pump(tester, MarkdownContent(content: code));

    await flick(tester, const Offset(0, -50), release: true);
    final lifted = page.offset;
    await tester.pumpAndSettle();

    expect(page.offset, greaterThan(lifted + 50));
  }, variant: platforms);

  testWidgets('text that goes while dragged leaves the page usable', (
    tester,
  ) async {
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    var taps = 0;
    final page = await pump(
      tester,
      ValueListenableBuilder(
        valueListenable: shown,
        builder: (context, isShown, _) => isShown
            ? MarkdownContent(content: code)
            : TextButton(onPressed: () => taps++, child: const Text('after')),
      ),
    );

    final gesture = await flick(tester, const Offset(0, -10));
    expect(page.offset, greaterThan(0));
    shown.value = false;
    await tester.pumpAndSettle();
    await gesture.up();
    page.jumpTo(0);
    await tester.pumpAndSettle();

    await tester.tap(find.text('after'));
    expect(taps, 1);
  }, variant: desktop);

  testWidgets('a mouse drag still selects text', (tester) async {
    final page = await pump(tester, MarkdownContent(content: code));

    await flick(tester, const Offset(0, -50), kind: PointerDeviceKind.mouse);

    expect(page.offset, 0);
    expect(selected(tester), isNotEmpty);
  }, variant: desktop);

  testWidgets('a long press still selects a word', (tester) async {
    await pump(tester, MarkdownContent(content: code));

    await tester.longPressAt(start);
    await tester.pumpAndSettle();

    expect(selected(tester), isNotEmpty);
  }, variant: platforms);

  // The test view, like a browser, gives no touch distance of its own, which
  // is what kept the ends of long lines out of reach.
  for (final (name, step, moves) in [
    ('slow drag', const Offset(-6, -3), 20),
    ('quick flick', const Offset(-50, -20), 3),
  ]) {
    testWidgets('a sideways $name scrolls a code block to the end of its '
        'lines (#583)', (tester) async {
      final page = await pump(tester, MarkdownContent(content: code));
      final block = tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .singleWhere((s) => s.axisDirection == AxisDirection.right)
          .position;

      var drags = 0;
      while (block.pixels < block.maxScrollExtent && drags++ < 100) {
        final gesture = await tester.startGesture(start);
        for (var i = 0; i < moves; i++) {
          await gesture.moveBy(step);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
      }

      expect(block.maxScrollExtent, greaterThan(0));
      expect(block.pixels, block.maxScrollExtent);
      expect(page.offset, 0);
      expect(selected(tester), isEmpty);
    }, variant: platforms);
  }

  testWidgets('a mouse drag sideways still selects code', (tester) async {
    await pump(tester, MarkdownContent(content: code));

    await flick(tester, const Offset(-30, 0), kind: PointerDeviceKind.mouse);

    expect(selected(tester), isNotEmpty);
  }, variant: platforms);

  testWidgets('a link in the text still opens on a tap', (tester) async {
    String? opened;
    await pump(
      tester,
      MarkdownContent(
        content: '[寿司](https://example.com)',
        onLink: (href) {
          opened = href;
          return true;
        },
      ),
    );

    await tester.tapAt(
      tester.getTopLeft(find.byType(MarkdownContent)) + const Offset(10, 10),
    );
    await tester.pumpAndSettle();

    expect(opened, 'https://example.com');
  }, variant: platforms);

  testWidgets('takes the width its text had', (tester) async {
    Future<Size> sizeOf(Widget Function(Widget) wrap) async {
      await pump(tester, wrap(const SelectableText('寿司')));
      return tester.getSize(find.byType(SelectableText));
    }

    final alone = await sizeOf((text) => text);
    expect(await sizeOf((text) => TouchScrollOverText(child: text)), alone);
  }, variant: desktop);
}
