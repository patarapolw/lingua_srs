import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  testWidgets('builds only the lesson cards near the screen (#396)', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final parsed = [
      for (var index = 0; index < 120; index++)
        YamlParserService.parseLessonYaml(
          vocabYaml('Lesson $index', 'nouns', '단어$index', 'word $index'),
          defaultUnitTitle: 'Unit ${index ~/ 20}',
        ),
    ];
    await tester.runAsync(() => provider.importParsedLessons(parsed));
    expect(provider.activeLessons, hasLength(120));

    await pumpWith(tester, provider, const LessonListView());
    await tester.pumpAndSettle();

    // Each lesson card and folder row is a drag start listener. Built,
    // on screen or off it, are only those near the 2400 px tall screen.
    final builtRows = find
        .byType(ReorderableDelayedDragStartListener, skipOffstage: false)
        .evaluate()
        .length;
    expect(builtRows, greaterThan(0));
    expect(builtRows, lessThan(60));

    // A change in the provider rebuilds only those, too.
    provider.notifyListeners();
    await tester.pump();
    expect(
      find
          .byType(ReorderableDelayedDragStartListener, skipOffstage: false)
          .evaluate()
          .length,
      builtRows,
    );

    // The last lesson is still there, a scroll away.
    await tester.scrollUntilVisible(
      find.text('Lesson 119'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lesson 119'), findsOneWidget);
  });

  testWidgets('a dragged lesson card lifts without a square backing (#404)', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(
      () => provider.importParsedLessons([
        for (var index = 0; index < 3; index++)
          YamlParserService.parseLessonYaml(
            vocabYaml('Lesson $index', 'nouns', '단어$index', 'word $index'),
          ),
      ]),
    );
    await pumpWith(tester, provider, const LessonListView());
    await tester.pumpAndSettle();

    List<Material> materialsAround() => tester
        .widgetList<Material>(
          find.ancestor(
            of: find.text('Lesson 1'),
            matching: find.byType(Material),
          ),
        )
        .toList();
    expect(materialsAround().first.elevation, 1);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Lesson 1')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump(const Duration(milliseconds: 500));

    // In the overlay: the card's Material, raised, then the decorator's,
    // which paints nothing.
    final materials = materialsAround();
    expect(materials.map((material) => material.type), [
      MaterialType.card,
      MaterialType.transparency,
    ]);
    expect(materials.first.elevation, 6);

    await gesture.moveBy(const Offset(0, -20));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(materialsAround().first.elevation, 1);
  });
}
