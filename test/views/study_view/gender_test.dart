import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// A noun's gender, after the word on the back of its card (#675).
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
      notes: $notes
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

  final backWord = find.byKey(const ValueKey('back-word'));
  final backText = find.descendant(of: backWord, matching: find.byType(Text));

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('is on the back only ($name)', (tester) async {
      await openReview(
        tester,
        size,
        word: 'maison',
        notes: 'maison f (plural maisons)',
      );
      expect(find.textContaining('\u00a0f', findRichText: true), findsNothing);

      await showAnswer(tester);

      final text = tester.widget<Text>(backText);
      expect(text.textSpan!.toPlainText(), 'maison\u00a0f');
      expect(text.semanticsLabel, 'maison, feminine');
      // On the word's line, not one of its own.
      expect(tester.getSize(backWord).height, lessThan(50));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long word wraps with its gender on a phone', (tester) async {
    const word = 'machine à laver la vaisselle professionnelle';
    await openReview(
      tester,
      const Size(360, 640),
      word: word,
      notes: '$word m or f by sense',
    );
    await showAnswer(tester);
    expect(tester.getRect(backWord).right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a word without one shows only the word', (tester) async {
    await openReview(
      tester,
      const Size(360, 640),
      word: 'maison',
      notes: 'My own note',
    );
    await showAnswer(tester);
    final text = tester.widget<Text>(backText);
    expect(text.data, 'maison');
    expect(text.semanticsLabel, isNull);
  });
}
