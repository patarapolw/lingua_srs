import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  /// A lesson with 寿司, new, and すし, reviewed and not due: the review
  /// opens on 寿司 alone.
  Future<(AppProvider, VocabItem, VocabItem)> openNewWord(
    WidgetTester tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml(
        lessonOfWords('L', 'ja', {
          'nouns': [('寿司', 'すし', 'sushi'), ('すし', '', 'sushi (kana)')],
        }),
      ),
    ))!;
    final newWord = lesson.vocabularies.firstWhere((v) => v.targetWord == '寿司');
    final reviewed = lesson.vocabularies.firstWhere(
      (v) => v.targetWord == 'すし',
    );
    final now = DateTime.now();
    reviewed.cardTargetToNative
      ..status = SrsStatus.review
      ..repetitions = 3
      ..interval = 10
      ..introducedAt = now.subtract(const Duration(days: 30))
      ..lastReviewed = now.subtract(const Duration(days: 10))
      ..dueDate = now.add(const Duration(days: 10));
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await tester.pumpAndSettle();
    expect(find.textContaining('(1/1)'), findsOneWidget);
    return (provider, newWord, reviewed);
  }

  /// Merges [absorbed] into [survivor] while the card's editor is open, as
  /// the editor's merge does, and closes the editor. Returns the merge.
  Future<VocabMergeRecord> mergeFromEditor(
    WidgetTester tester,
    AppProvider provider, {
    required VocabItem survivor,
    required VocabItem absorbed,
  }) async {
    await tester.tap(find.byTooltip('Edit card'));
    await tester.pumpAndSettle();
    final record = await tester.runAsync(
      () => provider.mergeVocab(
        survivorId: survivor.id,
        absorbedIds: [absorbed.id],
      ),
    );
    Navigator.of(tester.element(find.byType(VocabEditDialog))).pop();
    await tester.pumpAndSettle();
    return record!;
  }

  /// Undoes [record], as the snack bar's Undo does, with the review open.
  Future<void> undoMerge(
    WidgetTester tester,
    AppProvider provider,
    VocabMergeRecord record,
  ) async {
    await tester.runAsync(() => provider.undoMerge(record.id));
    await tester.pumpAndSettle();
  }

  Future<void> settleSave(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  group('Merging the word on screen in Edit card', () {
    testWidgets('into a reviewed word studies it as reviewed, not new', (
      tester,
    ) async {
      final (provider, newWord, reviewed) = await openNewWord(tester);
      final oldCard = newWord.cardTargetToNative;
      final reviewedCard = reviewed.cardTargetToNative;

      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
      // A new card's first review offers only Again and Good.
      expect(find.text('Hard'), findsNothing);

      await mergeFromEditor(
        tester,
        provider,
        survivor: reviewed,
        absorbed: newWord,
      );

      expect(find.textContaining('(1/1)'), findsOneWidget);
      expect(find.text('Hard'), findsOneWidget);
      expect(find.text('Easy'), findsOneWidget);

      await tester.tap(find.textContaining('Good'));
      await settleSave(tester);

      expect(reviewedCard.repetitions, 4);
      expect(reviewedCard.status, SrsStatus.review);
      expect(oldCard.status, SrsStatus.isNew);
      expect(oldCard.repetitions, 0);
    });

    testWidgets('keeps one copy of a card ahead twice', (tester) async {
      final (provider, newWord, reviewed) = await openNewWord(tester);
      // すし is due too: both words are in the review.
      reviewed.cardTargetToNative.dueDate = DateTime.now().subtract(
        const Duration(days: 1),
      );
      await pumpWith(
        tester,
        provider,
        StudyView(key: UniqueKey(), lessonId: provider.lessons.single.id),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('(1/2)'), findsOneWidget);
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();

      await mergeFromEditor(
        tester,
        provider,
        survivor: reviewed,
        absorbed: newWord,
      );

      // Both words now share one card, studied once.
      expect(find.textContaining('(1/1)'), findsOneWidget);
    });
  });

  group('Undo of a merge made in a review', () {
    testWidgets('studies the word on screen as new again', (tester) async {
      final (provider, newWord, reviewed) = await openNewWord(tester);
      final reviewedCard = reviewed.cardTargetToNative;
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
      final record = await mergeFromEditor(
        tester,
        provider,
        survivor: reviewed,
        absorbed: newWord,
      );
      expect(find.text('Hard'), findsOneWidget);

      await undoMerge(tester, provider, record);

      expect(find.textContaining('(1/1)'), findsOneWidget);
      expect(find.text('Hard'), findsNothing);
      await tester.tap(find.textContaining('Good'));
      await settleSave(tester);
      // Undo gives the word its own card back as a copy of how it was.
      expect(newWord.cardTargetToNative.repetitions, 1);
      expect(reviewedCard.repetitions, 3);
    });

    testWidgets('brings back the copy dropped as a duplicate', (tester) async {
      final (provider, newWord, reviewed) = await openNewWord(tester);
      reviewed.cardTargetToNative.dueDate = DateTime.now().subtract(
        const Duration(days: 1),
      );
      await pumpWith(
        tester,
        provider,
        StudyView(key: UniqueKey(), lessonId: provider.lessons.single.id),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
      final record = await mergeFromEditor(
        tester,
        provider,
        survivor: reviewed,
        absorbed: newWord,
      );
      expect(find.textContaining('(1/1)'), findsOneWidget);

      await undoMerge(tester, provider, record);

      expect(find.textContaining('(1/2)'), findsOneWidget);
      // Each word is studied with its own card again.
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.textContaining('Good'));
        await settleSave(tester);
        if (i == 0) {
          await tester.tap(find.textContaining('Show Answer'));
          await tester.pumpAndSettle();
        }
      }
      expect(newWord.cardTargetToNative.repetitions, 1);
      expect(reviewed.cardTargetToNative.repetitions, 4);
    });
  });
}
