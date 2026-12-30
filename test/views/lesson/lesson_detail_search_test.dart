import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// The search box of a lesson's word list.
void main() {
  setUpAppHarness();

  testWidgets('a search without accents finds words with them', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: fr
meaning: en
title: Words
vocabulary:
  nouns:
    - target: école
      meaning: school
    - target: maison
      meaning: house
'''),
    ))!;
    await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));
    await tester.pumpAndSettle();
    expect(find.text('maison'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'ecole');
    await tester.pumpAndSettle();

    expect(find.text('école'), findsOneWidget);
    expect(find.text('maison'), findsNothing);
  });
}
