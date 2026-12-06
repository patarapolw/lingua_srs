import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/study_view.dart';

import '../../support/app_harness.dart';

/// Folding or unfolding the foldable resizes the screen in place, without
/// restarting the app (#255). Its sizes: folded, about 411 dp wide;
/// unfolded upright, 750 × 832; unfolded on its side, 832 × 750. The
/// study screen changes layout at 700 dp.
const _folded = Size(411, 900);
const _unfoldedUpright = Size(750, 832);
const _unfoldedOnItsSide = Size(832, 750);

const _twoWords = '''
---
vocabulary:
  nouns:
    - ko: 배
      en: pear
    - ko: 사과
      en: apple
---
# Posture
''';

void main() {
  setUpAppHarness();

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'overflow at $size');
  }

  testWidgets('a review survives folding and unfolding (#255)', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml(_twoWords),
    ))!;
    for (final vocab in lesson.vocabularies) {
      vocab.cardNativeToTarget.isEnabled = false;
    }
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await resize(tester, _folded);

    // The two cards come in either order.
    final firstIsPear = find.text('배').evaluate().isNotEmpty;
    final (firstFront, secondFront, secondBack) = firstIsPear
        ? ('배', '사과', 'apple')
        : ('사과', '배', 'pear');
    expect(find.text(firstFront), findsWidgets);

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    expect(find.text(secondFront), findsWidgets);
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    expect(find.text(secondBack), findsWidgets);

    // Unfold upright, turn on its side, fold again: the same card, its
    // answer still shown.
    for (final size in [_unfoldedUpright, _unfoldedOnItsSide, _folded]) {
      await resize(tester, size);
      expect(find.text(secondFront), findsWidgets, reason: 'at $size');
      expect(find.text(secondBack), findsWidgets, reason: 'at $size');
      expect(find.textContaining('Show Answer'), findsNothing);
    }

    // Undo still takes back the first rating.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    // Back on the first card, answer shown to rate again, rating undone.
    expect(find.text(firstFront), findsWidgets);
    expect(
      lesson.vocabularies
          .firstWhere((vocab) => vocab.targetWord == firstFront)
          .cardTargetToNative
          .repetitions,
      0,
    );
  });
}
