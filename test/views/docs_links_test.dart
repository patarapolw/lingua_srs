import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/docs_site.dart';
import 'package:lingua_srs/views/settings_view.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:lingua_srs/widgets/lesson/lesson_writing_help.dart';
import 'package:lingua_srs/widgets/markdown/markdown_text_field.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

/// The links to the documentation website (#273): in the lessons screen's ⋮
/// menu, on an empty lesson list, over the empty editor of Add Lessons and in
/// About, at each size the app is used at.
void main() {
  setUpAppHarness();

  /// The addresses url_launcher is asked to open.
  List<String> recordLaunches() {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final urls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') {
        urls.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return urls;
  }

  for (final size in const [
    Size(360, 640),
    Size(750, 832),
    Size(832, 750),
    Size(1440, 900),
  ]) {
    final at = 'at ${size.width.toInt()} × ${size.height.toInt()}';

    void useSize(WidgetTester tester) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('Help in the lessons menu opens the docs $at', (tester) async {
      useSize(tester);
      final urls = recordLaunches();
      await pumpApp(tester);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
      expect(urls, ['${DocsSite.home}']);
    });

    testWidgets('an empty lesson list links to Getting started $at', (
      tester,
    ) async {
      useSize(tester);
      final urls = recordLaunches();
      await pumpApp(tester);
      final link = find.text('Getting started');
      await tester.scrollUntilVisible(
        link,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      // On a small phone it is under the bottom bar until scrolled to.
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(urls, ['${DocsSite.gettingStarted}']);
    });

    testWidgets('Add Lessons links to the lesson format while its editor is '
        'empty $at', (tester) async {
      useSize(tester);
      final urls = recordLaunches();
      final provider = await loadedProvider(tester);
      await pumpWith(tester, provider, const YamlImportView());
      useSize(tester); // pumpWith sets its own.
      await tester.pumpAndSettle();
      final help = find.byType(LessonWritingHelp);
      Finder link() => find.descendant(
        of: help,
        matching: find.textContaining(
          LessonWritingHelp.linkLabel,
          findRichText: true,
        ),
      );
      expect(link(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapOnText(
        find.textRange.ofSubstring(
          LessonWritingHelp.linkLabel,
          descendentOf: help,
        ),
      );
      await tester.pumpAndSettle();
      expect(urls, ['${DocsSite.lessonFormat}']);

      // Typing takes it away at once, before the text is parsed.
      final editor = find.byType(MarkdownTextField);
      await tester.enterText(editor, '# 食事');
      await tester.pump();
      expect(link(), findsNothing);
      await tester.enterText(editor, '');
      await tester.pumpAndSettle();
      expect(link(), findsOneWidget);
    });

    testWidgets('About opens the docs and the page on languages $at', (
      tester,
    ) async {
      useSize(tester);
      final urls = recordLaunches();
      final provider = await loadedProvider(tester);
      await pumpWith(tester, provider, const SettingsView());
      useSize(tester);
      await tester.pumpAndSettle();
      for (final key in ['documentation', 'your-language']) {
        final link = find.byKey(ValueKey(key));
        await tester.scrollUntilVisible(
          link,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(link);
        await tester.pumpAndSettle();
      }
      expect(urls, ['${DocsSite.home}', '${DocsSite.yourLanguage}']);
    });
  }

  // The help and its link are taller here, and scroll to leave room.
  testWidgets('Add Lessons keeps room to write with large text on a small '
      'phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final provider = await loadedProvider(tester);
    await seed(
      tester,
      provider,
      'Lesson 1',
      'nouns',
      '学校',
      'school',
      language: 'zh-CN',
    );
    await pumpWith(tester, provider, const YamlImportView());
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-app-export')), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(MarkdownTextField)).height,
      greaterThan(48),
    );
  });

  testWidgets('a list with lessons has no Getting started link', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    expect(find.text('Getting started'), findsOneWidget);
    await seed(tester, provider, 'Lesson 1', 'nouns', '水', 'water');
    await tester.pumpAndSettle();
    expect(find.text('Getting started'), findsNothing);
  });
}
