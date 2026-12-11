import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/languages/han_locale.dart';
import 'package:lingua_srs/widgets/audio/audio_button.dart';
import 'package:lingua_srs/widgets/han_language_scope.dart';
import 'package:lingua_srs/widgets/markdown/markdown_content.dart';

/// The text on screen with the box it is laid out in: selectable text is a
/// RenderEditable, the rest a RenderParagraph.
List<(InlineSpan, RenderBox)> shownText(WidgetTester tester) => [
  for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>())
    (paragraph.text, paragraph),
  for (final editable in tester.allRenderObjects.whereType<RenderEditable>())
    if (editable.text case final text?) (text, editable),
];

void main() {
  test('converts spoiler spans into interactive Markdown markers', () {
    final prepared = MarkdownContent.prepareSpoilers(
      '<span class="spoiler">hidden words</span>',
    );

    expect(prepared, contains('![spoiler]'));
    expect(
      Uri.parse(RegExp(r'<(lingua-spoiler:[^>]+)>').firstMatch(prepared)![1]!)
          .queryParameters['text'],
      'hidden words',
    );
  });

  test('converts Spoiler tags into interactive Markdown markers (#346)', () {
    final prepared = MarkdownContent.prepareSpoilers(
      'Say <Spoiler>my **brother**</Spoiler>, then <Spoiler>hi</Spoiler>.',
    );

    final texts = RegExp(r'<(lingua-spoiler:[^>]+)>')
        .allMatches(prepared)
        .map((m) => Uri.parse(m[1]!).queryParameters['text'])
        .toList();
    expect(texts, ['my **brother**', 'hi']);
    expect(prepared, isNot(contains('Spoiler>')));
  });

  test('a self-closing Spoiler tag does not swallow the text after it', () {
    final prepared = MarkdownContent.prepareSpoilers(
      '<Spoiler /> shown <Spoiler>hidden</Spoiler>',
    );

    expect(prepared, startsWith('<Spoiler /> shown ![spoiler]'));
  });

  testWidgets('shows a Pleco definition kept in notes formatted', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(
            content: '```pleco 学生\nnoun 1 student 2 pupil\n```',
          ),
        ),
      ),
    );

    final text = shownText(tester)
        .map((shown) => shown.$1.toPlainText())
        .join('\n');
    expect(text, contains('student'));
    expect(text, contains('pupil'));
    expect(text, isNot(contains('pleco')));
    expect(text, isNot(contains('noun 1')));
  });

  testWidgets('renders horizontal rules as thin dividers', (tester) async {
    for (final content in [
      'before\n\n---\n\nafter',
      'before\n\n<hr>\n\nafter',
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MarkdownContent(content: content)),
        ),
      );

      expect(
        find.byWidgetPredicate((widget) {
          if (widget is! Container || widget.decoration is! BoxDecoration) {
            return false;
          }
          final border = (widget.decoration! as BoxDecoration).border;
          return border is Border && border.top.width == 1;
        }),
        findsOneWidget,
        reason: 'Expected a 1-pixel rule for: $content',
      );
    }
  });

  testWidgets('uses left-aligned headings with browser-like spacing', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MarkdownContent(content: '# Heading\n\nText')),
      ),
    );

    final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    final styles = markdown.styleSheet!;
    expect(styles.h1Align, WrapAlignment.start);
    expect(styles.h2Align, WrapAlignment.start);
    expect(styles.h3Align, WrapAlignment.start);
    expect(styles.h4Align, WrapAlignment.start);
    expect(styles.h5Align, WrapAlignment.start);
    expect(styles.h6Align, WrapAlignment.start);
    final headingStyles = [
      (styles.h1!, styles.h1Padding!),
      (styles.h2!, styles.h2Padding!),
      (styles.h3!, styles.h3Padding!),
      (styles.h4!, styles.h4Padding!),
      (styles.h5!, styles.h5Padding!),
      (styles.h6!, styles.h6Padding!),
    ];
    for (final (heading, padding) in headingStyles) {
      expect(padding.top, greaterThanOrEqualTo(heading.fontSize! * 0.6));
      expect(padding.bottom, greaterThan(0));
    }
    expect(styles.h1!.fontSize, greaterThan(styles.h2!.fontSize!));
    expect(styles.h2!.fontSize, greaterThan(styles.h3!.fontSize!));
    expect(styles.h3!.fontSize, greaterThan(styles.h4!.fontSize!));
    expect(styles.h4!.fontSize, greaterThan(styles.h5!.fontSize!));
    expect(styles.h5!.fontSize, greaterThan(styles.h6!.fontSize!));
    expect(styles.blockSpacing, 16);
  });

  testWidgets('keeps bold and code in headings at the heading size', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(
            content: '# Mnemonics for **강** (river)\n\n### `~은/ㄴ 듯이` as if',
          ),
        ),
      ),
    );

    final styles = tester
        .widget<MarkdownBody>(find.byType(MarkdownBody))
        .styleSheet!;
    for (final (text, heading) in [
      ('Mnemonics', styles.h1!),
      ('as if', styles.h3!),
    ]) {
      final found = [
        for (final shown in shownText(tester))
          if (shown.$1.toPlainText().contains(text)) shown,
      ];
      expect(found, hasLength(1));
      final (span, box) = found.single;
      final sizes = <double?>[];
      void collect(InlineSpan span, TextStyle? inherited) {
        final style = inherited?.merge(span.style) ?? span.style;
        if (span is TextSpan) {
          if (span.text?.isNotEmpty ?? false) sizes.add(style?.fontSize);
          for (final child in span.children ?? const <InlineSpan>[]) {
            collect(child, style);
          }
        }
      }

      collect(span, null);
      expect(sizes, isNotEmpty);
      expect(sizes, everyElement(heading.fontSize), reason: text);
      // Lines are at least as tall as the heading text, so wrapped lines
      // don't overlap.
      expect(
        box.size.height,
        greaterThanOrEqualTo(heading.fontSize!),
        reason: text,
      );
    }
  });

  testWidgets('Han characters in code take the language\'s shapes (#474)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            HanLanguageScope(language: 'ko', child: child!),
        home: const Scaffold(
          body: MarkdownContent(
            selectable: false,
            content:
                '漢字 `學校`\n\n- `學生`\n\n| `先生` |\n|---|\n| `大學` |\n\n'
                '```\n韓國\n```',
          ),
        ),
      ),
    );

    final locales = <String, Locale?>{};
    void collect(InlineSpan span, TextStyle inherited) {
      final style = inherited.merge(span.style);
      if (span is TextSpan) {
        if (span.text?.trim().isNotEmpty ?? false) {
          locales[span.text!.trim()] = style.locale;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          collect(child, style);
        }
      }
    }

    for (final (span, _) in shownText(tester)) {
      collect(span, const TextStyle());
    }
    for (final code in ['學校', '學生', '先生', '大學', '韓國']) {
      expect(locales[code], HanLocale.of('ko'), reason: code);
    }
  });

  for (final selectable in [true, false]) {
    testWidgets('code is in the theme\'s text color in dark mode '
        '(selectable: $selectable)', (tester) async {
      final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: MarkdownContent(
              selectable: selectable,
              content:
                  '`(으)로부터` is common:\n\n- a `~에게서` b\n\n'
                  '```\n저는 친구로부터\n```',
            ),
          ),
        ),
      );

      final colors = <String, Color?>{};
      void collect(InlineSpan span, TextStyle inherited) {
        final style = inherited.merge(span.style);
        if (span is TextSpan) {
          if (span.text?.trim().isNotEmpty ?? false) {
            colors[span.text!.trim()] = style.color;
          }
          for (final child in span.children ?? const <InlineSpan>[]) {
            collect(child, style);
          }
        }
      }

      for (final (span, _) in shownText(tester)) {
        collect(span, const TextStyle());
      }
      for (final code in ['(으)로부터', '~에게서', '저는 친구로부터']) {
        expect(colors[code], theme.colorScheme.onSurface, reason: code);
      }
    });
  }

  for (final selectable in [true, false]) {
    testWidgets('follows links in headings (selectable: $selectable)', (
      tester,
    ) async {
      final tapped = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkdownContent(
              content: '## [the lesson](lesson-target) **now**',
              selectable: selectable,
              onLink: (href) {
                tapped.add(href);
                return true;
              },
            ),
          ),
        ),
      );

      // On "the" at the start of the heading: selectable text is no
      // RichText for tapOnText to find.
      final heading = find.textContaining('the lesson', findRichText: true);
      await tester.tapAt(tester.getTopLeft(heading.first) + const Offset(8, 8));
      expect(tapped, ['lesson-target']);
    });
  }

  testWidgets('renders HTML del tags with strikethrough styling', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MarkdownContent(content: '<del>removed</del>')),
      ),
    );

    expect(find.text('removed'), findsOneWidget);

    bool hasStrikethrough(InlineSpan span) {
      if (span is! TextSpan) return false;
      if (span.style?.decoration == TextDecoration.lineThrough) return true;
      return span.children?.any(hasStrikethrough) ?? false;
    }

    expect(
      shownText(tester).any((shown) => hasStrikethrough(shown.$1)),
      isTrue,
    );
  });

  testWidgets('centers audio controls on text in Markdown table cells', (
    tester,
  ) async {
    final audioService = AudioService();
    addTearDown(audioService.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<AudioService>.value(
            value: audioService,
            child: const MarkdownContent(
              content:
                  '| Audio | Text |\n'
                  '| --- | --- |\n'
                  '| Play ![audio](<lingua-audio:?src=a.mp3>) | '
                  'Say ![tts](<lingua-audio:?text=안녕>) |',
            ),
          ),
        ),
      ),
    );

    for (final (label, text) in [
      ('Play Audio', 'Play'),
      ('Play Text-to-Speech', 'Say'),
    ]) {
      final button = find.byTooltip(label);
      final cellText = find.byWidgetPredicate(
        (widget) => switch (widget) {
          RichText() => widget.text.toPlainText().contains(text),
          EditableText() => widget.controller.text.contains(text),
          _ => false,
        },
      );
      expect(button, findsOneWidget);
      expect(cellText, findsOneWidget);
      expect(
        tester.getCenter(button).dy,
        closeTo(tester.getCenter(cellText).dy + 4, 0.6),
      );
    }
  });

  // Without a lesson, no fixed language: the text's script decides (#296).
  for (final (language, expected) in [('zh-TW', 'zh-TW'), (null, null)]) {
    testWidgets('speaks text buttons in ${language ?? 'the default'}', (
      tester,
    ) async {
      final audioService = AudioService();
      addTearDown(audioService.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<AudioService>.value(
              value: audioService,
              child: MarkdownContent(
                content: 'Say ![tts](<lingua-audio:?text=你好>)',
                language: language,
              ),
            ),
          ),
        ),
      );

      final button = tester.widget<AudioButton>(find.byType(AudioButton));
      expect(button.language, expected);
    });
  }

  testWidgets('speaks a text button in its own lang first (#295)', (
    tester,
  ) async {
    final audioService = AudioService();
    addTearDown(audioService.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<AudioService>.value(
            value: audioService,
            child: const MarkdownContent(
              content: 'Say ![tts](<lingua-audio:?text=x&lang=ja>)',
              language: 'zh-TW',
            ),
          ),
        ),
      ),
    );

    final button = tester.widget<AudioButton>(find.byType(AudioButton));
    expect(button.language, 'ja');
  });

  testWidgets('does not convert HTML del tags inside Markdown code', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(
            content: '`<del>inline</del>`\n\n```\n<del>block</del>\n```',
          ),
        ),
      ),
    );

    final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    expect(markdown.data, contains('`<del>inline</del>`'));
    expect(markdown.data, contains('<del>block</del>'));
    expect(markdown.data, isNot(contains('~~inline~~')));
    expect(markdown.data, isNot(contains('~~block~~')));
  });

  testWidgets('opens external web links and ignores relative links', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(content: '[web](https://example.com)'),
        ),
      ),
    );
    await tester.tap(find.text('web'));
    await tester.pumpAndSettle();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'launch');
    expect(
      (calls.single.arguments as Map<Object?, Object?>)['url'],
      'https://example.com',
    );
    expect(
      (calls.single.arguments as Map<Object?, Object?>)['useWebView'],
      false,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(content: '[lesson](./06-honorifics.md)'),
        ),
      ),
    );
    await tester.tap(find.text('lesson'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
  });

  testWidgets('shows the toolbar when selectable text is selected', (
    tester,
  ) async {
    // Regression test for #204: the renderer's default toolbar needed the
    // localizations of flutter/material.dart, which the app does not
    // provide, and showed a red error screen instead.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(
            content: 'Select these words',
            selectable: true,
          ),
        ),
      ),
    );

    await tester.longPress(find.text('Select these words'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('spoiler text reveals on tap for touch interaction', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(
            content: '![spoiler](<lingua-spoiler:?text=hidden>)',
          ),
        ),
      ),
    );

    expect(find.byType(SpoilerText), findsOneWidget);
    expect(find.byType(ImageFiltered), findsOneWidget);

    await tester.tap(find.byType(SpoilerText));
    await tester.pumpAndSettle();

    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.text('hidden'), findsOneWidget);
  });

  testWidgets('spoiler text reveals on hover for desktop interaction', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownContent(
            content: '![spoiler](<lingua-spoiler:?text=hidden>)',
          ),
        ),
      ),
    );

    final spoiler = find.byType(SpoilerText);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(spoiler));
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsNothing);

    await mouse.moveTo(const Offset(700, 500));
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsOneWidget);
  });

  group('inline HTML', () {
    /// Whether any run of the rendered text passes [test], which gets the
    /// run's text and its style merged with those of the spans around it.
    bool anySpan(
      WidgetTester tester,
      bool Function(String? text, TextStyle style) test,
    ) {
      bool visit(InlineSpan span, TextStyle inherited) {
        if (span is! TextSpan) return false;
        final style = inherited.merge(span.style);
        return test(span.text, style) ||
            (span.children?.any((child) => visit(child, style)) ?? false);
      }

      return shownText(tester)
          .any((shown) => visit(shown.$1, const TextStyle()));
    }

    String shown(WidgetTester tester) =>
        shownText(tester).map((shown) => shown.$1.toPlainText()).join('\n');

    Future<void> pump(WidgetTester tester, String content) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MarkdownContent(content: content)),
      ),
    );

    testWidgets('ins, mark and sup are styled, not shown as tags', (
      tester,
    ) async {
      await pump(tester, '<mark>나는</mark> _너를_ <ins>사랑해</ins> x<sup>2</sup>');

      expect(shown(tester), contains('나는 너를 사랑해 x2'));
      expect(shown(tester), isNot(contains('<')));
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == '사랑해' && style.decoration == TextDecoration.underline,
        ),
        isTrue,
      );
      expect(
        anySpan(
          tester,
          (text, style) => text == '나는' && style.backgroundColor != null,
        ),
        isTrue,
      );
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == '2' && (style.fontFeatures?.isNotEmpty ?? false),
        ),
        isTrue,
      );
    });

    testWidgets('em, strong, s and Markdown inside a tag are rendered', (
      tester,
    ) async {
      await pump(
        tester,
        '<em>slanted</em> <strong>heavy</strong> <s>gone</s> '
        '<ins>under **both**</ins>',
      );

      expect(shown(tester), contains('slanted heavy gone under both'));
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'slanted' && style.fontStyle == FontStyle.italic,
        ),
        isTrue,
      );
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'heavy' && style.fontWeight == FontWeight.bold,
        ),
        isTrue,
      );
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'gone' && style.decoration == TextDecoration.lineThrough,
        ),
        isTrue,
      );
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'both' &&
              style.fontWeight == FontWeight.bold &&
              style.decoration == TextDecoration.underline,
        ),
        isTrue,
      );
    });

    testWidgets('tags in code are left as typed', (tester) async {
      await pump(tester, 'Write `<ins>new</ins>` for new text.');

      expect(shown(tester), contains('<ins>new</ins>'));
    });

    testWidgets('a Spoiler in notes is hidden until tapped (#346)', (
      tester,
    ) async {
      await pump(tester, 'The answer: <Spoiler>my **brother**</Spoiler>');

      expect(find.byType(SpoilerText), findsOneWidget);
      expect(shown(tester), isNot(contains('Spoiler')));

      await tester.tap(find.byType(SpoilerText));
      await tester.pumpAndSettle();

      expect(find.text('my brother'), findsOneWidget);
    });

    testWidgets('a Spoiler in code is left as typed', (tester) async {
      await pump(tester, 'Write `<Spoiler>x</Spoiler>` to hide x.');

      expect(find.byType(SpoilerText), findsNothing);
      expect(shown(tester), contains('<Spoiler>x</Spoiler>'));
    });

    testWidgets('ins in a heading is underlined', (tester) async {
      await pump(tester, '## The <ins>verb</ins>');

      expect(shown(tester), contains('The verb'));
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'verb' && style.decoration == TextDecoration.underline,
        ),
        isTrue,
      );
    });

    testWidgets('br in a table cell keeps the table', (tester) async {
      await pump(
        tester,
        '| | 걷다<br>To walk | 걸다<br/>To hang |\n'
        '| --- | :---: | :---: |\n'
        '| Past | 걸었어요 | 걸었어요 |',
      );

      expect(find.byType(Table), findsOneWidget);
      expect(shown(tester), contains('걷다\nTo walk'));
      expect(shown(tester), contains('걸다\nTo hang'));
      expect(shown(tester), isNot(contains('<br')));
      expect(shown(tester), isNot(contains('---')));
    });

    testWidgets('br breaks the line, however it is written', (tester) async {
      await pump(
        tester,
        'one<br>two<br/>three<br />four<BR>five\n\n'
        '- item<br>more\n\n'
        '## Head<br>line',
      );

      expect(shown(tester), contains('one\ntwo\nthree\nfour\nfive'));
      expect(shown(tester), contains('item\nmore'));
      expect(shown(tester), contains('Head\nline'));
      expect(shown(tester), isNot(contains('<')));
    });

    testWidgets('br in code is left as typed', (tester) async {
      await pump(tester, 'Write `a<br>b` for a break.');

      expect(shown(tester), contains('a<br>b'));
    });

    testWidgets('Markdown inside a spoiler is rendered', (tester) async {
      await pump(
        tester,
        MarkdownContent.prepareSpoilers(
          '<span class="md spoiler">my **brother** is _tall_</span>',
        ),
      );

      await tester.tap(find.byType(SpoilerText));
      await tester.pumpAndSettle();

      expect(find.text('my brother is tall'), findsOneWidget);
      expect(shown(tester), isNot(contains('*')));
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'brother' && style.fontWeight == FontWeight.bold,
        ),
        isTrue,
      );
      expect(
        anySpan(
          tester,
          (text, style) =>
              text == 'tall' && style.fontStyle == FontStyle.italic,
        ),
        isTrue,
      );
    });
  });
}
