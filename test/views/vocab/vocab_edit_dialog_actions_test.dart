import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/ai_discussion_message.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/ai_discussion_search.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// What the word editor shares with a lesson's word list: Reset SRS and
/// Delete in its ⋮ menu, each card's state, Unsuspend, and the character
/// zoom.
void main() {
  setUpAppHarness();

  /// A saved Japanese word in kanji whose word card is a suspended leech.
  ({Lesson lesson, VocabItem vocab}) addSushi(AppProvider provider) {
    final vocab = VocabItem(
      targetWord: '寿司',
      reading: 'すし',
      translation: 'sushi',
      pos: 'nouns',
      cardTargetToNative: SrsCard(
        direction: CardDirection.targetToNative,
        status: SrsStatus.review,
        interval: 3,
        lapses: 9,
        isSuspended: true,
      ),
      cardNativeToTarget: SrsCard(direction: CardDirection.nativeToTarget),
    );
    final lesson = Lesson(
      title: 'Japanese',
      targetLanguage: 'ja',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    return (lesson: lesson, vocab: vocab);
  }

  Future<void> open(
    WidgetTester tester,
    VocabItem vocab,
    String lessonId, {
    bool inStudySession = false,
  }) async {
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lessonId,
        inStudySession: inStudySession,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
  }

  testWidgets('Reset SRS… asks, then returns both cards to New', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await open(tester, vocab, lesson.id);

    await openMenu(tester);
    await tester.tap(find.text('Reset SRS…'));
    await tester.pumpAndSettle();
    expect(find.text('Reset SRS for "寿司"?'), findsOneWidget);
    await tester.tap(find.text('Reset vocabulary'));
    await tester.pumpAndSettle();

    expect(vocab.cardTargetToNative.status, SrsStatus.isNew);
    expect(vocab.cardTargetToNative.lapses, 0);
    expect(find.text('Reset SRS progress for "寿司".'), findsOneWidget);
    // The editor stays open on the word.
    expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
  });

  testWidgets('Delete… asks, removes the word and closes the editor', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await open(tester, vocab, lesson.id);
    // Unsaved edits don't hold up the delete.
    await tester.enterText(find.widgetWithText(TextField, 'English *'), 'x');

    await openMenu(tester);
    await tester.tap(find.text('Delete…'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(lesson.vocabularies, [vocab]);

    await openMenu(tester);
    await tester.tap(find.text('Delete…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete vocabulary'));
    await tester.pumpAndSettle();

    expect(lesson.vocabularies, isEmpty);
    expect(find.byType(VocabEditDialog), findsNothing);
    expect(vocab.translation, 'sushi');
  });

  // The phone, the foldable unfolded and on its side, and a desktop window.
  for (final size in const [
    Size(360, 640),
    Size(750, 832),
    Size(832, 750),
    Size(1440, 900),
  ]) {
    for (final keep in [false, true]) {
      // With [keep], both boxes are tapped: the sentences stay, the chat goes.
      testWidgets('Delete… by default removes the sentences only the word '
          'used and keeps its chat${keep ? ', and the reverse when tapped' : ''}'
          ', at ${size.width.toInt()} dp', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final provider = await pumpApp(tester);
        final (:lesson, :vocab) = addSushi(provider);
        final sentence = Sentence(
          targetText: '寿司を食べます。',
          translationText: 'I eat sushi.',
          lessonId: lesson.id,
        );
        await tester.runAsync(() => provider.addSentenceToPool(sentence));
        vocab.sentenceIds.add(sentence.id);
        await tester.runAsync(
          () => provider.addAiDiscussionMessage(
            AiDiscussionIds.forVocab(vocab.id),
            const AiDiscussionMessage(role: 'user', content: 'Why?'),
          ),
        );
        await open(tester, vocab, lesson.id);

        await openMenu(tester);
        await tester.tap(find.text('Delete…'));
        await tester.pumpAndSettle();

        final box = find.text('1 sentence used only by this word');
        await tester.ensureVisible(box);
        await tester.pumpAndSettle();
        final chatBox = find.text('1 AI chat about this word');
        expect(
          tester
              .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
              .map((tile) => tile.value),
          [true, false],
        );
        expect(
          find.textContaining('other lessons keep their progress'),
          findsOneWidget,
        );
        expect(
          find.textContaining('come back if you import the word again'),
          findsOneWidget,
        );
        for (final text in [box, chatBox]) {
          expect(
            tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
          );
        }
        expect(tester.takeException(), isNull);
        if (keep) {
          await tester.tap(box);
          await tester.ensureVisible(chatBox);
          await tester.pumpAndSettle();
          await tester.tap(chatBox);
          await tester.pump();
        }
        await tester.runAsync(() async {
          await tester.tap(find.text('Delete vocabulary'));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();

        expect(lesson.vocabularies, isEmpty);
        expect(provider.sentences, keep ? [sentence] : isEmpty);
        expect(provider.aiDiscussions, hasLength(keep ? 0 : 1));
      });
    }
  }

  testWidgets('a study session gets no Reset SRS, Delete or Ask AI', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await open(tester, vocab, lesson.id, inStudySession: true);

    await openMenu(tester);
    expect(find.text('Copy as new word'), findsOneWidget);
    expect(find.text('Reset SRS…'), findsNothing);
    expect(find.text('Delete…'), findsNothing);
    // The session's own Ask AI opens the chat, with the card's sentence.
    expect(find.text('Ask AI'), findsNothing);
  });

  testWidgets('each card shows its state, and a suspended one unsuspends', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await open(tester, vocab, lesson.id);

    final status = find.byKey(
      const ValueKey('card-status-targetToNative'),
      skipOffstage: false,
    );
    // Its 9 lapses are from before Agains were kept: 8 of them count.
    expect(tester.widget<Text>(status).data, 'Suspended · Again 8 of last 8');
    expect(
      tester
          .widget<Text>(
            find.byKey(
              const ValueKey('card-status-nativeToTarget'),
              skipOffstage: false,
            ),
          )
          .data,
      'New',
    );
    expect(
      find.byKey(const ValueKey('unsuspend-nativeToTarget')),
      findsNothing,
    );

    final unsuspend = find.byKey(const ValueKey('unsuspend-targetToNative'));
    await tester.ensureVisible(unsuspend);
    await tester.tap(unsuspend);
    await tester.pumpAndSettle();

    // At once, not on Save.
    expect(vocab.cardTargetToNative.isSuspended, isFalse);
    expect(unsuspend, findsNothing);
    expect(tester.widget<Text>(status).data, isNot(contains('Suspended')));
  });

  testWidgets('a card shows its recent Agains, not its total (#565)', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    vocab.cardTargetToNative
      ..setStudyState(enabled: true, suspended: false)
      ..againHistory = '01';
    await open(tester, vocab, lesson.id);

    final status = find.byKey(
      const ValueKey('card-status-targetToNative'),
      skipOffstage: false,
    );
    expect(tester.widget<Text>(status).data, 'Due · Again 1 of last 2');
  });

  testWidgets('a word being added shows no card state or menu', (tester) async {
    final provider = await pumpApp(tester);
    final (:lesson, vocab: _) = addSushi(provider);
    await tester.pumpAndSettle();
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        VocabItem(targetWord: '', translation: '', pos: ''),
        lessonId: lesson.id,
        isNew: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('More word actions'), findsNothing);
    expect(find.byKey(const ValueKey('vocab-zoom-word')), findsNothing);
  });

  testWidgets('tapping the word in the title opens the character zoom', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final (:lesson, :vocab) = addSushi(provider);
    await open(tester, vocab, lesson.id);

    await tester.tap(find.byKey(const ValueKey('vocab-zoom-word')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('character-zoom')), findsOneWidget);
  });

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('fold', const Size(750, 832)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('the card states and Unsuspend fit on a $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final provider = await pumpApp(tester);
      final (:lesson, :vocab) = addSushi(provider);
      await open(tester, vocab, lesson.id);

      final unsuspend = find.byKey(const ValueKey('unsuspend-targetToNative'));
      await tester.ensureVisible(unsuspend);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(unsuspend);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(size.width));
      final status = tester.renderObject<RenderParagraph>(
        find.byKey(const ValueKey('card-status-targetToNative')),
      );
      expect(status.didExceedMaxLines, isFalse);
    });
  }
}
