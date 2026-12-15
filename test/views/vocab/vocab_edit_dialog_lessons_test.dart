import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// The word editor names the lessons of its word under its title, on one
/// line, and opens them at the word (#527).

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

/// The chip of [lesson], when it is shown.
Finder _chip(Lesson lesson) =>
    find.byKey(ValueKey('open-lesson-${lesson.id}')).hitTestable();

final _lessonsRow = find.byKey(const ValueKey('word-lessons'));

Finder _focused(VocabItem vocab) =>
    find.byKey(ValueKey('focused-word-${vocab.id}'));

/// Whether [finder]'s widget is wholly inside the window.
bool _onScreen(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  return rect.top >= 0 && rect.bottom <= size.height;
}

void main() {
  setUpAppHarness();

  testWidgets('names every lesson of a shared word, the opened one first', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final food = await _import(tester, provider, _longLesson('Food'));
    final first = await _import(tester, provider, _sushiLesson('PR527 A'));
    // Same word and meaning: one word, shared by both lessons.
    expect(_sushi(food).id, _sushi(first).id);

    await _openEditor(tester, provider, first, _sushi(first));

    expect(_chip(first), findsOneWidget);
    expect(_chip(food), findsOneWidget);
    expect(
      tester.getTopLeft(_chip(first)).dx,
      lessThan(tester.getTopLeft(_chip(food)).dx),
      reason: 'the lesson the editor was opened from comes first',
    );
    expect(find.text('PR527 A'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
  });

  testWidgets('a chip closes the editor and opens its lesson at the word', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final food = await _import(tester, provider, _longLesson('Food'));
    final sushi = _sushi(food);
    await _openEditor(tester, provider, food, sushi);

    await tester.tap(_chip(food));
    await tester.pumpAndSettle();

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
    await tester.tap(_chip(lesson));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsOneWidget);
    expect(find.byType(LessonDetailView), findsNothing);

    await tester.tap(_chip(lesson));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(find.byType(LessonDetailView), findsOneWidget);
    expect(_sushi(provider.lessons.single).translation, 'sushi');

    await tester.pump(LessonDetailView.focusHighlight);
  });

  testWidgets('no lesson chips in a study session', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await _import(tester, provider, _sushiLesson('PR527 A'));
    await _openEditor(
      tester,
      provider,
      lesson,
      _sushi(lesson),
      inStudySession: true,
    );

    expect(find.byType(VocabEditDialog), findsOneWidget);
    expect(find.byKey(const ValueKey('word-lessons')), findsNothing);
  });

  testWidgets('no lesson chips for a word being added', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await _import(tester, provider, _sushiLesson('PR527 A'));
    await pumpWith(
      tester,
      provider,
      opener(
        (context) => VocabEditDialog.show(
          context,
          VocabItem(targetWord: '', translation: '', pos: ''),
          lessonId: lesson.id,
          isNew: true,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Add vocabulary'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-lessons')), findsNothing);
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

    testWidgets('its own chip highlights the word there', (tester) async {
      final provider = await loadedProvider(tester);
      final food = await _import(tester, provider, _longLesson('Food'));
      final sushi = _sushi(food);
      await pumpWith(tester, provider, LessonDetailView(lessonId: food.id));
      await tester.pumpAndSettle();
      await editSushi(tester);

      await tester.tap(_chip(food));
      await tester.pumpAndSettle();

      // The same screen, not a second one over it.
      expect(find.byType(VocabEditDialog), findsNothing);
      expect(find.byType(LessonDetailView), findsOneWidget);
      expect(_focused(sushi), findsOneWidget);
      expect(_onScreen(tester, _focused(sushi)), isTrue);
      await tester.pump(LessonDetailView.focusHighlight);
      expect(_focused(sushi), findsNothing);
    });

    testWidgets('another lesson\'s chip opens that lesson over it', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final first = await _import(tester, provider, _sushiLesson('PR527 A'));
      final food = await _import(tester, provider, _longLesson('Food'));
      await pumpWith(tester, provider, LessonDetailView(lessonId: first.id));
      await tester.pumpAndSettle();
      await editSushi(tester);

      await tester.tap(_chip(food));
      await tester.pumpAndSettle();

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

  testWidgets('the lessons line up with the title, not centred', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final a = await _import(tester, provider, _sushiLesson('PR527 A'));
    await _import(tester, provider, _sushiLesson('PR527 B'));
    await _openEditor(tester, provider, a, _sushi(a));
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();

    final icon = find.descendant(
      of: _lessonsRow,
      matching: find.byIcon(Icons.menu_book_outlined),
    );
    expect(
      tester.getTopLeft(icon).dx,
      tester.getTopLeft(find.byIcon(Icons.edit_note_rounded)).dx,
    );
    // Then the chips right after it.
    expect(
      tester.getTopLeft(_chip(a)).dx,
      lessThan(tester.getTopRight(icon).dx + 16),
    );
  });

  testWidgets('a phone shows what fits on one line, and +N for the rest', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final a = await _import(tester, provider, _sushiLesson('PR527 Eating out'));
    final b = await _import(tester, provider, _sushiLesson('PR527 Food'));
    final c = await _import(tester, provider, _sushiLesson('PR527 Sushi bar'));
    await _openEditor(tester, provider, a, _sushi(a));
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // The test font draws letters wide: only the first chip fits.
    expect(_chip(a), findsOneWidget);
    expect(_chip(b), findsNothing);
    expect(_chip(c), findsNothing);
    final more = find.byKey(const ValueKey('more-lessons-2')).hitTestable();
    expect(more, findsOneWidget);
    expect(find.text('+2'), findsWidgets);
    // One line.
    final row = tester.getRect(_lessonsRow);
    expect(row.height, lessThan(60));
    expect(tester.getRect(more).right, lessThanOrEqualTo(row.right));

    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('open-lesson-item-${b.id}')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('open-lesson-item-${c.id}')));
    await tester.pumpAndSettle();

    expect(find.byType(VocabEditDialog), findsNothing);
    expect(find.byType(LessonDetailView), findsOneWidget);
    expect(find.text('PR527 Sushi bar'), findsOneWidget);
    await tester.pump(LessonDetailView.focusHighlight);
  });

  group('lesson chips fit on one line', () {
    const longTitle =
        'PR527 A lesson with a very long title that cannot fit on one line';

    Future<void> openAt(WidgetTester tester, Size size, double scale) async {
      final provider = await loadedProvider(tester);
      final a = await _import(tester, provider, _sushiLesson(longTitle));
      await _import(tester, provider, _sushiLesson('PR527 B'));
      await _openEditor(tester, provider, a, _sushi(a));
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
    }

    for (final (name, size, scale) in [
      ('a phone with large text', const Size(360, 640), 1.3),
      ('the foldable unfolded', const Size(750, 832), 1.0),
      ('the foldable on its side', const Size(832, 750), 1.0),
      ('a desktop window', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('on $name', (tester) async {
        await openAt(tester, size, scale);

        expect(tester.takeException(), isNull);
        expect(_lessonsRow, findsOneWidget);
        final row = tester.getRect(_lessonsRow);
        final shown = find
            .descendant(
              of: _lessonsRow,
              matching: find.byWidgetPredicate(
                (w) => w is ActionChip || w is Chip,
              ),
            )
            .hitTestable();
        expect(shown, findsWidgets);
        for (final chip in shown.evaluate()) {
          final rect = tester.getRect(find.byWidget(chip.widget));
          expect(rect.left, greaterThanOrEqualTo(row.left));
          expect(rect.right, lessThanOrEqualTo(row.right));
          // All on the row's one line.
          expect(rect.top, greaterThanOrEqualTo(row.top));
          expect(rect.bottom, lessThanOrEqualTo(row.bottom));
        }
        expect(row.height, lessThan(60 * scale));
        // The long title is cut short rather than overflowing.
        final title = tester.renderObject<RenderParagraph>(
          find.text(longTitle),
        );
        expect(title.size.width, lessThanOrEqualTo(row.width));
      });
    }
  });
}
