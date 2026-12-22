import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

const _lesson = '''
---
vocabulary:
  nouns:
    - ko: 기차
      en: train
      examples:
        - ko: "**기차**를 타요."
          en: I take the **train**.
  verbs:
    - ko: 먹다
      en: to eat
      examples:
        - ko: 밥을 **먹어요**.
          en: I **eat** rice.
---
# Cleanup
''';

void main() {
  setUpAppHarness();

  testWidgets('deleting a section offers, and removes, only its sentences', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(_lesson)))!;
    await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));
    await tester.pumpAndSettle();

    // The word groups of the vocabulary are the lesson's sections.
    final deleteVerbs = find.descendant(
      of: find.ancestor(
        of: find.text('verbs'),
        matching: find.byType(ListTile),
      ),
      matching: find.byTooltip('Delete section and its vocabulary'),
    );
    await tester.ensureVisible(deleteVerbs);
    await tester.tap(deleteVerbs);
    await tester.pumpAndSettle();

    expect(find.text('Delete section "verbs"?'), findsOneWidget);
    expect(find.text('1 sentence used only by this section'), findsOneWidget);
    // Ticked from the start, so confirming is enough.
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete section'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    final words = provider.lessons.single.vocabularies;
    expect(words.map((word) => word.targetWord), ['기차']);
    expect(provider.sentences.map((sentence) => sentence.targetText), [
      '기차를 타요.',
    ]);
  });
}
