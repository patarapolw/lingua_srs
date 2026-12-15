import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/views/lesson/lesson_reader_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:webview_platform_interface/webview_platform_interface.dart';

import '../../support/app_harness.dart';
import '../../support/fake_webview_platform.dart';

/// Opening a lesson's text from its word list, and the reader and the word
/// list going back to each other instead of stacking up (#539).
void main() {
  setUpAppHarness();
  // The reader shows the lesson's text in a web view.
  setUp(() => WebViewPlatform.instance = FakeWebViewPlatform());

  /// A Japanese lesson titled [title] with one word, 寿司 (すし, sushi),
  /// and [text] as its Markdown after the title. An empty [text] leaves the
  /// lesson with no Markdown at all, as an imported word list has.
  Future<(AppProvider, Lesson)> withLesson(
    WidgetTester tester, {
    String title = 'Eating out',
    String text = 'At a sushi bar, ask for the menu.',
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml(
        '---\ntarget: ja\nmeaning: en\nvocabulary:\n  nouns:\n'
        '    - target: 寿司\n      reading: すし\n      meaning: sushi\n'
        '---\n# $title\n\n$text\n',
      ),
    ))!;
    if (text.isEmpty) {
      lesson.markdownContent = '';
      provider.notifyListeners();
    }
    return (provider, lesson);
  }

  /// Mounts a screen that opens [screen] on top of it, in a window of
  /// [size] at text scale [textScale], and opens it.
  Future<void> pumpOpened(
    WidgetTester tester,
    AppProvider provider,
    Widget screen, {
    Size size = const Size(1200, 2400),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: MaterialApp(
          home: opener(
            (context) => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => screen),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// The title's button, whose tooltip says *Read lesson*.
  final readLesson = find.byWidgetPredicate(
    (widget) => widget is Tooltip && widget.message == 'Read lesson',
  );

  /// Goes back with Android's system Back.
  Future<void> back(WidgetTester tester) async {
    await tester.runAsync(() => tester.binding.handlePopRoute());
    await tester.pumpAndSettle();
  }

  testWidgets('tapping the title of a lesson with text opens it in the '
      'reader on top of the word list, and Back returns to the list', (
    tester,
  ) async {
    final (provider, lesson) = await withLesson(tester);
    await pumpOpened(tester, provider, LessonDetailView(lessonId: lesson.id));
    expect(readLesson, findsOneWidget);

    await tester.tap(find.text('Eating out'));
    await tester.pumpAndSettle();
    final reader = tester.widget<LessonReaderView>(
      find.byType(LessonReaderView),
    );
    expect(reader.lessonId, lesson.id);

    await back(tester);
    expect(find.byType(LessonReaderView), findsNothing);
    expect(find.byType(LessonDetailView), findsOneWidget);
  });

  testWidgets('the title is a button named Read lesson to screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (provider, lesson) = await withLesson(tester);
    await pumpOpened(tester, provider, LessonDetailView(lessonId: lesson.id));

    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Read lesson'))),
      matchesSemantics(
        label: 'Read lesson\nEating out',
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('a lesson with no text has a plain title', (tester) async {
    final (provider, lesson) = await withLesson(tester, text: '');
    expect(lesson.markdownContent.trim(), isEmpty);
    await pumpOpened(tester, provider, LessonDetailView(lessonId: lesson.id));

    expect(find.text('Eating out'), findsOneWidget);
    expect(readLesson, findsNothing);
    expect(find.byIcon(Icons.menu_book_outlined), findsNothing);
    await tester.tap(find.text('Eating out'));
    await tester.pumpAndSettle();
    expect(find.byType(LessonReaderView), findsNothing);
  });

  testWidgets('the word list opened from the reader goes back to it, '
      'instead of opening another reader', (tester) async {
    final (provider, lesson) = await withLesson(tester);
    await pumpOpened(tester, provider, LessonReaderView(lessonId: lesson.id));

    await tester.tap(find.text('View Vocabulary'));
    await tester.pumpAndSettle();
    expect(find.byType(LessonDetailView), findsOneWidget);

    await tester.tap(readLesson);
    await tester.pumpAndSettle();
    expect(find.byType(LessonDetailView), findsNothing);
    expect(find.byType(LessonReaderView), findsOneWidget);

    // Back from the reader leaves it, as before.
    await back(tester);
    expect(find.byType(LessonReaderView), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('the reader opened from the word list goes back to it with '
      'View Vocabulary, instead of opening another list', (tester) async {
    final (provider, lesson) = await withLesson(tester);
    await pumpOpened(tester, provider, LessonDetailView(lessonId: lesson.id));

    await tester.tap(readLesson);
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Vocabulary'));
    await tester.pumpAndSettle();
    expect(find.byType(LessonReaderView), findsNothing);
    expect(find.byType(LessonDetailView), findsOneWidget);

    await back(tester);
    expect(find.byType(LessonDetailView), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  // At text scale 1.3 the test font is about 2.6 times as wide as a phone's,
  // so 0.5 stands for a phone's normal text size (see AGENTS.md).
  for (final textScale in [0.5, 1.3]) {
    testWidgets('on a phone at text scale $textScale, the title has no book '
        'icon, keeps its room, and still opens the reader', (tester) async {
      final (provider, lesson) = await withLesson(tester);
      await pumpOpened(
        tester,
        provider,
        LessonDetailView(lessonId: lesson.id),
        size: const Size(360, 640),
        textScale: textScale,
      );
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.menu_book_outlined),
        ),
        findsNothing,
      );
      expect(readLesson, findsOneWidget);
      if (textScale == 0.5) {
        // A short name is shown whole, as it was before the title opened
        // the reader.
        final name = tester.renderObject<RenderParagraph>(
          find.text('Eating out'),
        );
        expect(name.didExceedMaxLines, isFalse);
        expect(name.size.width, greaterThan(0));
        await tester.tap(readLesson);
        await tester.pumpAndSettle();
        expect(find.byType(LessonReaderView), findsOneWidget);
      }
    });
  }

  for (final (name, size, textScale) in [
    ('the foldable unfolded', const Size(750, 832), 1.3),
    ('the foldable on its side', const Size(832, 750), 1.3),
    ('a desktop window', const Size(1440, 900), 1.3),
  ]) {
    testWidgets('on $name at text scale $textScale, a long title keeps its '
        'book icon on screen, clear of the buttons, and opens the reader', (
      tester,
    ) async {
      final (provider, lesson) = await withLesson(
        tester,
        title: 'Ordering at a sushi bar and paying the bill afterwards',
      );
      await pumpOpened(
        tester,
        provider,
        LessonDetailView(lessonId: lesson.id),
        size: size,
        textScale: textScale,
      );
      expect(tester.takeException(), isNull);

      final icon = find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.menu_book_outlined),
      );
      expect((Offset.zero & size).contains(tester.getCenter(icon)), isTrue);
      // The back button is before it and the app bar's buttons after it.
      final back = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(BackButton),
      );
      final add = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Add vocabulary'),
      );
      expect(
        tester.getRect(icon).left,
        greaterThan(tester.getRect(back).right),
      );
      expect(tester.getRect(icon).right, lessThan(tester.getRect(add).left));
      // The name is cut short to make room, not wrapped onto a second line.
      final name = tester.renderObject<RenderParagraph>(
        find.text('Ordering at a sushi bar and paying the bill afterwards'),
      );
      expect(name.size.height, lessThan(40));

      await tester.tap(icon);
      await tester.pumpAndSettle();
      expect(find.byType(LessonReaderView), findsOneWidget);
    });
  }
}
