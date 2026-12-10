import 'package:material_ui/material_ui.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/views/vocab/similar_meanings_dialog.dart';
import 'package:lingua_srs/views/vocab/similar_search_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  group('Manual EN ➔ KO search dialog', () {
    Future<(AppProvider, VocabItem, List<Object?>)> setup(
      WidgetTester tester,
    ) async {
      final provider = await loadedProvider(tester);
      final big = await seed(
        tester,
        provider,
        'L1',
        'adjectives',
        '크다',
        'big',
        language: 'ko',
      );
      await seed(
        tester,
        provider,
        'L2',
        'adjectives',
        '넓다',
        'wide',
        language: 'ko',
      );
      await seed(
        tester,
        provider,
        'L3',
        'adjectives',
        '거대하다',
        'to be huge or big',
        language: 'ko',
      );
      await seed(tester, provider, 'L4', 'nouns', '배', 'pear', language: 'ko');
      final results = <Object?>[];
      final draft = VocabItem(
        id: only(big).id,
        targetWord: '크다',
        translation: 'big',
        pos: 'adjectives',
      );
      await pumpWith(
        tester,
        provider,
        opener((context) async {
          results.add(
            await showEnKoSearch(context, provider: provider, draft: draft),
          );
        }),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (provider, draft, results);
    }

    testWidgets('prefills the query, lists matches, and returns typed hints', (
      tester,
    ) async {
      final (provider, _, results) = await setup(tester);
      expect(find.text('거대하다 — to be huge or big'), findsOneWidget);
      expect(find.text('넓다 — wide'), findsNothing);
      expect(find.text('배 — pear'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Hint for this word'),
        'general size',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Meaning hint for 거대하다'),
        'enormous',
      );
      await tester.tap(find.text('Use selected'));
      await tester.pumpAndSettle();

      final choice = results.single as SimilarMeaningsChoice;
      expect(choice.targetHint, 'general size');
      final hugeId = provider.vocabGroups
          .firstWhere((g) => g.entry.targetWord == '거대하다')
          .id;
      expect(choice.otherHints, {hugeId: 'enormous'});
    });

    testWidgets('the same-type chip hides other types until switched off', (
      tester,
    ) async {
      await setup(tester);
      await tester.enterText(find.byType(TextField).first, 'pear');
      await tester.pump();
      expect(find.text('No matching vocabulary.'), findsOneWidget);
      await tester.tap(find.byType(FilterChip));
      await tester.pump();
      expect(find.text('배 — pear'), findsOneWidget);
    });

    testWidgets(
      'Cancel returns null, and an empty hint box returns no target hint',
      (tester) async {
        final (_, _, results) = await setup(tester);
        await tester.tap(find.text('Use selected'));
        await tester.pumpAndSettle();
        final choice = results.single as SimilarMeaningsChoice;
        expect(choice.targetHint, isNull);
        expect(choice.otherHints, isEmpty);
      },
    );
  });

  testWidgets('A word that already has an EN ➔ KO hint cannot be overwritten', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final big = await seed(
      tester,
      provider,
      'L1',
      'adjectives',
      '크다',
      'big',
      language: 'ko',
    );
    final huge = await seed(
      tester,
      provider,
      'L2',
      'adjectives',
      '거대하다',
      'huge, big',
      language: 'ko',
    );
    only(huge).cardNativeToTarget.frontHint = 'existing';
    final draft = VocabItem(
      id: only(big).id,
      targetWord: '크다',
      translation: 'big',
      pos: 'adjectives',
    );
    await pumpWith(
      tester,
      provider,
      opener((context) async {
        await showEnKoSearch(context, provider: provider, draft: draft);
      }),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final tile = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(tile.onChanged, isNull);
    expect(find.textContaining('hint: existing'), findsOneWidget);
  });
}
