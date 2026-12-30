import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// How a word sounds, under it on the back of its card (#675).
void main() {
  setUpAppHarness();

  Future<void> openReview(
    WidgetTester tester,
    Size size, {
    required String word,
    required String notes,
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: fr
meaning: en
title: Words
vocabulary:
  nouns:
    - target: $word
      meaning: a meaning
      notes: |-
        $notes
'''),
    ))!;
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  Future<void> showAnswer(WidgetTester tester) async {
    final button = find.text('Show Answer').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  final sound = find.byKey(const ValueKey('back-sound'));

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('is on the back only, under the word ($name)', (tester) async {
      await openReview(tester, size, word: 'maison', notes: 'IPA: /mɛ.zɔ̃/');
      expect(find.text('/mɛ.zɔ̃/'), findsNothing);

      await showAnswer(tester);

      expect(tester.widget<Text>(sound).data, '/mɛ.zɔ̃/');
      expect(
        tester.getRect(sound).top,
        greaterThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('back-word'))).bottom,
        ),
      );
      expect(
        tester.getRect(sound).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('a meaning')).top),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long one wraps on a phone', (tester) async {
    await openReview(
      tester,
      const Size(360, 640),
      word: 'enseignant-chercheur en linguistique',
      notes: 'IPA: /ɑ̃.sɛ.ɲɑ̃.ʃɛʁ.ʃœʁ ɑ̃ lɛ̃.ɡɥis.tik ɑ̃ lɛ̃.ɡɥis.tik/',
    );
    await showAnswer(tester);
    expect(tester.getRect(sound).right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a word whose notes don\'t say it has no line', (tester) async {
    await openReview(
      tester,
      const Size(360, 640),
      word: 'maison',
      notes: 'My own note',
    );
    await showAnswer(tester);
    expect(sound, findsNothing);
  });
}
