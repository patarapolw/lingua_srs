import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// A lesson's word list turns reading cards on and off per word, in a
/// collapsed part of its row (#470).
void main() {
  setUpAppHarness();

  const yaml = '''
target: ja
meaning: en
title: Verbs
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
    - target: すし
      meaning: sushi
''';

  Finder chip(String vocabId, CardDirection direction) =>
      find.byKey(ValueKey('card-chip-$vocabId-${direction.name}'));

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('a word with a reading opens its reading cards, and a tap '
        'turns one on ($name)', (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
      final taberu = lesson.vocabularies.firstWhere(
        (word) => word.targetWord == '食べる',
      );
      final sushi = lesson.vocabularies.firstWhere(
        (word) => word.targetWord == 'すし',
      );
      await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();

      // Collapsed: the row has its two chips, and none for reading cards.
      expect(chip(taberu.id, CardDirection.wordToReading), findsNothing);
      // すし has no reading to ask: no toggle at all.
      expect(find.byKey(ValueKey('reading-cards-${sushi.id}')), findsNothing);

      final toggle = find.byKey(ValueKey('reading-cards-${taberu.id}'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(chip(taberu.id, CardDirection.wordToReading), findsOneWidget);
      expect(chip(taberu.id, CardDirection.meaningToReading), findsOneWidget);
      // Shown off, without being made.
      expect(taberu.cardOf(CardDirection.wordToReading), isNull);

      await tester.ensureVisible(chip(taberu.id, CardDirection.wordToReading));
      await tester.tap(chip(taberu.id, CardDirection.wordToReading));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(taberu.cardOf(CardDirection.wordToReading)?.isActive, isTrue);
      expect(find.text('Reading cards (1 on)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
