import 'package:flutter/rendering.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/markdown/markdown_content.dart';
import 'package:lingua_srs/widgets/markdown/streaming_markdown.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('StreamingMarkdown.blocks', () {
    test('splits at blank lines', () {
      expect(
        StreamingMarkdown.blocks(
          '# Title\n\nA paragraph\non two lines.\n\n\n- a\n- b\n',
        ),
        ['# Title', 'A paragraph\non two lines.', '- a\n- b'],
      );
      expect(StreamingMarkdown.blocks(''), isEmpty);
      expect(StreamingMarkdown.blocks('\n\n'), isEmpty);
    });

    test('keeps a fenced code block whole, blank lines and all', () {
      const yaml =
          '```yaml\n'
          'examples:\n'
          '\n'
          '  - ko: "**배**가 달아요."\n'
          '    en: "The pear is sweet."\n'
          '```';
      expect(StreamingMarkdown.blocks('Examples:\n\n$yaml\n\nDone.'), [
        'Examples:',
        yaml,
        'Done.',
      ]);
      // One still streaming in, its fence not closed yet.
      expect(StreamingMarkdown.blocks('Intro\n\n```yaml\na: 1\n\nb: 2'), [
        'Intro',
        '```yaml\na: 1\n\nb: 2',
      ]);
      // A ``` line inside a ~~~ block does not close it.
      expect(StreamingMarkdown.blocks('~~~\n```\n\nx\n~~~\n\ny'), [
        '~~~\n```\n\nx\n~~~',
        'y',
      ]);
    });

    test('keeps a details block whole', () {
      const details =
          '<details>\n<summary>More</summary>\n\nHidden.\n</details>';
      expect(StreamingMarkdown.blocks('$details\n\nAfter.'), [
        details,
        'After.',
      ]);
    });

    test('keeps an indented line with the list item it continues', () {
      expect(
        StreamingMarkdown.blocks('1. First\n\n   more of it\n\n2. Second'),
        ['1. First\n\n   more of it', '2. Second'],
      );
    });
  });

  testWidgets('shows every block, each as its own Markdown', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StreamingMarkdown(
            content: 'First **part**.\n\n- a list\n\n```\ncode\n```',
          ),
        ),
      ),
    );

    expect(find.byType(MarkdownContent), findsNWidgets(3));
    // Selectable text, as the answer is, is a RenderEditable.
    final text = [
      for (final editable
          in tester.allRenderObjects.whereType<RenderEditable>())
        editable.text?.toPlainText() ?? '',
    ].join('\n');
    expect(text, contains('First part.'));
    expect(text, contains('a list'));
    expect(text, contains('code'));
  });

  testWidgets('a growing answer leaves the blocks before its last alone', (
    tester,
  ) async {
    Widget app(String content) => MaterialApp(
      home: Scaffold(body: StreamingMarkdown(content: content)),
    );
    await tester.pumpWidget(app('One.\n\nTw'));
    final first = tester.state(find.byType(MarkdownBody).first);
    final firstChild = tester.widget(
      find.descendant(
        of: find.byType(MarkdownBody).first,
        matching: find.byType(EditableText),
      ),
    );

    await tester.pumpWidget(app('One.\n\nTwo, more of it.'));

    // The first block's Markdown kept its state and its parsed text.
    expect(tester.state(find.byType(MarkdownBody).first), same(first));
    expect(
      tester.widget(
        find.descendant(
          of: find.byType(MarkdownBody).first,
          matching: find.byType(EditableText),
        ),
      ),
      same(firstChild),
    );
  });
}
