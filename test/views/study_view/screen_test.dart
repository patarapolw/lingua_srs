import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  group('Study progress label', () {
    Future<Lesson> openStudy(
      WidgetTester tester, {
      required bool mistakes,
    }) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'Progress',
        'nouns',
        '배',
        'pear',
        language: 'ko',
      );
      final vocab = only(lesson);
      vocab.cardNativeToTarget.isEnabled = false;
      final card = vocab.cardTargetToNative;
      card.status = SrsStatus.learning;
      card.lastRating = SrsRating.again;
      card.lastMistakeDate = DateTime.now();
      card.lastReviewed = DateTime.now();
      await pumpWith(
        tester,
        provider,
        StudyView(
          lessonId: lesson.id,
          cramMode: mistakes ? null : CramMode.practice,
          recentMistakesOnly: mistakes,
        ),
      );
      return lesson;
    }

    // Test fonts (Ahem) draw every glyph one em wide, about twice as wide as
    // a real font, so halve the text scale to get realistic text widths.
    Future<void> useWidth(WidgetTester tester, double width) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
    }

    // Nothing in the app bar may be cut off or overflow. A Text that is
    // truncated (ellipsis or fade) is laid out narrower than its natural
    // width.
    void expectAppBarFits(WidgetTester tester) {
      expect(tester.takeException(), isNull);
      final paragraphs = tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(RichText),
        ),
      );
      expect(paragraphs, isNotEmpty);
      for (final p in paragraphs) {
        expect(
          p.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.5),
          reason: 'App bar text is cut off: "${p.text.toPlainText()}"',
        );
      }
    }

    testWidgets('Mistakes progress label, narrow', (tester) async {
      await openStudy(tester, mistakes: true);
      await useWidth(tester, 360);

      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.textContaining('Card 1 of 1'), findsNothing);
      expectAppBarFits(tester);
    });

    testWidgets('Mistakes progress label, wide', (tester) async {
      final lesson = await openStudy(tester, mistakes: true);
      await useWidth(tester, 1200);

      expect(find.text('${lesson.displayTitle} (1/1)'), findsOneWidget);
      expect(find.textContaining('Card 1 of 1'), findsNothing);
      expect(find.text('Recent Mistakes Review'), findsOneWidget);
      expectAppBarFits(tester);
    });

    testWidgets('Study progress label is unchanged', (tester) async {
      final lesson = await openStudy(tester, mistakes: false);

      await useWidth(tester, 1200);
      expect(find.text('${lesson.displayTitle} (1/1)'), findsOneWidget);
      expect(find.text('Recent Mistakes Review'), findsNothing);
      expectAppBarFits(tester);

      await useWidth(tester, 360);
      expect(find.text('1 / 1'), findsOneWidget);
      expectAppBarFits(tester);
    });
  });

  // #448: on a 360 dp phone the ✓/✗ chips left the counter too little room,
  // and "1 / 10" faded to "1 / 1". Below 400 dp the previous and next
  // buttons take less room; the counter shrinks rather than being cut, and
  // where it would shrink below 70% the chips move to the ⋮ menu. A
  // three-digit counter beside two-digit counts is the hard case.
  //
  // Test fonts draw every glyph one em wide, about twice a real font: half
  // the text scale gives a phone's widths at normal text.
  group('Narrow review counter', () {
    // One lesson of [count] words, practised one way: [count] cards.
    Future<void> openStudy(WidgetTester tester, int count) async {
      final provider = await loadedProvider(tester);
      final words = [
        for (var i = 1; i <= count; i++) '    - ko: 단어$i\n      en: word$i',
      ].join('\n');
      final lesson = (await tester.runAsync(
        () => provider.importYaml(
          '---\nvocabulary:\n  nouns:\n$words\n---\n# Counter\n',
        ),
      ))!;
      for (final vocab in lesson.vocabularies) {
        vocab.cardNativeToTarget.isEnabled = false;
      }
      await pumpWith(
        tester,
        provider,
        StudyView(lessonId: lesson.id, cramMode: CramMode.practice),
      );
    }

    Future<void> useSize(
      WidgetTester tester,
      Size size, {
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // The ✓ chip in the app bar, whatever its count.
    final chips = find.descendant(
      of: find.byType(AppBar),
      matching: find.textContaining(RegExp(r'^✓ \d+$')),
    );

    // How much the counter is drawn smaller than its text's size.
    double counterScale(WidgetTester tester, String counter) {
      final text = find.text(counter);
      return tester.getRect(text).width / tester.getSize(text).width;
    }

    // The counter's text is laid out whole, and drawn left of the chips
    // and the Previous Card button, so nothing covers or cuts it. Beside
    // the chips it is never drawn below 70% of its size.
    void expectCounterWhole(WidgetTester tester, String counter) {
      final text = find.text(counter);
      expect(text, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        paragraph.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(paragraph.size.width + 0.5),
        reason: '"$counter" is cut off',
      );
      final right = tester.getRect(text).right;
      expect(
        right,
        lessThanOrEqualTo(tester.getRect(find.byIcon(Icons.chevron_left)).left),
        reason: '"$counter" runs under the Previous Card button',
      );
      if (tester.any(chips)) {
        expect(
          right,
          lessThanOrEqualTo(tester.getRect(chips).left),
          reason: '"$counter" runs under the chips',
        );
        expect(
          counterScale(tester, counter),
          greaterThanOrEqualTo(0.7 - 0.001),
          reason: '"$counter" was shrunk too far beside the chips',
        );
      }
    }

    // Rates cards until the counter shows [counter]: Good, with an Again
    // now and then, so both counts reach two digits.
    Future<void> rateUntil(WidgetTester tester, String counter) async {
      for (var i = 0; i < 200 && !tester.any(find.text(counter)); i++) {
        await tester.tap(find.textContaining('Show Answer'));
        await tester.pump();
        await tester.tap(find.text(i % 8 == 3 ? 'Again' : 'Good'));
        await tester.pumpAndSettle();
      }
      expect(find.text(counter), findsOneWidget);
    }

    // The hard case: a three-digit counter beside two-digit counts. Rating
    // 99 cards is slow, so one session is rated once and then laid out at
    // three text sizes. With the test font, text scale 0.7 makes 100 / 120
    // need about 77% of its size beside the chips, and 0.75 less than 70%.
    testWidgets('100 / 120 beside two-digit counts, at three text sizes', (
      tester,
    ) async {
      await openStudy(tester, 120);
      await useSize(tester, const Size(360, 640), textScale: 0.5);
      await rateUntil(tester, '100 / 120');
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.textContaining(RegExp(r'^✗ \d\d$')),
        ),
        findsOneWidget,
        reason: 'two-digit counts beside the counter',
      );

      // At 360 dp with normal text it is whole, beside the chips.
      expect(chips, findsOneWidget);
      expectCounterWhole(tester, '100 / 120');

      // It may shrink to 70% beside the chips.
      await useSize(tester, const Size(360, 640), textScale: 0.7);
      expect(chips, findsOneWidget);
      expect(counterScale(tester, '100 / 120'), lessThan(0.8));
      expectCounterWhole(tester, '100 / 120');

      // Needing less than 70%, the chips go and it is full size.
      await useSize(tester, const Size(360, 640), textScale: 0.75);
      expect(chips, findsNothing);
      expectCounterWhole(tester, '100 / 120');
      expect(counterScale(tester, '100 / 120'), moreOrLessEquals(1.0));
    });

    testWidgets('1 / 10 at 360 dp, normal text: full size, with chips', (
      tester,
    ) async {
      await openStudy(tester, 10);
      await useSize(tester, const Size(360, 640), textScale: 0.5);

      expect(chips, findsOneWidget);
      expectCounterWhole(tester, '1 / 10');
      expect(counterScale(tester, '1 / 10'), moreOrLessEquals(1.0));
    });

    testWidgets('1 / 120 at 360 dp, large text: whole, chips in the menu', (
      tester,
    ) async {
      await openStudy(tester, 120);
      await useSize(tester, const Size(360, 640), textScale: 1.3);

      expect(chips, findsNothing);
      expectCounterWhole(tester, '1 / 120');
    });

    testWidgets('when the counter needs their room, the counts head the menu', (
      tester,
    ) async {
      await openStudy(tester, 10);
      await useSize(tester, const Size(360, 640), textScale: 1.3);
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      expect(find.text('✓ 1'), findsNothing, reason: 'not in the app bar');

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      final counts = find.byKey(const ValueKey('more-menu-counts'));
      expect(counts, findsOneWidget);
      expect(
        find.descendant(of: counts, matching: find.text('✓ 1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: counts, matching: find.text('✗ 0')),
        findsOneWidget,
      );
      expect(
        tester.getRect(counts).top,
        lessThan(tester.getRect(find.text('Undo')).top),
        reason: 'the counts head the menu',
      );
    });

    testWidgets('when the chips fit, the menu has no counts', (tester) async {
      await openStudy(tester, 10);
      await useSize(tester, const Size(360, 640), textScale: 0.5);

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('more-menu-counts')), findsNothing);
      expect(chips, findsOneWidget);
    });

    testWidgets('below 400 dp previous and next take less room', (
      tester,
    ) async {
      double arrowWidth() => tester
          .getSize(
            find.ancestor(
              of: find.byIcon(Icons.chevron_left),
              matching: find.byType(IconButton),
            ),
          )
          .width;

      await openStudy(tester, 10);
      await useSize(tester, const Size(360, 640), textScale: 0.5);
      expect(arrowWidth(), 32);

      await useSize(tester, const Size(411, 640), textScale: 0.5);
      expect(arrowWidth(), greaterThanOrEqualTo(40));
    });

    // The foldable folded, about 411 dp: the app bar looks as it did.
    testWidgets('the folded foldable keeps the chips and a full-size 1 / 10', (
      tester,
    ) async {
      await openStudy(tester, 10);
      await useSize(tester, const Size(411, 640), textScale: 0.5);

      expect(chips, findsOneWidget);
      expectCounterWhole(tester, '1 / 10');
      expect(counterScale(tester, '1 / 10'), moreOrLessEquals(1.0));
    });

    testWidgets('wide screens keep the chips beside the title', (tester) async {
      await openStudy(tester, 10);
      await useSize(tester, const Size(750, 832));

      expect(find.text('Counter (1/10)'), findsOneWidget);
      expect(chips, findsOneWidget);
      expect(find.text('✗ 0'), findsOneWidget);
    });
  });

  group('Study card front hints', () {
    Future<VocabItem> openStudy(
      WidgetTester tester, {
      required String pos,
      required String ko,
      required String en,
      required CardDirection direction,
      void Function(VocabItem)? configure,
    }) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'Study hints',
        pos,
        ko,
        en,
        language: 'ko',
      );
      final vocab = only(lesson);
      vocab.cardTargetToNative.isEnabled =
          direction == CardDirection.targetToNative;
      vocab.cardNativeToTarget.isEnabled =
          direction == CardDirection.nativeToTarget;
      configure?.call(vocab);
      await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
      return vocab;
    }

    Finder rich(String text) => find.textContaining(text, findRichText: true);

    testWidgets(
      'KO ➔ EN front shows its own hint, not the other direction\'s',
      (tester) async {
        await openStudy(
          tester,
          pos: 'nouns',
          ko: '배',
          en: 'pear',
          direction: CardDirection.targetToNative,
          configure: (v) {
            v.cardTargetToNative.frontHint = 'fruit';
            v.cardNativeToTarget.frontHint = 'wrong side';
          },
        );
        expect(find.text('배'), findsWidgets);
        expect(rich('fruit'), findsOneWidget);
        expect(rich('wrong side'), findsNothing);
      },
    );

    testWidgets(
      'EN ➔ KO front shows its own hint, not the other direction\'s',
      (tester) async {
        await openStudy(
          tester,
          pos: 'adjectives',
          ko: '크다',
          en: 'big',
          direction: CardDirection.nativeToTarget,
          configure: (v) {
            v.cardNativeToTarget.frontHint = 'general size';
            v.cardTargetToNative.frontHint = 'wrong side';
          },
        );
        expect(find.text('big'), findsWidgets);
        expect(rich('general size'), findsOneWidget);
        expect(rich('wrong side'), findsNothing);
      },
    );

    testWidgets('falls back to the general hint when the direction has none', (
      tester,
    ) async {
      await openStudy(
        tester,
        pos: 'nouns',
        ko: '배',
        en: 'pear',
        direction: CardDirection.targetToNative,
        configure: (v) => v.disambiguation = 'general hint',
      );
      expect(rich('general hint'), findsOneWidget);
    });

    testWidgets('the direction hint wins over the general hint', (
      tester,
    ) async {
      await openStudy(
        tester,
        pos: 'nouns',
        ko: '배',
        en: 'pear',
        direction: CardDirection.targetToNative,
        configure: (v) {
          v.disambiguation = 'general hint';
          v.cardTargetToNative.frontHint = 'fruit';
        },
      );
      expect(rich('fruit'), findsOneWidget);
      expect(rich('general hint'), findsNothing);
    });

    testWidgets('the hint is a front-only cue: gone after Show Answer', (
      tester,
    ) async {
      await openStudy(
        tester,
        pos: 'nouns',
        ko: '배',
        en: 'pear',
        direction: CardDirection.targetToNative,
        configure: (v) => v.cardTargetToNative.frontHint = 'fruit',
      );
      expect(rich('fruit'), findsOneWidget);
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pump();
      await tester.pump();
      expect(rich('fruit'), findsNothing);
      expect(rich('pear'), findsWidgets);
    });

    testWidgets('a tap on the cue flips the card, as on the rest of it', (
      tester,
    ) async {
      await openStudy(
        tester,
        pos: 'nouns',
        ko: '배',
        en: 'pear',
        direction: CardDirection.targetToNative,
        configure: (v) => v.cardTargetToNative.frontHint = 'fruit',
      );
      await tester.tap(rich('fruit'));
      await tester.pump();
      await tester.pump();
      expect(rich('fruit'), findsNothing);
      expect(find.textContaining('Flip back to Front'), findsOneWidget);
    });
  });

  group('Study card pronunciation', () {
    const withSentence = '''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
      examples:
        - ko: 저는 **배**를 먹었어요
          en: I ate a **pear**
---
# Pron
''';
    const sentenceRomanization = 'jeoneun baereul meogeosseoyo';
    const sentenceIpa = '[t\u0361ɕʌ.nɯn pɛ.ɾɯl mʌ.ɡʌ.s\u0348ʌ.jo]';

    Map<String, Object> options(List<String> enabled) => {
      'lingua_srs_pronunciation': enabled,
    };
    final vocabOnly = options(['vocabulary_romanization', 'vocabulary_ipa']);
    final sentenceOnly = options(['sentence_romanization', 'sentence_ipa']);
    final everything = options([
      'vocabulary_romanization',
      'vocabulary_ipa',
      'sentence_romanization',
      'sentence_ipa',
    ]);

    Future<AppProvider> openStudy(
      WidgetTester tester, {
      required CardDirection direction,
      Map<String, Object> prefs = const {},
      String targetLanguage = 'ko',
      String? yaml,
    }) async {
      final provider = await loadedProvider(tester, prefs);
      final lesson = (await tester.runAsync(
        () => provider.importYaml(
          yaml ?? vocabYaml('Pron', 'nouns', '배', 'pear', language: 'ko'),
        ),
      ))!;
      lesson.targetLanguage = targetLanguage;
      final vocab = only(lesson);
      vocab.cardTargetToNative.isEnabled =
          direction == CardDirection.targetToNative;
      vocab.cardNativeToTarget.isEnabled =
          direction == CardDirection.nativeToTarget;
      await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
      return provider;
    }

    Future<void> reveal(WidgetTester tester) async {
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
    }

    testWidgets('answer pad stays by the sentence on both sides', (
      tester,
    ) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        yaml: withSentence,
      );
      final sentence = find.textContaining('저는 배를 먹었어요', findRichText: true);
      final answerPad = find.text('Your answer');
      expect(
        tester.getRect(answerPad).top,
        greaterThan(tester.getRect(sentence).bottom),
      );

      await tester.tap(answerPad);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Type'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'keep this answer');

      await reveal(tester);
      expect(find.text('keep this answer'), findsOneWidget);
      expect(
        tester.getRect(answerPad).top,
        greaterThan(tester.getRect(sentence).bottom),
      );
    });

    testWidgets('answer and review note controls share a left margin', (
      tester,
    ) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        yaml: withSentence,
      );
      await reveal(tester);

      expect(
        tester.getRect(find.text('Your answer')).left,
        tester.getRect(find.text('Add review note')).left,
      );
    });

    testWidgets('nothing is shown by default', (tester) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        yaml: withSentence,
      );
      await reveal(tester);
      expect(find.text('bae'), findsNothing);
      expect(find.text('[pɛ]'), findsNothing);
      expect(find.text(sentenceRomanization), findsNothing);
    });

    for (final direction in [
      CardDirection.targetToNative,
      CardDirection.nativeToTarget,
    ]) {
      testWidgets('front never shows it ($direction)', (tester) async {
        await openStudy(
          tester,
          direction: direction,
          prefs: everything,
          yaml: withSentence,
        );
        expect(find.text('bae'), findsNothing);
        expect(find.text('[pɛ]'), findsNothing);
        expect(find.text(sentenceRomanization), findsNothing);
      });

      testWidgets('back shows the vocabulary lines ($direction)', (
        tester,
      ) async {
        await openStudy(tester, direction: direction, prefs: vocabOnly);
        await reveal(tester);
        expect(find.text('bae'), findsOneWidget);
        expect(find.text('[pɛ]'), findsOneWidget);
      });
    }

    testWidgets('sentence lines stay off while vocabulary lines are on', (
      tester,
    ) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        prefs: vocabOnly,
        yaml: withSentence,
      );
      await reveal(tester);
      expect(find.text('bae'), findsOneWidget);
      expect(find.text(sentenceRomanization), findsNothing);
      expect(find.text(sentenceIpa), findsNothing);
    });

    testWidgets('sentence lines show without the vocabulary lines', (
      tester,
    ) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        prefs: sentenceOnly,
        yaml: withSentence,
      );
      await reveal(tester);
      expect(find.text('bae'), findsNothing);
      expect(find.text('[pɛ]'), findsNothing);
      expect(find.text(sentenceRomanization), findsOneWidget);
      expect(find.text(sentenceIpa), findsOneWidget);
    });

    Future<void> closeMenu(WidgetTester tester) async {
      await tester.tapAt(Offset.zero); // tap the modal barrier
      await tester.pumpAndSettle();
    }

    Finder menuItem(String value) => find.byWidgetPredicate(
      (w) => w is PopupMenuItem<String> && w.value == value,
    );

    bool itemEnabled(WidgetTester tester, String value) =>
        tester.widget<PopupMenuItem<String>>(menuItem(value)).enabled;

    List<ToggleButtons> toggleGroups(WidgetTester tester) =>
        tester.widgetList<ToggleButtons>(find.byType(ToggleButtons)).toList();

    Future<void> openMore(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
    }

    Finder toggle(String target, String kind) =>
        find.byKey(ValueKey('pronunciation-$target-$kind'));

    Future<void> tapToggle(
      WidgetTester tester,
      String target,
      String kind,
    ) async {
      await tester.tap(toggle(target, kind));
      await tester.pumpAndSettle();
    }

    testWidgets('toggles are not on the card, only inside the More menu', (
      tester,
    ) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        yaml: withSentence,
      );
      expect(toggle('vocabulary', 'romanization'), findsNothing); // front
      await reveal(tester);
      expect(toggle('vocabulary', 'romanization'), findsNothing); // back

      await openMore(tester);
      expect(find.text('Pronunciation cue'), findsOneWidget);
      for (final target in ['vocabulary', 'sentence']) {
        expect(toggle(target, 'romanization'), findsOneWidget);
        expect(toggle(target, 'ipa'), findsOneWidget);
      }
      expect(find.text('RR'), findsNWidgets(2));
      expect(find.text('IPA'), findsNWidgets(2));
    });

    for (final width in [1200.0, 360.0]) {
      testWidgets(
        'toggled from the More menu at ${width.toInt()}dp, live on the same card',
        (tester) async {
          final provider = await openStudy(
            tester,
            direction: CardDirection.targetToNative,
            yaml: withSentence,
          );
          tester.view.physicalSize = Size(width, 2400);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull); // app bar fits, no overflow

          await reveal(tester);
          expect(find.text('bae'), findsNothing);

          await openMore(tester);
          await tapToggle(tester, 'vocabulary', 'romanization');
          expect(
            provider.showRomanization(PronunciationTarget.vocabulary),
            isTrue,
          );
          expect(find.text('bae'), findsOneWidget); // card updates behind menu
          expect(find.text(sentenceRomanization), findsNothing);
          expect(toggle('sentence', 'ipa'), findsOneWidget); // menu stays open

          await tapToggle(tester, 'sentence', 'romanization');
          expect(find.text(sentenceRomanization), findsOneWidget);

          await tapToggle(tester, 'vocabulary', 'romanization'); // off again
          expect(find.text('bae'), findsNothing);
          expect(find.text(sentenceRomanization), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    // Only Korean has the pronunciation line, so Chinese and Japanese
    // lessons don't get its toggles either (#297).
    for (final language in ['es', 'zh', 'ja']) {
      testWidgets('no pronunciation toggles for a $language lesson', (
        tester,
      ) async {
        await openStudy(
          tester,
          direction: CardDirection.targetToNative,
          targetLanguage: language,
        );
        await reveal(tester);
        await openMore(tester);

        expect(toggle('vocabulary', 'romanization'), findsNothing);
        expect(find.text('Pronunciation cue'), findsNothing);
        expect(find.text('RR'), findsNothing);
        expect(find.text('IPA'), findsNothing);
      });
    }

    testWidgets('toggles are disabled until the back is shown', (tester) async {
      final provider = await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        yaml: withSentence,
      );
      await openMore(tester); // front side
      expect(find.byType(ToggleButtons), findsNWidgets(2));
      expect(toggleGroups(tester).every((g) => g.onPressed == null), isTrue);

      await tapToggle(tester, 'vocabulary', 'romanization');
      await tapToggle(tester, 'sentence', 'ipa');
      expect(
        provider.showRomanization(PronunciationTarget.vocabulary),
        isFalse,
      );
      expect(provider.showIpa(PronunciationTarget.sentence), isFalse);
    });

    testWidgets(
      'toggles enable on reveal and disable again after flipping back',
      (tester) async {
        await openStudy(tester, direction: CardDirection.targetToNative);

        Future<bool> togglesEnabled() async {
          await openMore(tester);
          final enabled = toggleGroups(tester)
              .every((g) => g.onPressed != null);
          await closeMenu(tester);
          return enabled;
        }

        expect(await togglesEnabled(), isFalse);
        await reveal(tester);
        expect(await togglesEnabled(), isTrue);
        await tester.tap(find.textContaining('Flip back to Front'));
        await tester.pumpAndSettle();
        expect(await togglesEnabled(), isFalse);
      },
    );

    testWidgets('Edit and Ask AI are disabled until the back is shown', (
      tester,
    ) async {
      await openStudy(tester, direction: CardDirection.targetToNative);
      IconButton editButton() => tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.edit_outlined),
      );

      expect(editButton().onPressed, isNull);
      await openMore(tester);
      expect(itemEnabled(tester, 'ai'), isFalse);
      await closeMenu(tester);

      await reveal(tester);
      expect(editButton().onPressed, isNotNull);
      await openMore(tester);
      expect(itemEnabled(tester, 'ai'), isTrue);
    });

    testWidgets(
      'wide app bar (700dp): previous/next, undo, sound, edit, More',
      (tester) async {
        await openStudy(tester, direction: CardDirection.targetToNative);
        tester.view.physicalSize = const Size(700, 2400); // boundary is wide
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final icon in [
          Icons.chevron_left,
          Icons.chevron_right,
          Icons.undo,
          Icons.edit_outlined,
        ]) {
          expect(find.byIcon(icon), findsOneWidget, reason: '$icon');
        }
        expect(find.byTooltip('Autoplay audio'), findsOneWidget);
        expect(
          tester
              .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
              .onPressed,
          isNull,
          reason: 'nothing to undo yet',
        );

        await openMore(tester);
        expect(menuItem('ai'), findsOneWidget);
        for (final value in ['undo', 'autoplay', 'edit']) {
          expect(menuItem(value), findsNothing, reason: value);
        }
        expect(find.text('Pronunciation cue'), findsOneWidget);
      },
    );

    testWidgets('narrow app bar (699dp): previous/next and More only', (
      tester,
    ) async {
      await openStudy(tester, direction: CardDirection.targetToNative);
      tester.view.physicalSize = const Size(699, 2400);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.byIcon(Icons.chevron_left), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.byIcon(Icons.undo), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byTooltip('Autoplay audio'), findsNothing);

      await openMore(tester);
      for (final value in ['undo', 'autoplay', 'edit', 'ai']) {
        expect(menuItem(value), findsOneWidget, reason: value);
      }
      expect(itemEnabled(tester, 'undo'), isFalse, reason: 'nothing to undo');
    });

    testWidgets('autoplay toggle button works at 1200dp', (tester) async {
      final provider = await openStudy(
        tester,
        direction: CardDirection.targetToNative,
      );
      tester.view.physicalSize = Size(1200, 2400);
      await tester.pumpAndSettle();
      expect(provider.autoplayAudio, isTrue);
      await tester.tap(find.byTooltip('Autoplay audio'));
      await tester.pumpAndSettle();
      expect(provider.autoplayAudio, isFalse);
    });

    testWidgets('autoplay at 300dp lives in the More menu and toggles', (
      tester,
    ) async {
      final provider = await openStudy(
        tester,
        direction: CardDirection.targetToNative,
      );
      tester.view.physicalSize = const Size(300, 2400);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Autoplay audio'), findsNothing);
      expect(provider.autoplayAudio, isTrue);

      await openMore(tester);
      expect(find.text('Turn autoplay off'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up), findsOneWidget);
      await tester.tap(menuItem('autoplay'));
      await tester.pumpAndSettle();
      expect(provider.autoplayAudio, isFalse);

      await openMore(tester);
      expect(find.text('Turn autoplay on'), findsOneWidget);
      expect(find.byIcon(Icons.volume_off), findsOneWidget);
    });

    testWidgets('nothing for a non-Korean lesson', (tester) async {
      await openStudy(
        tester,
        direction: CardDirection.targetToNative,
        prefs: everything,
        targetLanguage: 'es',
        yaml: withSentence,
      );
      await reveal(tester);
      expect(find.text('bae'), findsNothing);
      expect(find.text('[pɛ]'), findsNothing);
      expect(find.text(sentenceRomanization), findsNothing);
      expect(
        find.byKey(const ValueKey('pronunciation-vocabulary-ipa')),
        findsNothing,
      );
    });
  });
}
