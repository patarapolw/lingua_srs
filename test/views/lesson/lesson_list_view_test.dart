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
          vocabYaml(
            'Lesson $index',
            'nouns',
            '単語$index',
            'word $index',
            reading: 'たんご$index',
          ),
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

    // The last lesson is still there, a scroll away. Steps shorter than the
    // screen can't jump past it; 500 px steps took 4.6 s of this test (#457).
    await tester.scrollUntilVisible(
      find.text('Lesson 119'),
      1500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lesson 119'), findsOneWidget);
  });
}
