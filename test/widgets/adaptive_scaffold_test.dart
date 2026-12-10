import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/ai/recent_ai_discussions_view.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/sentence_pool_view.dart';
import 'package:lingua_srs/views/vocab/vocab_pool_view.dart';
import 'package:lingua_srs/widgets/adaptive_scaffold.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

/// Folding or unfolding the foldable resizes the screen in place (#255).
/// Folded it is about 411 dp wide; unfolded upright, 750 × 832; both have
/// the bottom bar and swipeable pages. Unfolded on its side it is
/// 832 × 750, past the rail's 800 dp.
const _folded = Size(411, 900);
const _unfoldedUpright = Size(750, 832);
const _unfoldedOnItsSide = Size(832, 750);

void main() {
  setUpAppHarness();

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'overflow at $size');
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    final provider = await loadedProvider(tester);
    await seed(tester, provider, 'Fruit', 'nouns', 'りんご', 'apple');
    await pumpWith(tester, provider, const AdaptiveScaffold());
    await resize(tester, _folded);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  final tabs = <String, Type>{
    'Lessons': LessonListView,
    'Vocab': VocabPoolView,
    'Sentences': SentencePoolView,
    'Discussions': RecentAiDiscussionsView,
  };

  for (final MapEntry(key: label, value: view) in tabs.entries) {
    testWidgets('$label stays open through folding and unfolding (#255)', (
      tester,
    ) async {
      await openTab(tester, label);
      expect(find.byType(view), findsOneWidget);

      for (final size in [
        _unfoldedUpright,
        _unfoldedOnItsSide,
        _unfoldedUpright,
        _folded,
      ]) {
        await resize(tester, size);
        expect(find.byType(view), findsOneWidget, reason: 'at $size');
        expect(
          find.byType(NavigationRail),
          size == _unfoldedOnItsSide ? findsOneWidget : findsNothing,
          reason: 'at $size',
        );
      }
    });
  }

  testWidgets('a vocab search is kept through folding and unfolding upright '
      '(#255)', (tester) async {
    await openTab(tester, 'Vocab');
    await tester.enterText(find.byType(TextField), 'りんご');
    await tester.pump();

    // Unfolded on its side, past 800 dp, the page moves into the rail's
    // layout and starts again with an empty search; not covered here.
    for (final size in [_unfoldedUpright, _folded]) {
      await resize(tester, size);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'りんご',
        reason: 'at $size',
      );
    }
  });
}
