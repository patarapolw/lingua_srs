import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/widgets/answer_workspace.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../support/app_harness.dart';

/// A Mandarin reading card's typed pinyin, checked: the tone-marked preview
/// under the answer box, Right or Wrong on the back with the wrong
/// syllables marked, and Again suggested, and pressed by Enter, after a
/// wrong one.
void main() {
  setUpAppHarness();

  /// A Chinese lesson with one word, [word] read [pinyin], whose only card
  /// on is its reading card from the word, studied.
  Future<VocabItem> openPinyin(
    WidgetTester tester, {
    String word = '学生',
    String pinyin = 'xuésheng',
    Size size = const Size(1200, 2400),
    double textScale = 1.0,
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: zh-CN
meaning: en
title: Words
vocabulary:
  nouns:
    - target: $word
      pinyin: "$pinyin"
      meaning: student
      cards: reading
      examples:
        - target: 他是**$word**。
          meaning: He is a student.
'''),
    ))!;
    final vocab = only(lesson);
    vocab.cardTargetToNative.isEnabled = false;
    vocab.cardNativeToTarget.isEnabled = false;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: MaterialApp(
          // The window's own metrics (the keyboard's inset among them),
          // with the text scaled.
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: StudyView(lessonId: lesson.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return vocab;
  }

  /// Types [text] in the answer box and turns the card over with Enter.
  Future<void> answer(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('answer-text')), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  String checkedText(WidgetTester tester) => tester
      .widget<RichText>(
        find.descendant(
          of: find.byKey(const ValueKey('typed-checked')),
          matching: find.byType(RichText),
        ),
      )
      .text
      .toPlainText();

  /// The flex of the rating button with [key]: 2 for the suggested one.
  int flexOf(WidgetTester tester, String key) => tester
      .widget<Expanded>(
        find
            .ancestor(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(Expanded),
            )
            .first,
      )
      .flex;

  testWidgets('tone numbers show as tone marks under the box as they are '
      'typed', (tester) async {
    await openPinyin(tester);

    await tester.enterText(find.byKey(const ValueKey('answer-text')), 'xue');
    await tester.pump();
    expect(find.byKey(const ValueKey('answer-preview')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('answer-text')),
      'xue2sheng',
    );
    await tester.pump();
    expect(find.text('xuésheng'), findsOneWidget);
  });

  testWidgets('a right answer: Right on the back, and Enter gives Good', (
    tester,
  ) async {
    final vocab = await openPinyin(tester);
    await answer(tester, 'xue2sheng5');

    expect(find.textContaining('Right'), findsOneWidget);
    expect(checkedText(tester), 'xuésheng');
    expect(flexOf(tester, 'rate-good'), 2);
    expect(flexOf(tester, 'rate-again'), 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final card = vocab.cardOf(CardDirection.wordToReading)!;
    expect(card.lastRating, SrsRating.good);
  });

  testWidgets('a wrong answer: Wrong on the back with the wrong syllable '
      'marked, Again suggested, and Enter gives Again', (tester) async {
    final vocab = await openPinyin(tester);
    await answer(tester, 'xue2sheng1');

    expect(find.textContaining('Wrong'), findsOneWidget);
    expect(checkedText(tester), 'xuéshēng');
    // Said in the answer box, not on a line of its own.
    for (final key in ['typed-verdict', 'typed-checked']) {
      expect(
        find.descendant(
          of: find.byType(AnswerWorkspace),
          matching: find.byKey(ValueKey(key)),
        ),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('typed-answer')), findsNothing);
    final spans = <TextSpan>[];
    tester
        .widget<RichText>(
          find.descendant(
            of: find.byKey(const ValueKey('typed-checked')),
            matching: find.byType(RichText),
          ),
        )
        .text
        .visitChildren((span) {
          if (span is TextSpan && span.text != null) spans.add(span);
          return true;
        });
    expect(spans.map((span) => span.text), ['xué', 'shēng']);
    expect(spans.first.style?.decoration, isNull);
    expect(spans.last.style?.decoration, TextDecoration.underline);
    expect(flexOf(tester, 'rate-again'), 2);
    expect(flexOf(tester, 'rate-good'), 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final card = vocab.cardOf(CardDirection.wordToReading)!;
    expect(card.lastRating, SrsRating.again);
  });

  testWidgets('a wrong answer can still be graded Good with its button', (
    tester,
  ) async {
    final vocab = await openPinyin(tester);
    await answer(tester, 'xue3sheng');

    await tester.tap(find.byKey(const ValueKey('rate-good')));
    await tester.pumpAndSettle();
    expect(
      vocab.cardOf(CardDirection.wordToReading)!.lastRating,
      SrsRating.good,
    );
  });

  testWidgets('a reading with alternatives takes any one of them', (
    tester,
  ) async {
    await openPinyin(tester, word: '誰', pinyin: 'shéi / shuí');
    await answer(tester, 'shui2');

    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('nothing typed: no check, and Enter gives Good', (tester) async {
    final vocab = await openPinyin(tester);
    await tester.tap(find.text('Show Answer'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('typed-answer')), findsNothing);
    expect(flexOf(tester, 'rate-good'), 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      vocab.cardOf(CardDirection.wordToReading)!.lastRating,
      SrsRating.good,
    );
  });

  for (final textScale in [1.0, 1.6]) {
    testWidgets('Right or Wrong moves nothing above the field on a phone '
        '(text ×$textScale)', (tester) async {
      await openPinyin(
        tester,
        size: const Size(360, 640),
        textScale: textScale,
      );
      final field = find.byKey(const ValueKey('answer-text'));
      // From the box's title to its field.
      double gap() =>
          tester.getTopLeft(field).dy -
          tester.getTopLeft(find.byKey(const ValueKey('answer-title'))).dy;
      await tester.enterText(field, 'xue3sheng');
      await tester.pump();
      final before = gap();

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      expect(find.textContaining('Wrong'), findsOneWidget);
      expect(gap(), closeTo(before, 0.01));
      // The verdict is under the field.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('typed-verdict'))).dy,
        greaterThan(tester.getBottomLeft(field).dy),
      );
    });
  }

  testWidgets('with a phone keyboard up, the focused answer box is shown '
      'in full, front and back', (tester) async {
    await openPinyin(tester, size: const Size(360, 640));
    const keyboard = 280.0;
    // The box, from its title to the line under its field, between the app
    // bar and the keyboard.
    void expectInFull() {
      final box = tester.getRect(find.byType(AnswerWorkspace));
      expect(box.top, greaterThanOrEqualTo(kToolbarHeight));
      expect(box.bottom, lessThanOrEqualTo(640 - keyboard));
    }

    final field = find.byKey(const ValueKey('answer-text'));
    await tester.tap(field);
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'xue3sheng');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('answer-preview')), findsOneWidget);
    expectInFull();

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // Focused again on the back, to change what was typed.
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('typed-verdict')), findsOneWidget);
    expectInFull();
  });

  /// Whether the answer box's field has the keyboard's focus.
  bool fieldFocused(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

  testWidgets('on the back, clearing what was typed keeps the box and its '
      'focus', (tester) async {
    await openPinyin(tester, size: const Size(360, 640));
    await answer(tester, 'xue3sheng');
    final field = find.byKey(const ValueKey('answer-text'));
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(fieldFocused(tester), isTrue);

    await tester.tap(find.byTooltip('Clear typed answer'));
    await tester.pumpAndSettle();
    expect(field, findsOneWidget);
    expect(fieldFocused(tester), isTrue);
    expect(find.byKey(const ValueKey('typed-verdict')), findsNothing);
    // Nothing typed: Enter's grade is Good again.
    expect(flexOf(tester, 'rate-good'), 2);
  });

  testWidgets('on the back, the first character typed in an empty box '
      'keeps its focus', (tester) async {
    await openPinyin(tester, size: const Size(360, 640));
    await tester.ensureVisible(find.text('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show Answer'));
    await tester.pumpAndSettle();
    expect(find.text('BACK'), findsOneWidget);
    // Nothing was typed on the front: the box is closed, under the meaning.
    await tester.ensureVisible(find.text('Your answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your answer'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('answer-text'));
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(fieldFocused(tester), isTrue);

    await tester.enterText(field, 'x');
    await tester.pumpAndSettle();
    expect(find.textContaining('Wrong'), findsOneWidget);
    expect(fieldFocused(tester), isTrue);
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    expect(fieldFocused(tester), isTrue);
  });

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('foldable', const Size(750, 832)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('a wrong answer fits a $name with large text', (tester) async {
      await openPinyin(
        tester,
        word: '图书馆',
        pinyin: 'túshūguǎn',
        size: size,
        textScale: 1.6,
      );
      await answer(tester, 'tu2shu1guan2, tu2shu1guan3');
      expect(find.textContaining('Wrong'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
