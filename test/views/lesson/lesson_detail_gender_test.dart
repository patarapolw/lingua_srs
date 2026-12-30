import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// A noun's gender in a lesson's word list (#675).
void main() {
  setUpAppHarness();

  const long = 'enseignant-chercheur en linguistique';

  Future<void> openList(WidgetTester tester, Size size) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: fr
meaning: en
title: Words
vocabulary:
  nouns:
    - target: maison
      meaning: house
      notes: maison f (plural maisons)
    - target: $long
      meaning: lecturer
      notes: $long m or f by sense
    - target: chose
      meaning: thing
'''),
    ))!;
    await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  /// Scrolls the page, not the search box or the row of filters.
  Future<void> scrollTo(WidgetTester tester, Finder word) async {
    await tester.scrollUntilVisible(
      word,
      100,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('unfolded', const Size(750, 832)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('is after the word, and fits ($name)', (tester) async {
      await openList(tester, size);
      // In the list's order. The first has notes that don't say one.
      await scrollTo(tester, find.text('chose'));

      final longWord = find.text('$long\u00a0m\u00a0or\u00a0f');
      await scrollTo(tester, longWord);
      expect(tester.getRect(longWord).right, lessThan(size.width));

      final maison = find.text('maison\u00a0f');
      await scrollTo(tester, maison);
      expect(maison, findsOneWidget);
      expect(tester.widget<Text>(maison).semanticsLabel, 'maison, feminine');
      expect(tester.takeException(), isNull);
    });
  }
}
