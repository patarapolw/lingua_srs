import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// A tap on the front of a card shows its answer, but not while *Your
/// answer* is open, where a tap that misses the box would give it away.
void main() {
  setUpAppHarness();

  for (final (direction, front) in [
    (CardDirection.targetToNative, '食べる'),
    (CardDirection.nativeToTarget, 'to eat'),
    (CardDirection.wordToReading, '食べる'),
    (CardDirection.meaningToReading, 'to eat'),
  ]) {
    testWidgets('a tap turns the card over only while its answer box is '
        'hidden (${direction.name})', (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = (await tester.runAsync(
        () => provider.importYaml('''
target: ja
meaning: en
title: Verbs
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      cards: ${direction == CardDirection.meaningToReading ? 'meaning-reading' : 'reading'}
'''),
      ))!;
      // Only the card asked for is on.
      for (final card in only(lesson).cards) {
        card.isEnabled = card.direction == direction;
      }
      await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
      await tester.pumpAndSettle();

      // A reading card starts with its box open.
      final hide = find.byTooltip('Hide scratchpad');
      if (hide.evaluate().isEmpty) {
        await tester.tap(find.text('Your answer'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Type'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'たべ');
      await tester.tap(find.text(front));
      await tester.pumpAndSettle();
      expect(find.text('BACK'), findsNothing);
      expect(find.text('たべ'), findsOneWidget);

      await tester.tap(hide);
      await tester.pumpAndSettle();
      await tester.tap(find.text(front));
      await tester.pumpAndSettle();
      expect(find.text('BACK'), findsOneWidget);
    });
  }
}
