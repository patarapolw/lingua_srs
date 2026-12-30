import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/lesson/lesson_regroup.dart';
import 'package:lingua_srs/widgets/lesson/regroup_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// The lessons of [words] per tier, in as many lessons as they need.
  List<RegroupLesson> planOf(Map<RegroupTier, int> words, String? pieces) {
    final tierOf = <String, RegroupTier>{};
    final items = <VocabItem>[];
    for (final MapEntry(key: tier, value: count) in words.entries) {
      for (var i = 0; i < count; i++) {
        final id = '${tier.key}-$i';
        tierOf[id] = tier;
        items.add(
          VocabItem(id: id, targetWord: id, translation: id, pos: 'noun'),
        );
      }
    }
    return LessonRegroup.plan(
      items,
      piecesOf: (word) => switch (tierOf[word.id]!) {
        RegroupTier.ready => {'a'},
        RegroupTier.someKnown => {'a', 'b'},
        _ => {'b'},
      },
      known: {'a'},
      sentencePiecesOf: (_) => const [],
      isReviewed: (word) => tierOf[word.id] == RegroupTier.reviewed,
      isInSeenSentence: (word) => tierOf[word.id] == RegroupTier.seen,
      useOf: (_) => 0,
      piecesName: pieces,
    );
  }

  final chinese = planOf({
    RegroupTier.reviewed: 855,
    RegroupTier.seen: 437,
    RegroupTier.ready: 900,
    RegroupTier.someKnown: 2100,
    RegroupTier.newPieces: 1347,
  }, 'characters');
  final korean = planOf({
    RegroupTier.reviewed: 120,
    RegroupTier.seen: 442,
    RegroupTier.newPieces: 250,
  }, null);

  Future<void> show(
    WidgetTester tester,
    Size size,
    double textScale, {
    required List<RegroupLesson> plan,
    required String? piecesName,
    int lessonsWithText = 9,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showRegroupDialog(
              context,
              folderPath: const ['Words'],
              plan: plan,
              lessonCount: 9,
              lessonsWithText: lessonsWithText,
              piecesName: piecesName,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  const warning = 'The text of the lessons is not kept.';

  for (final (name, size, textScale) in [
    ('phone with large text', const Size(360, 640), 1.3),
    // Its text about as wide as a phone draws it.
    ('phone on its side', const Size(640, 360), 0.5),
    ('foldable unfolded', const Size(750, 832), 1.3),
    ('desktop', const Size(1440, 900), 1.0),
  ]) {
    for (final (language, plan, piecesName) in [
      ('with characters', chinese, 'characters'),
      ('without characters', korean, null),
    ]) {
      testWidgets('$name, $language: the warning and the buttons show, and '
          'the rest scrolls to', (tester) async {
        await show(tester, size, textScale, plan: plan, piecesName: piecesName);

        expect(tester.takeException(), isNull);
        final screen = Offset.zero & size;
        final warningRect = tester.getRect(find.text(warning));
        for (final button in [
          find.widgetWithText(TextButton, 'Cancel'),
          find.widgetWithText(
            FilledButton,
            'Regroup into ${plan.length} lessons',
          ),
        ]) {
          final rect = tester.getRect(button);
          expect(screen.expandToInclude(rect), screen);
          expect(warningRect.bottom, lessThanOrEqualTo(rect.top));
          expect(button.hitTestable(), findsOneWidget);
        }
        expect(screen.expandToInclude(warningRect), screen);
        // Not under the text that scrolls.
        expect(find.text(warning).hitTestable(), findsOneWidget);
        // Some of the text that scrolls shows too.
        final scroll = tester.getRect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(scroll.height, greaterThan(80));
        expect(scroll.bottom, lessThanOrEqualTo(warningRect.top));

        final last = find.textContaining(
          piecesName == null ? 'New: ' : 'New characters: ',
        );
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(last.hitTestable(), findsOneWidget);
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(RichText),
          ),
        )) {
          expect(paragraph.didExceedMaxLines, isFalse);
        }
      });
    }
  }

  testWidgets('says what the tiers are, each on one line however many '
      'lessons it has', (tester) async {
    List<String> lines() => [
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(RichText),
        ),
      ))
        paragraph.text.toPlainText(),
    ];

    await show(
      tester,
      const Size(1440, 900),
      1,
      plan: chinese,
      piecesName: 'characters',
      lessonsWithText: 2,
    );
    expect(lines(), [
      'Regroup words in "Words"?',
      'Sorts the 5639 words of 9 lessons into lessons of 20 to 100 words: '
          'reviewed words, then new words in sentences you have seen on '
          'review cards, then the rest by the characters you know. Progress '
          'stays with each word. Regroup again later to sort by what you '
          'have seen and know then.',
      'Reviewed: 855 words in 9 lessons',
      'Seen: 437 words in 5 lessons',
      'Ready: 900 words in 9 lessons',
      'Some known: 2100 words in 21 lessons',
      'New characters: 1347 words in 14 lessons',
      'The text of 2 lessons is not kept.',
      'Cancel',
      'Regroup into 58 lessons',
    ]);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await show(
      tester,
      const Size(1440, 900),
      1,
      plan: korean,
      piecesName: null,
      lessonsWithText: 0,
    );
    expect(lines(), [
      'Regroup words in "Words"?',
      'Sorts the 812 words of 9 lessons into lessons of 20 to 100 words: '
          'reviewed words, then new words in sentences you have seen on '
          'review cards, then the rest. Progress stays with each word. '
          'Regroup again later to sort by what you have seen then.',
      'Reviewed: 120 words in 2 lessons',
      'Seen: 442 words in 5 lessons',
      'New: 250 words in 3 lessons',
      'Cancel',
      'Regroup into 10 lessons',
    ]);
  });
}
