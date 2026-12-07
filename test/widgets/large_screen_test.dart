import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/activity_heatmap_view.dart';
import 'package:lingua_srs/views/ai/recent_ai_discussions_view.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/sentence_pool_view.dart';
import 'package:lingua_srs/views/settings_view.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/views/vocab/vocab_pool_view.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:lingua_srs/widgets/adaptive_scaffold.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

/// Screens bigger than the foldable: tablets, which the Play Store listing
/// brings, and the web demo (#277) in a desktop browser.
const _largeScreens = <Size>[
  Size(800, 1280), // tablet upright
  Size(1280, 800), // tablet on its side, small laptop
  Size(1440, 900), // laptop
  Size(1920, 1080), // full HD
  Size(2560, 1440), // QHD
];

/// The widest the study card, its rating bar and Settings grow, so lines
/// stay short enough to read on a wide window.
const _columnWidth = 720.0;

/// A phone or tablet, and a desktop platform, where the study screen adds
/// keyboard shortcuts to its buttons and a line of them under the buttons,
/// as the web demo does in a desktop browser. Windows stands for any
/// desktop platform here; it isn't a target of its own.
final _platforms = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.windows,
});

void main() {
  setUpAppHarness();

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'overflow at $size');
  }

  testWidgets('every rail tab fits large screens', (tester) async {
    final provider = await loadedProvider(tester);
    await seed(tester, provider, 'Fruit', 'nouns', '사과', 'apple');
    await pumpWith(tester, provider, const AdaptiveScaffold());

    // The rail's tabs by their icon when not selected: an unextended rail
    // shows no labels.
    final tabs = <IconData, Type>{
      Icons.translate_outlined: VocabPoolView,
      Icons.format_quote_outlined: SentencePoolView,
      Icons.forum_outlined: RecentAiDiscussionsView,
      Icons.calendar_month_outlined: ActivityHeatmapView,
      Icons.library_books_outlined: LessonListView,
    };

    for (final size in _largeScreens) {
      await resize(tester, size);
      expect(find.byType(NavigationBar), findsNothing, reason: 'at $size');
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, size.width >= 1100, reason: 'at $size');

      for (final MapEntry(key: icon, value: view) in tabs.entries) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.byIcon(icon),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$view at $size');
        expect(find.byType(view), findsOneWidget, reason: 'at $size');
      }
    }
  }, variant: _platforms);

  testWidgets('a review keeps to a readable column on large screens', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(
      tester,
      provider,
      'Fruit',
      'nouns',
      '사과',
      'apple',
    );
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));

    for (final size in _largeScreens) {
      await resize(tester, size);
      expect(find.textContaining('Show Answer'), findsOneWidget);
      final card = tester.getSize(find.byType(Card).first);
      expect(card.width, lessThanOrEqualTo(_columnWidth), reason: 'at $size');
    }

    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    for (final size in _largeScreens) {
      await resize(tester, size);
      final good = tester.getCenter(find.textContaining(RegExp('^Good')));
      final again = tester.getCenter(find.textContaining(RegExp('^Again')));
      // The rating buttons stay within the column, centred in the window.
      expect(
        (good.dx - again.dx).abs(),
        lessThan(_columnWidth),
        reason: 'at $size',
      );
    }
  }, variant: _platforms);

  testWidgets('Settings keeps to a readable column on large screens', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await pumpWith(tester, provider, const SettingsView());

    for (final size in _largeScreens) {
      await resize(tester, size);
      // The page's content: the first column inside its scroll view.
      final column = tester.getSize(
        find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Column),
            )
            .first,
      );
      expect(column.width, lessThanOrEqualTo(_columnWidth), reason: 'at $size');
    }
  }, variant: _platforms);

  testWidgets('Add Lessons fits large screens', (tester) async {
    final provider = await loadedProvider(tester);
    await pumpWith(
      tester,
      provider,
      const YamlImportView(
        initialYaml:
            '---\nvocabulary:\n  nouns:\n    - ko: 사과\n'
            '      en: apple\n---\n# Fruit\n',
        previewInitialYaml: true,
      ),
    );

    for (final size in _largeScreens) {
      await resize(tester, size);
      expect(find.byType(YamlImportView), findsOneWidget);
    }
  }, variant: _platforms);
}
