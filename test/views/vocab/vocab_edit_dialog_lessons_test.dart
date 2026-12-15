import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// *Open lesson* in the word editor's ⋮ menu opens a lesson of the word at
/// the word (#527).

/// A lesson of a single word, 寿司 *sushi*.
String _sushiLesson(String title) => lessonOfWords(title, 'ja', {
  'nouns': [('寿司', 'すし', 'sushi')],
});

/// A lesson with 寿司 last of many nouns (単 sorts before 寿), so opening it
/// at 寿司 has to scroll.
String _longLesson(String title) => lessonOfWords(title, 'ja', {
  'nouns': [
    for (var i = 0; i < 60; i++) ('単語$i', 'たんご', 'word $i'),
    ('寿司', 'すし', 'sushi'),
  ],
});

VocabItem _sushi(Lesson lesson) =>
    lesson.vocabularies.firstWhere((v) => v.targetWord == '寿司');

Future<Lesson> _import(WidgetTester tester, AppProvider p, String yaml) async =>
    (await tester.runAsync(() => p.importYaml(yaml)))!;

/// Opens the editor on [vocab] of [lesson] from a plain screen, as the Vocab
/// Pool and Study activity's leeches do.
Future<void> _openEditor(
  WidgetTester tester,
  AppProvider provider,
  Lesson lesson,
  VocabItem vocab, {
  bool inStudySession = false,
}) async {
  await pumpWith(
    tester,
    provider,
    opener(
      (context) => VocabEditDialog.show(
        context,
        vocab,
        lessonId: lesson.id,
        inStudySession: inStudySession,
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More word actions'));
  await tester.pumpAndSettle();
}

/// The ⋮ menu's *Open lesson* of [lesson].
Finder _item(Lesson lesson) => find.byKey(ValueKey('open-lesson-${lesson.id}'));

/// *Open lesson ›*, of a word in several lessons.
final _openLessons = find.byKey(const ValueKey('open-lessons'));

/// Picks *Open lesson* of [lesson] from the ⋮ menu, through its second
/// menu when the word is in several lessons.
Future<void> _openLesson(WidgetTester tester, Lesson lesson) async {
  await _openMenu(tester);
  if (_openLessons.evaluate().isNotEmpty) {
    await tester.tap(_openLessons);
    await tester.pumpAndSettle();
  }
  await tester.tap(_item(lesson));
  await tester.pumpAndSettle();
}

Finder _focused(VocabItem vocab) =>
    find.byKey(ValueKey('focused-word-${vocab.id}'));

/// Whether [finder]'s widget is wholly inside the window.
bool _onScreen(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  return rect.top >= 0 &&
      rect.bottom <= size.height &&
      rect.left >= 0 &&
      rect.right <= size.width;
}

void main() {
  setUpAppHarness();

  testWidgets('lists every lesson of a shared word, the opened one first', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final food = await _import(tester, provider, _longLesson('Food'));
    final first = await _import(tester, provider, _sushiLesson('PR527 A'));
    // Same word and meaning: one word, shared by both lessons.
    expect(_sushi(food).id, _sushi(first).id);

    await _openEditor(tester, provider, first, _sushi(first));
    expect(find.text('Open lesson'), findsNothing, reason: 'only in the menu');
    await _openMenu(tester);

    // One item, at the top, with a second menu of the lessons.
    expect(find.text('Open lesson'), findsOneWidget);
    expect(_item(first), findsNothing);
    expect(
      find.descendant(
        of: _openLessons,
        matching: find.byIcon(Icons.chevron_right),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(_openLessons).dy,
      lessThan(tester.getTopLeft(find.text('Copy as new word')).dy),
    );
    await tester.tap(_openLessons);
    await tester.pumpAndSettle();

    expect(find.text('Copy as new word'), findsNothing, reason: 'replaced');
    expect(
      find.descendant(of: _item(first), matching: find.text('PR527 A')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _item(food), matching: find.text('Food')),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(_item(first)).dy,
      lessThan(tester.getTopLeft(_item(food)).dy),
      reason: 'the lesson the editor was opened from comes first',
    );

    // Dismissing it leaves the editor open.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsOneWidget);
    expect(find.byType(LessonDetailView), findsNothing);
  });

  testWidgets('a word in one lesson names it in the menu itself', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = await _import(tester, provider, _sushiLesson('PR527 A'));
    await _openEditor(tester, provider, lesson, _sushi(lesson));
    await _openMenu(tester);

    expect(_openLessons, findsNothing);
    expect(
      find.descendant(of: _item(lesson), matching: find.text('Open lesson')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _item(lesson), matching: find.text('PR527 A')),
      findsOneWidget,
    );
  });

  testWidgets('Open lesson closes the editor and opens it at the word', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final food = await _import(tester, provider, _longLesson('Food'));
    final sushi = _sushi(food);
    await _openEditor(tester, provider, food, sushi);

    await _openLesson(tester, food);

    expect(find.byType(VocabEditDialog), findsNothing);
    expect(find.byType(LessonDetailView), findsOneWidget);
    // Scrolled down to the last word, which is highlighted.
    expect(_focused(sushi), findsOneWidget);
    expect(_onScreen(tester, _focused(sushi)), isTrue);
    expect(find.text('単語0'), findsNothing);

    await tester.pump(LessonDetailView.focusHighlight);
    expect(_focused(sushi), findsNothing, reason: 'the highlight fades');
    expect(find.text('寿司'), findsOneWidget);
  });

  testWidgets('asks about unsaved edits before opening the lesson', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = await _import(tester, provider, _sushiLesson('PR527 A'));
    await _openEditor(tester, provider, lesson, _sushi(lesson));

    await tester.enterText(
      find.widgetWithText(TextField, 'English *'),
      'sushi roll',
    );
    await tester.pump();
    await _openLesson(tester, lesson);
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsOneWidget);
    expect(find.byType(LessonDetailView), findsNothing);

    await _openLesson(tester, lesson);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(find.byType(LessonDetailView), findsOneWidget);
    expect(_sushi(provider.lessons.single).translation, 'sushi');

    await tester.pump(LessonDetailView.focusHighlight);
  });

  testWidgets('no Open lesson in a study session', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await _import(tester, provider, _sushiLesson('PR527 A'));
    await _openEditor(
      tester,
      provider,
      lesson,
      _sushi(lesson),
      inStudySession: true,
    );
    await _openMenu(tester);

    expect(find.text('Copy as new word'), findsOneWidget);
    expect(find.text('Open lesson'), findsNothing);
  });

  group('from the lesson itself', () {
    Future<void> editSushi(WidgetTester tester) async {
      final more = find.descendant(
        of: find.ancestor(of: find.text('寿司'), matching: find.byType(Card)),
        matching: find.byTooltip('More actions'),
      );
      await tester.scrollUntilVisible(
        find.text('寿司'),
        500,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
    }

    testWidgets('its own Open lesson highlights the word there', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final food = await _import(tester, provider, _longLesson('Food'));
      final sushi = _sushi(food);
      await pumpWith(tester, provider, LessonDetailView(lessonId: food.id));
      await tester.pumpAndSettle();
      await editSushi(tester);

      await _openLesson(tester, food);

      // The same screen, not a second one over it.
      expect(find.byType(VocabEditDialog), findsNothing);
      expect(find.byType(LessonDetailView), findsOneWidget);
      expect(_focused(sushi), findsOneWidget);
      expect(_onScreen(tester, _focused(sushi)), isTrue);
      await tester.pump(LessonDetailView.focusHighlight);
      expect(_focused(sushi), findsNothing);
    });

    testWidgets('another lesson\'s opens that lesson over it', (tester) async {
      final provider = await loadedProvider(tester);
      final first = await _import(tester, provider, _sushiLesson('PR527 A'));
      final food = await _import(tester, provider, _longLesson('Food'));
      await pumpWith(tester, provider, LessonDetailView(lessonId: first.id));
      await tester.pumpAndSettle();
      await editSushi(tester);

      await _openLesson(tester, food);

      expect(find.byType(LessonDetailView), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(_focused(_sushi(food)), findsOneWidget);
      expect(_onScreen(tester, _focused(_sushi(food))), isTrue);
      await tester.pump(LessonDetailView.focusHighlight);

      // Back goes to the lesson it was opened from.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('PR527 A'), findsOneWidget);
    });
  });

  group('the menu fits', () {
    const longTitle =
        'PR527 A lesson with a very long title that cannot fit on one line';

    for (final (name, size, scale) in [
      ('a phone with large text', const Size(360, 640), 1.3),
      ('the foldable unfolded', const Size(750, 832), 1.0),
      ('the foldable on its side', const Size(832, 750), 1.0),
      ('a desktop window', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('on $name', (tester) async {
        final provider = await loadedProvider(tester);
        final a = await _import(tester, provider, _sushiLesson(longTitle));
        final b = await _import(tester, provider, _sushiLesson('PR527 B'));
        await _openEditor(tester, provider, a, _sushi(a));
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        await _openMenu(tester);
        expect(tester.takeException(), isNull);
        expect(_onScreen(tester, _openLessons), isTrue);
        await tester.tap(_openLessons);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        for (final lesson in [a, b]) {
          expect(_onScreen(tester, _item(lesson)), isTrue);
        }
        // The long title is cut short, on two lines at most, rather than
        // overflowing.
        final title = tester.renderObject<RenderParagraph>(
          find.text(longTitle),
        );
        expect(_onScreen(tester, find.text(longTitle)), isTrue);
        expect(title.size.width, lessThanOrEqualTo(size.width));
      });
    }
  });
}
