import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/vocab/split_undo.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

const _lesson = '''
---
target: zh-CN
vocabulary:
  verbs:
    - zh: 行
      pinyin: xing2
      en: to walk; to go
      examples:
        - zh: 我们**行**走了很久。
          en: We **walked** for a long time.
        - zh: 我在银**行**工作。
          en: I work at a bank.
---
# Split senses
''';

void main() {
  setUpAppHarness();

  /// A provider with 行 xíng, and 行 háng split off it with an example of
  /// its own: [meanings] gives more words split off it, one each.
  Future<(AppProvider, Lesson, VocabItem, List<VocabItem>)> withSplits(
    WidgetTester tester, {
    List<String> meanings = const ['row; firm'],
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(_lesson)))!;
    final xing = lesson.vocabularies.single;
    final added = <VocabItem>[];
    for (final meaning in meanings) {
      await tester.runAsync(() async {
        final example = await provider.addSentenceToPool(
          Sentence(targetText: '$meaning。', translationText: meaning),
        );
        final word = xing.copyAsNewWord()
          ..translation = meaning
          ..reading = 'hang2'
          ..sentenceIds = [example.id];
        await provider.addVocabToLesson(lesson.id, word);
        await provider.recordSplit(
          original: xing,
          word: word,
          lessonId: lesson.id,
          addedSentenceIds: [example.id],
        );
        added.add(word);
      });
    }
    return (provider, lesson, xing, added);
  }

  Future<void> openMenu(
    WidgetTester tester,
    AppProvider provider,
    Lesson lesson,
    VocabItem vocab,
  ) async {
    await pumpWith(
      tester,
      provider,
      opener(
        (context) => VocabEditDialog.show(context, vocab, lessonId: lesson.id),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
  }

  Finder undoItem() =>
      find.widgetWithText(PopupMenuItem<String>, 'Undo split…');

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a word never split has no Undo split', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(_lesson)))!;
    await openMenu(tester, provider, lesson, lesson.vocabularies.single);
    expect(find.text('Copy as new word'), findsOneWidget);
    expect(undoItem(), findsNothing);
  });

  testWidgets('the word split from: Undo split asks, then removes the new '
      'word and keeps the editor open', (tester) async {
    final (provider, lesson, xing, [hang]) = await withSplits(tester);
    final added = provider.splitHistory.single.addedSentenceIds.single;
    await openMenu(tester, provider, lesson, xing);
    expect(undoItem(), findsOneWidget);
    expect(
      find.text('行 (xing2) — to walk; to go → 行 (hang2) — row; firm'),
      findsOneWidget,
    );

    await tester.tap(undoItem());
    await tester.pumpAndSettle();
    expect(find.byType(SplitUndoDialog), findsOneWidget);
    expect(find.text('Remove "行"?'), findsOneWidget);
    expect(find.textContaining('It has no reviews yet.'), findsOneWidget);
    expect(
      find.textContaining('1 example added with it leaves'),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(SplitUndoDialog),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(lesson.vocabularies, [xing, hang]);

    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    await tester.tap(undoItem());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Undo split'));
    await settle(tester);

    expect(lesson.vocabularies, [xing]);
    expect(provider.splitHistory, isEmpty);
    expect(provider.getSentenceById(added), isNull);
    expect(find.byType(VocabEditDialog), findsOneWidget);
    expect(find.text('Removed "行", split off "行".'), findsOneWidget);
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    expect(undoItem(), findsNothing);
  });

  testWidgets('the new word: Undo split closes its editor', (tester) async {
    final (provider, lesson, xing, [hang]) = await withSplits(tester);
    await openMenu(tester, provider, lesson, hang);
    await tester.tap(undoItem());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Undo split'));
    await settle(tester);

    expect(lesson.vocabularies, [xing]);
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(find.text('Removed "行", split off "行".'), findsOneWidget);
  });

  testWidgets('several splits: pick the one to undo', (tester) async {
    final (provider, lesson, xing, [row, firm]) = await withSplits(
      tester,
      meanings: ['row', 'firm'],
    );
    await openMenu(tester, provider, lesson, xing);
    await tester.tap(undoItem());
    await tester.pumpAndSettle();

    expect(find.byType(SplitPickerDialog), findsOneWidget);
    // Newest first.
    final options = tester
        .widgetList<SimpleDialogOption>(find.byType(SimpleDialogOption))
        .map((option) => (option.child! as Text).data)
        .toList();
    expect(options, [
      '行 (xing2) — to walk; to go → 行 (hang2) — firm',
      '行 (xing2) — to walk; to go → 行 (hang2) — row',
    ]);
    await tester.tap(find.text(options.last!));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Undo split'));
    await settle(tester);

    expect(lesson.vocabularies, [xing, firm]);
    expect(provider.isSplitPair(xing.id, row.id), isFalse);
    expect(provider.isSplitPair(xing.id, firm.id), isTrue);
  });

  group('the confirm dialog says what goes', () {
    final record = VocabSplitRecord(
      id: 's',
      createdAt: DateTime.utc(2026),
      source: VocabSplitRecord.sourceAi,
      originalId: 'xing',
      original: const SplitSense(word: '行', meaning: 'to walk'),
      newId: 'hang',
      lessonId: 'l',
      saved: const SplitSense(word: '行', meaning: 'row', reading: 'hang2'),
    );

    test('reviews, edits and examples', () {
      expect(
        SplitUndoDialog.consequences(
          record,
          const VocabSplitUndoPreview(
            found: true,
            reviews: 4,
            edited: true,
            examplesRemoved: 2,
            examplesKept: 1,
          ),
        ),
        [
          'Its progress (4 reviews) is lost.',
          'It was edited since the split; the edits go too.',
          '2 examples added with it leave the Sentence Pool.',
          '1 example it got since stays in the Sentence Pool.',
          '"行" keeps its meaning and examples.',
        ],
      );
    });

    test('examples moved off the original go back to it', () {
      final updated = record.withOriginalUpdate(
        const SplitOriginalUpdate(
          before: SplitSense(word: '行', meaning: 'to walk; row'),
          after: SplitSense(word: '行', meaning: 'to walk'),
          movedSentenceIds: ['a', 'b'],
        ),
      );
      expect(
        SplitUndoDialog.consequences(
          updated,
          const VocabSplitUndoPreview(
            found: true,
            reviews: 0,
            edited: false,
            examplesRemoved: 0,
            examplesKept: 0,
            examplesReturned: 2,
          ),
        ),
        [
          'It has no reviews yet.',
          '2 examples moved to it go back to "行".',
          '"行" gets back its meaning and reading from before the split, '
              'unless edited since.',
        ],
      );
    });

    test('a word just split: no reviews, nothing more', () {
      expect(
        SplitUndoDialog.consequences(
          record,
          const VocabSplitUndoPreview(
            found: true,
            reviews: 0,
            edited: false,
            examplesRemoved: 0,
            examplesKept: 0,
          ),
        ),
        ['It has no reviews yet.', '"行" keeps its meaning and examples.'],
      );
    });

    const preview = VocabSplitUndoPreview(
      found: true,
      reviews: 12,
      edited: true,
      examplesRemoved: 3,
      examplesKept: 2,
    );
    final long = VocabSplitRecord.fromJson({
      ...record.toJson(),
      'saved': const SplitSense(
        word: '行',
        meaning: 'row; line; profession; firm, a long gloss to wrap',
        reading: 'hang2',
      ).toJson(),
    });

    for (final (name, size, scale) in [
      ('a phone with large text', const Size(360, 640), 1.3),
      ('the foldable unfolded', const Size(750, 832), 1.0),
      ('a desktop window', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('fits $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openDialog(
          tester,
          () => SplitUndoDialog(record: long, preview: preview),
          (_) {},
        );

        expect(tester.takeException(), isNull);
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(SplitUndoDialog),
            matching: find.byType(RichText),
          ),
        )) {
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        final undo = find.widgetWithText(FilledButton, 'Undo split');
        final rect = tester.getRect(undo);
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        // Not stretched across a wide window.
        expect(
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(SplitUndoDialog),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .width,
          lessThanOrEqualTo(560),
        );
      });
    }
  });
}
