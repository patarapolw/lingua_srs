import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:provider/provider.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  const folder = ['Pleco', 'HSK 3.0 (2026)', 'Level 7-9'];

  /// A chunk of a Pleco category, in the old layout: [count] words from
  /// [first], alternating a word of known characters (心安) and of new ones.
  YamlParseResult chunk(int first, int count) =>
      YamlParserService.parseLessonYaml(
        '''
---
target: zh-CN
meaning: en
vocabulary:
  nouns:
${[for (var i = first; i < first + count; i++) '    - id: pleco-PACE-$i\n      target: ${i.isOdd ? '心安' : '猫狗'}\n      pinyin: ${i.isOdd ? 'xīn ān' : 'māo gǒu'}\n      en: meaning $i'].join('\n')}
---

# Level 7-9 ($first–${first + count - 1})
''',
        sourcePath: 'Pleco/HSK 3.0 (2026)/Level 7-9/$first.md',
        defaultUnitTitle: joinHierarchyPath(folder),
      );

  Future<AppProvider> library(WidgetTester tester) async {
    final provider = await loadedProvider(tester, {
      'lingua_srs_max_new_cards_24h': -1,
    });
    await tester.runAsync(() async {
      final [known] = await provider.importParsedLessons([
        YamlParserService.parseLessonYaml('''
---
target: zh-CN
vocabulary:
  nouns:
    - id: pleco-PACE-0
      target: 安心
      en: at ease
---
# low HSK
''', defaultUnitTitle: 'Pleco'),
      ]);
      known.vocabularies.single.cardTargetToNative
        ..status = SrsStatus.review
        ..dueDate = DateTime.now().add(const Duration(days: 9));
      await provider.importParsedLessons([chunk(1, 60), chunk(61, 60)]);
      await provider.setActiveLanguage(known.languageKey);
      await provider.setLessonFolderExpanded(
        hierarchyFolderKey(folder.take(1)),
        true,
      );
      await provider.setLessonFolderExpanded(
        hierarchyFolderKey(folder.take(2)),
        true,
      );
    });
    return provider;
  }

  /// Pumps, letting real I/O run, until [text] shows.
  Future<void> waitForText(WidgetTester tester, String text) async {
    final found = find.text(text);
    for (var i = 0; i < 100 && found.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(found, findsOneWidget);
  }

  Future<void> show(
    WidgetTester tester,
    AppProvider provider,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: LessonListView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder menuOf(String folderName) => find.byTooltip(
    'Manage ${formatHierarchyPath(folder.take(folder.indexOf(folderName) + 1).toList())}',
  );

  /// Opens the ⋮ menu of [folderName], scrolled into view.
  Future<void> openMenu(WidgetTester tester, String folderName) async {
    await tester.scrollUntilVisible(
      menuOf(folderName),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(menuOf(folderName));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('foldable unfolded', const Size(750, 832)),
    ('foldable on its side', const Size(832, 750)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('$name: a Chinese folder is regrouped from its menu', (
      tester,
    ) async {
      final provider = await library(tester);
      await show(tester, provider, size);

      await openMenu(tester, 'Level 7-9');
      await tester.tap(find.text('Regroup words...'));
      await tester.pumpAndSettle();

      expect(find.text('Regroup words in "Level 7-9"?'), findsOneWidget);
      expect(
        find.textContaining('then the rest by the characters you know.'),
        findsOneWidget,
      );
      expect(find.text('Ready: 60 words in 1 lesson'), findsOneWidget);
      expect(find.text('New characters: 60 words in 1 lesson'), findsOneWidget);
      expect(find.text('The text of the lessons is not kept.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Regroup into 2 lessons'));
      final done = find.text('Regrouped "Level 7-9" into 2 lessons.');
      for (var i = 0; i < 100 && done.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(
        find.text('Regrouped "Level 7-9" into 2 lessons.'),
        findsOneWidget,
      );
      expect(
        [
          for (final lesson in provider.lessons)
            if (isSameHierarchyPath(lesson.folderPath, folder))
              lesson.displayTitle,
        ],
        ['Ready', 'New characters'],
      );
      expect(tester.takeException(), isNull);
    });
  }

  /// Regroups Level 7-9 from its menu, and waits for the snack bar.
  Future<void> regroup(WidgetTester tester) async {
    await openMenu(tester, 'Level 7-9');
    await tester.tap(find.text('Regroup words...'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Regroup into 2 lessons'));
    await waitForText(tester, 'Regrouped "Level 7-9" into 2 lessons.');
    // The Regrouping... dialog has gone.
    await tester.pumpAndSettle();
  }

  List<String> folderLessons(AppProvider provider) => [
    for (final lesson in provider.lessons)
      if (isSameHierarchyPath(lesson.folderPath, folder)) lesson.displayTitle,
  ];

  testWidgets('the snack bar\'s Undo puts the old lessons back, once', (
    tester,
  ) async {
    final provider = await library(tester);
    await show(tester, provider, const Size(360, 640));
    await regroup(tester);

    await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
    await waitForText(tester, 'Regroup of "Level 7-9" undone.');

    expect(folderLessons(provider), ['Level 7-9 (1–60)', 'Level 7-9 (61–120)']);
    expect(provider.lastRegroup, isNull);
  });

  testWidgets('the ⋮ menu\'s Undo names the regroup and undoes it', (
    tester,
  ) async {
    final provider = await library(tester);
    await show(tester, provider, const Size(1440, 900));
    await regroup(tester);
    ScaffoldMessenger.of(tester.element(find.byType(LessonListView)))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo regroup: Level 7-9'));
    await waitForText(tester, 'Regroup of "Level 7-9" undone.');

    expect(folderLessons(provider), ['Level 7-9 (1–60)', 'Level 7-9 (61–120)']);
  });

  testWidgets('Cancel changes nothing', (tester) async {
    final provider = await library(tester);
    await show(tester, provider, const Size(360, 640));
    final before = [...provider.lessons];

    await openMenu(tester, 'Level 7-9');
    await tester.tap(find.text('Regroup words...'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(provider.lessons, before);
  });

  testWidgets('a folder without lessons of its own has no Regroup, and one '
      'of Korean words without Hanja only once new words are in seen '
      'sentences', (tester) async {
    final provider = await library(tester);
    await show(tester, provider, const Size(1440, 900));

    // Pleco › HSK 3.0 (2026) holds only a folder.
    await openMenu(tester, 'HSK 3.0 (2026)');
    expect(find.text('Regroup words...'), findsNothing);
    expect(find.text('Rename folder'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      final [korean] = await provider.importParsedLessons([
        YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
  nouns:
    - ko: 학생
      en: student
---
# One
''', defaultUnitTitle: 'Korean'),
      ]);
      await provider.setActiveLanguage(korean.languageKey);
    });
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Manage Korean'));
    await tester.pumpAndSettle();
    expect(find.text('Rename folder'), findsOneWidget);
    expect(find.text('Regroup words...'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.runAsync(
      () async => provider.recordSentenceShown(
        await provider.addSentenceToPool(
          Sentence(targetText: '학생이에요.', translationText: 'A student.'),
        ),
        language: 'ko',
      ),
    );
    await tester.tap(find.byTooltip('Manage Korean'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Regroup words...'));
    await tester.pumpAndSettle();
    expect(find.text('Seen: 1 word in 1 lesson'), findsOneWidget);
    expect(find.textContaining('then the rest. Progress'), findsOneWidget);
    expect(find.textContaining('characters'), findsNothing);
    expect(find.textContaining('Hanja'), findsNothing);
    await tester.tap(find.text('Regroup into 1 lesson'));
    await waitForText(tester, 'Regrouped "Korean" into 1 lesson.');
    await tester.pumpAndSettle();
    expect(
      [
        for (final lesson in provider.lessons)
          if (lesson.languageKey == 'ko') lesson.displayTitle,
      ],
      ['Seen'],
    );
  });

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('foldable unfolded', const Size(750, 832)),
    ('foldable on its side', const Size(832, 750)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('$name: a Korean folder with Hanja words is regrouped by '
        'Hanja', (tester) async {
      final provider = await library(tester);
      await tester.runAsync(() async {
        final [korean] = await provider.importParsedLessons([
          YamlParserService.parseLessonYaml('''
---
target: ko
vocabulary:
  nouns:
    - ko: 나무
      en: tree
    - ko: 학생
      en: student
      hanja: 學生
---
# One
''', defaultUnitTitle: 'Korean'),
        ]);
        await provider.setActiveLanguage(korean.languageKey);
      });
      await show(tester, provider, size);

      await tester.tap(find.byTooltip('Manage Korean'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Regroup words...'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('then the rest by the Hanja you know.'),
        findsOneWidget,
      );
      expect(find.text('New Hanja: 2 words in 1 lesson'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Regroup into 1 lesson'));
      await waitForText(tester, 'Regrouped "Korean" into 1 lesson.');
      await tester.pumpAndSettle();
      expect(
        [
          for (final lesson in provider.lessons)
            if (lesson.languageKey == 'ko') lesson.displayTitle,
        ],
        ['New Hanja'],
      );
    });
  }
}
