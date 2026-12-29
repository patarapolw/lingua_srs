import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/views/lesson/lesson_list_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_merge_dialogs.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/models/vocab_merge_set.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/lesson/import_duplicates.dart';

import '../../support/app_harness.dart';
import '../../support/enter_api_key.dart';

void main() {
  setUpAppHarness();

  testWidgets(
    'Merge confirmation is disabled until acknowledged; most reviewed survives by default',
    (tester) async {
      Object? result;
      await openDialog(
        tester,
        () => ConfirmMergeDialog.pair(
          a: vg('a', '美しい', 'beautiful', reviews: 1),
          b: vg('b', '美しい', 'to be beautiful', reviews: 5),
        ),
        (r) => result = r,
      );
      final merge = find.widgetWithText(FilledButton, 'Merge');
      expect(tester.widget<FilledButton>(merge).onPressed, isNull);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(tester.widget<FilledButton>(merge).onPressed, isNotNull);
      await tester.tap(merge);
      await tester.pumpAndSettle();
      expect(result, ['b']);
    },
  );

  testWidgets(
    'Merge confirmation lets you keep the other one, and Cancel returns null',
    (tester) async {
      Object? result = 'unset';
      await openDialog(
        tester,
        () => ConfirmMergeDialog.pair(
          a: vg('a', '美しい', 'beautiful', reviews: 1),
          b: vg('b', '美しい', 'to be beautiful', reviews: 5),
        ),
        (r) => result = r,
      );
      await tester.tap(find.text('Keep progress of 美しい — beautiful'));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();
      expect(result, ['a']);

      result = 'unset';
      await openDialog(
        tester,
        () => ConfirmMergeDialog.pair(
          a: vg('a', '가', 'x', language: 'ko'),
          b: vg('b', '나', 'y', language: 'ko'),
        ),
        (r) => result = r,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    },
  );

  testWidgets(
    'Merge picker lists same-spelling words first and filters by search',
    (tester) async {
      Object? result;
      final current = vg('c', '大きい', 'big');
      await openDialog(
        tester,
        () => MergePickerDialog(
          current: current,
          groups: [
            current,
            vg('z', '小さい', 'small'),
            vg('s', '大きい', 'to be big'),
            vg('t', 'でかい', 'large'),
          ],
        ),
        (r) => result = r,
      );
      // The same spelling first, then the others by their labels.
      expect(pickerTitles(tester), [
        '大きい — to be big',
        'でかい — large',
        '小さい — small',
      ]);

      await tester.enterText(find.byType(TextField), 'small');
      await tester.pump();
      expect(find.byType(CheckboxListTile), findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('Merge selected (1)'));
      await tester.pumpAndSettle();
      expect([for (final g in result as List<VocabGroup>) g.id], ['z']);
    },
  );

  testWidgets('Suggest merges disables AI without a DeepSeek key', (
    tester,
  ) async {
    await pumpApp(tester);
    await openSuggestMerges(tester);
    await openMoreMergeOptions(tester);
    expect(suggestMergesTile(tester, 'Suggest with AI').enabled, isFalse);
    // Nothing merged yet.
    expect(suggestMergesTile(tester, 'Undo last merge').enabled, isFalse);
  });

  testWidgets('Suggest merges offers AI with a DeepSeek key', (tester) async {
    await pumpApp(tester, {'lingua_srs_deepseek_api_key': 'test-key'});
    await openSuggestMerges(tester);
    await openMoreMergeOptions(tester);
    expect(suggestMergesTile(tester, 'Suggest with AI').enabled, isTrue);
  });

  group('AI merge dialog', () {
    Future<(AppProvider, Lesson, Lesson)> setup(
      WidgetTester tester,
      MockClient client,
    ) async {
      final provider = await loadedProvider(tester, {
        'lingua_srs_deepseek_api_key': 'k',
      });
      final a = await seed(
        tester,
        provider,
        'L1',
        'adjectives',
        '美しい',
        'beautiful',
        reading: 'うつくしい',
      );
      final b = await seed(
        tester,
        provider,
        'L2',
        'adjectives',
        '美しい',
        'to be beautiful',
        reading: 'うつくしい',
      );
      provider.aiClient = client;
      await pumpWith(
        tester,
        provider,
        opener((c) => showAiMergeSuggestions(c)),
      );
      return (provider, a, b);
    }

    MockClient suggesting(
      List<int> counter,
      AppProvider Function() provider,
      Lesson Function() a,
      Lesson Function() b,
    ) => MockClient((request) async {
      counter.add(1);
      expect(
        request.body,
        isNot(contains('auto-')),
        reason: 'merge requests should use entry numbers, not ids',
      );
      return aiOk({
        'merges': [
          {
            'keep': 1,
            'merge': [2],
            'reason': 'same word',
          },
        ],
      });
    });

    testWidgets(
      'lists a suggestion and merges the ticked one after confirmation',
      (tester) async {
        final requests = <int>[];
        late Lesson a, b;
        late AppProvider provider;
        final client = suggesting(requests, () => provider, () => a, () => b);
        (provider, a, b) = await setup(tester, client);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(requests, hasLength(1));
        expect(find.textContaining('same word'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Merge selected (0)'),
          findsOneWidget,
        );

        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();
        await tester.tap(find.text('Merge selected (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Merge 1 vocabulary group(s)?'), findsOneWidget);
        expect(
          provider.mergeHistory,
          isEmpty,
        ); // nothing happens before confirming

        await tester.tap(find.widgetWithText(FilledButton, 'Merge 1'));
        await tester.pump();
        await waitFor(tester, () => provider.mergeHistory.length == 1);
        await tester.pumpAndSettle();

        expect(only(b).id, only(a).id);
        expect(provider.mergeHistory.single.source, 'ai');
        expect(find.text('Merged 1 group(s).'), findsOneWidget);
      },
    );

    testWidgets('cancelling the confirmation merges nothing', (tester) async {
      final requests = <int>[];
      late Lesson a, b;
      late AppProvider provider;
      (provider, a, b) = await setup(
        tester,
        suggesting(requests, () => provider, () => a, () => b),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('Merge selected (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(provider.mergeHistory, isEmpty);
      expect(only(b).id, isNot(only(a).id));
    });

    testWidgets('shows an empty state when the AI finds nothing', (
      tester,
    ) async {
      final requests = <int>[];
      final client = MockClient((_) async {
        requests.add(1);
        return aiOk({'merges': []});
      });
      await setup(tester, client);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
      expect(find.text('No duplicate vocabulary found.'), findsOneWidget);
    });

    testWidgets('shows an error with Retry, and Retry asks again', (
      tester,
    ) async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        if (calls == 1) return http.Response('boom', 500);
        return aiOk({
          'merges': [
            {
              'keep': 1,
              'merge': [2],
              'reason': 'same word',
            },
          ],
        });
      });
      final (_, _, _) = await setup(tester, client);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('DeepSeek request failed (500)'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.textContaining('same word'), findsOneWidget);
    });

    for (final size in const [
      Size(360, 640),
      Size(750, 832),
      Size(832, 750),
      Size(1440, 900),
    ]) {
      testWidgets('a later request that fails keeps the suggestions, and Retry '
          'adds the rest, at ${size.width.toInt()} × ${size.height.toInt()} '
          '(#659)', (tester) async {
        var calls = 0;
        final client = MockClient(
          (_) async => ++calls == 2
              ? http.Response('busy ' * 80, 503)
              : aiOk({
                  'merges': [
                    {
                      'keep': 1,
                      'merge': [2],
                      'reason': 'request $calls',
                    },
                  ],
                }),
        );
        final (provider, _, _) = await setup(tester, client);
        // 80 more pairs, so that it takes two requests.
        String words(String title, String meaning) =>
            lessonOfWords(title, 'ja', {
              'nouns': [
                for (var i = 0; i < 80; i++) ('語$i', 'ご$i', '$meaning $i'),
              ],
            });
        await tester.runAsync(() async {
          await provider.importYaml(words('Many', 'word'));
          await provider.importYaml(words('Again', 'thing'));
        });
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        final left = find.textContaining('12 words could not be checked');
        expect(left, findsOneWidget);
        expect(tester.takeException(), isNull);

        Future<void> show(String text) async {
          await tester.scrollUntilVisible(
            find.textContaining(text),
            100,
            scrollable: find
                .descendant(
                  of: find.byType(ListView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tester.pumpAndSettle();
        }

        await show('request 1');
        await tester.tap(find.textContaining('request 1'));
        await tester.pumpAndSettle();
        expect(find.text('Merge selected (1)'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Retry'),
          -100,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(calls, 3);
        expect(left, findsNothing);
        expect(find.text('Merge selected (1)'), findsOneWidget);
        await show('request 3');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a 401 hides the AI features until the key changes', (
      tester,
    ) async {
      var calls = 0;
      final client = MockClient(
        (_) async =>
            ++calls == 1 ? http.Response('bad key', 401) : aiOk({'merges': []}),
      );
      final (provider, _, _) = await setup(tester, client);
      expect(provider.canUseAi, isTrue);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final rejected = find.textContaining('Enter a new API key in Settings');
      expect(rejected, findsOneWidget);
      expect(provider.canUseAi, isFalse);
      // Retry can't work until there is a new key.
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('Enter new API key'));
      await tester.pumpAndSettle();
      await enterApiKey(tester, 'good');
      expect(provider.canUseAi, isTrue);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('No duplicate vocabulary found.'), findsOneWidget);
    });
  });

  group('Merge section in the edit dialog', () {
    Future<(AppProvider, Lesson, Lesson)> open(
      WidgetTester tester, {
      Map<String, Object> prefs = const {},
      http.Client? client,
    }) async {
      final provider = await loadedProvider(tester, prefs);
      final a = await seed(
        tester,
        provider,
        'L1',
        'adjectives',
        '美しい',
        'beautiful',
        reading: 'うつくしい',
      );
      final b = await seed(
        tester,
        provider,
        'L2',
        'adjectives',
        '美しい',
        'to be beautiful',
        reading: 'うつくしい',
      );
      provider.aiClient = client;
      await pumpWith(
        tester,
        provider,
        opener(
          (context) => VocabEditDialog.show(context, only(a), lessonId: a.id),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (provider, a, b);
    }

    testWidgets('is shown for a saved vocab, AI button only with a key', (
      tester,
    ) async {
      await open(tester);
      expect(
        find.text('Merge duplicates', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Merge with another word…', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Suggest merge with AI', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('shows the AI merge button when a DeepSeek key is set', (
      tester,
    ) async {
      await open(tester, prefs: {'lingua_srs_deepseek_api_key': 'k'});
      expect(
        find.text('Suggest merge with AI', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('is hidden for a vocab that is not saved yet', (tester) async {
      final provider = await loadedProvider(tester);
      await pumpWith(
        tester,
        provider,
        opener(
          (context) => VocabEditDialog.show(
            context,
            VocabItem(targetWord: '梨', translation: 'pear', pos: 'nouns'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Merge duplicates', skipOffstage: false), findsNothing);
    });

    testWidgets(
      'manual merge: pick, confirm with the warning, dialog closes, undo offered',
      (tester) async {
        final (provider, a, b) = await open(tester);
        await tester.ensureVisible(find.text('Merge with another word…'));
        await tester.tap(find.text('Merge with another word…'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('美しい — to be beautiful'));
        await tester.pump();
        await tester.tap(find.text('Merge selected (1)'));
        await tester.pumpAndSettle();
        expect(
          find.text('Unsaved changes in this edit form will be discarded.'),
          findsOneWidget,
        );

        final confirm = find.byType(ConfirmMergeDialog);
        await tester.tap(
          find.descendant(of: confirm, matching: find.byType(CheckboxListTile)),
        );
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: confirm,
            matching: find.widgetWithText(FilledButton, 'Merge'),
          ),
        );
        await tester.pump();
        await waitFor(tester, () => provider.mergeHistory.length == 1);
        await tester.pumpAndSettle();

        expect(only(b).id, only(a).id);
        expect(find.byType(VocabEditDialog), findsNothing);
        expect(find.textContaining('Merged'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
      },
    );

    testWidgets(
      'cancelling the picker keeps the edit dialog open and merges nothing',
      (tester) async {
        final (provider, a, b) = await open(tester);
        await tester.ensureVisible(find.text('Merge with another word…'));
        await tester.tap(find.text('Merge with another word…'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(MergePickerDialog),
            matching: find.text('Cancel'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(VocabEditDialog), findsOneWidget);
        expect(provider.mergeHistory, isEmpty);
        expect(only(b).id, isNot(only(a).id));
      },
    );

    testWidgets('AI merge: scoped suggestions, confirm, both dialogs close', (
      tester,
    ) async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        final user =
            ((jsonDecode(request.body) as Map<String, dynamic>)['messages']
                    as List)[1]['content']
                as String;
        expect(user, contains('美しい'));
        return aiOk({
          'merges': [
            {
              'keep': 1,
              'merge': [2],
              'reason': 'same word',
            },
          ],
        });
      });
      final (provider, a, b) = await open(
        tester,
        prefs: {'lingua_srs_deepseek_api_key': 'k'},
        client: client,
      );
      await tester.ensureVisible(find.text('Suggest merge with AI'));
      await tester.tap(find.text('Suggest merge with AI'));
      await tester.pumpAndSettle();

      expect(find.text('AI merge suggestions for 美しい'), findsOneWidget);
      expect(requests, 1);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog).last,
          matching: find.byType(CheckboxListTile),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Merge selected (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Merge 1'));
      await tester.pump();
      await waitFor(tester, () => provider.mergeHistory.length == 1);
      await tester.pumpAndSettle();

      expect(only(b).id, only(a).id);
      expect(provider.mergeHistory.single.source, 'ai');
      expect(find.byType(VocabEditDialog), findsNothing);
    });
  });

  testWidgets('Suggest merges: Undo last merge takes back the newest merge', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final l1 = await seed(
      tester,
      provider,
      'L1',
      'nouns',
      '梨',
      'pear',
      reading: 'なし',
    );
    final l2 = await seed(
      tester,
      provider,
      'L2',
      'nouns',
      '梨',
      'a pear',
      reading: 'なし',
    );
    final record = (await tester.runAsync(
      () => provider.mergeVocab(
        survivorId: only(l1).id,
        absorbedIds: [only(l2).id],
      ),
    ))!;
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);
    await openMoreMergeOptions(tester);

    await tester.tap(find.text('Undo last merge'));
    await tester.pump();
    await waitFor(tester, () => provider.mergeHistory.isEmpty);
    await tester.pumpAndSettle();
    expect(only(l2).id, isNot(only(l1).id));
    expect(find.text('Merge undone: ${record.label}'), findsOneWidget);
  });

  testWidgets('Find duplicates: a likely pair is merged once confirmed', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final l1 = await seed(
      tester,
      provider,
      'L1',
      'adjectives',
      '美しい',
      'beautiful',
      reading: 'うつくしい',
    );
    final l2 = await seed(
      tester,
      provider,
      'L2',
      'adjectives',
      '美しい',
      'to be beautiful',
      reading: 'うつくしい',
    );
    await seed(tester, provider, 'L3', 'nouns', '水', 'water', reading: 'みず');
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);

    final pairs = find.descendant(
      of: find.byType(DuplicateMergesDialog),
      matching: find.byType(CheckboxListTile),
    );
    expect(pairs, findsOneWidget);
    expect(find.textContaining('same word'), findsOneWidget);
    await tester.tap(pairs);
    await tester.pump();
    await tester.tap(find.text('Merge selected (1)'));
    await tester.pumpAndSettle();

    final confirm = find.byType(ConfirmMergeDialog);
    await tester.tap(
      find.descendant(of: confirm, matching: find.byType(CheckboxListTile)),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: confirm,
        matching: find.widgetWithText(FilledButton, 'Merge'),
      ),
    );
    await tester.pump();
    await waitFor(tester, () => provider.mergeHistory.length == 1);
    await tester.pumpAndSettle();
    expect(only(l2).id, only(l1).id);
    expect(find.textContaining('Merged'), findsOneWidget);
  });

  /// The pairs Find duplicates lists, as their two titles and badge.
  List<String> duplicateRows(WidgetTester tester) => [
    for (final tile in tester.widgetList<CheckboxListTile>(
      find.descendant(
        of: find.byType(DuplicateMergesDialog),
        matching: find.byType(CheckboxListTile),
      ),
    ))
      '${(tile.title! as Text).data} / ${(tile.subtitle! as Text).data}',
  ];

  testWidgets('Find duplicates: a Japanese conjugated form is similar (#517)', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    for (final (title, word, meaning, reading) in [
      ('L1', '食べる', 'to eat', 'たべる'),
      ('L2', '食べました', 'ate', 'たべました'),
      ('L3', '橋', 'bridge', 'はし'),
      ('L4', '箸', 'chopsticks', 'はし'),
    ]) {
      await seed(
        tester,
        provider,
        title,
        'verbs',
        word,
        meaning,
        reading: reading,
      );
    }
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);

    // 橋 and 箸 only sound alike.
    expect(duplicateRows(tester), ['食べる — to eat / 食べました — ate\nsimilar word']);
  });

  testWidgets('Find duplicates: Chinese reduplication, not heteronyms (#517)', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    for (final (title, word, meaning, reading) in [
      ('L1', '看', 'to look', 'kan4'),
      ('L2', '看看', 'to have a look', 'kan4kan5'),
      ('L3', '行', 'to walk', 'xing2'),
      ('L4', '行', 'a row', 'hang2'),
    ]) {
      await seed(
        tester,
        provider,
        title,
        'verbs',
        word,
        meaning,
        language: 'zh-CN',
        reading: reading,
      );
    }
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);

    // 行 xíng and 行 háng are two words written alike.
    expect(duplicateRows(tester), [
      '看 — to look / 看看 — to have a look\n'
          'similar word, similar meaning',
    ]);
  });

  testWidgets('Find duplicates leaves out words split apart (#478)', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final l1 = await seed(
      tester,
      provider,
      'L1',
      'adjectives',
      '美しい',
      'beautiful',
      reading: 'うつくしい',
    );
    final l2 = await seed(
      tester,
      provider,
      'L2',
      'adjectives',
      '美しい',
      'to be beautiful',
      reading: 'うつくしい',
    );
    await tester.runAsync(
      () => provider.recordSplit(
        original: only(l1),
        word: only(l2),
        lessonId: l2.id,
      ),
    );
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);

    expect(
      find.descendant(
        of: find.byType(DuplicateMergesDialog),
        matching: find.byType(CheckboxListTile),
      ),
      findsNothing,
    );
    expect(
      find.text('No likely duplicates. Search for a word instead.'),
      findsOneWidget,
    );
  });

  testWidgets('Find duplicates merges with AI features turned off', (
    tester,
  ) async {
    final provider = await loadedProvider(tester, {
      'lingua_srs_deepseek_api_key': 'test-key',
      'lingua_srs_show_ai': false,
    });
    expect(provider.showAi, isFalse);
    final l1 = await seed(
      tester,
      provider,
      'L1',
      'nouns',
      '梨',
      'pear',
      reading: 'なし',
    );
    final l2 = await seed(
      tester,
      provider,
      'L2',
      'nouns',
      '梨',
      'a pear',
      reading: 'なし',
    );
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);
    await openMoreMergeOptions(tester);
    expect(find.text('Undo last merge'), findsOneWidget);
    expect(find.text('Suggest with AI'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DuplicateMergesDialog),
        matching: find.byType(CheckboxListTile),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Merge selected (1)'));
    await tester.pumpAndSettle();
    final confirm = find.byType(ConfirmMergeDialog);
    await tester.tap(
      find.descendant(of: confirm, matching: find.byType(CheckboxListTile)),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: confirm,
        matching: find.widgetWithText(FilledButton, 'Merge'),
      ),
    );
    await tester.pump();
    await waitFor(tester, () => provider.mergeHistory.length == 1);
    await tester.pumpAndSettle();
    expect(only(l2).id, only(l1).id);
  });

  testWidgets('Find duplicates fills a phone screen without the keyboard', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await pumpWith(tester, provider, opener(showSuggestMerges));
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);
    final dialog = tester.getSize(find.byType(AlertDialog));
    expect(dialog.width, greaterThanOrEqualTo(400 - 2 * 12));
    expect(dialog.height, greaterThan(600));
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byType(DuplicateMergesDialog),
        matching: find.byType(TextField),
      ),
    );
    expect(field.autofocus, isFalse);
  });

  testWidgets('Find duplicates: a searched word opens the merge picker', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    await seed(tester, provider, 'L1', 'nouns', '水', 'water', reading: 'みず');
    await seed(tester, provider, 'L2', 'nouns', '火', 'fire', reading: 'ひ');
    await pumpWith(tester, provider, opener(showSuggestMerges));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitForDuplicates(tester);
    expect(
      find.text('No likely duplicates. Search for a word instead.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'water');
    await tester.pumpAndSettle();
    await tester.tap(find.text('水 — water'));
    await tester.pumpAndSettle();
    expect(find.byType(MergePickerDialog), findsOneWidget);
    expect(find.text('Merge "水 — water" with…'), findsOneWidget);
  });

  testWidgets('Undo on the lesson list takes back the newest merge first', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final l1 = await seed(
      tester,
      provider,
      'L1',
      'adjectives',
      '美しい',
      'beautiful',
      reading: 'うつくしい',
    );
    final l2 = await seed(
      tester,
      provider,
      'L2',
      'adjectives',
      '美しい',
      'to be beautiful',
      reading: 'うつくしい',
    );
    final l3 = await seed(
      tester,
      provider,
      'L3',
      'adjectives',
      '美しい',
      'lovely',
      reading: 'うつくしい',
    );
    late VocabMergeRecord newest;
    await tester.runAsync(() async {
      await provider.mergeVocab(
        survivorId: only(l1).id,
        absorbedIds: [only(l2).id],
      );
      newest = (await provider.mergeVocab(
        survivorId: only(l1).id,
        absorbedIds: [only(l3).id],
      ))!;
    });
    expect(lessonListUndo(provider)?.merge?.id, newest.id);
    expect(lessonListUndo(provider)?.label, 'Undo merge: ${newest.label}');

    await pumpWith(tester, provider, opener(undoOnLessonList));
    await tester.tap(find.text('open'));
    await tester.pump();
    await waitFor(tester, () => provider.mergeHistory.length == 1);
    await tester.pumpAndSettle();

    expect(only(l3).id, isNot(only(l1).id)); // newest merge undone
    expect(only(l2).id, only(l1).id); // older one still merged
    expect(find.text('Merge undone.'), findsOneWidget);
  });

  testWidgets('Merge picker suggests likely duplicates before typing', (
    tester,
  ) async {
    final current = vg('cur', '아름답다', 'beautiful', language: 'ko');
    await openDialog(
      tester,
      () => MergePickerDialog(
        current: current,
        groups: [
          current,
          vg('zzz', '크다', 'big', language: 'ko'),
          vg('same', '아름답다', 'to be beautiful', language: 'ko'),
          vg('variant', '아름답고', 'pretty', language: 'ko'),
          vg('meaning', '예쁘다', 'beautiful', language: 'ko'),
        ],
      ),
      (_) {},
    );
    expect(find.text('Suggestions'), findsOneWidget);
    expect(find.text('All other words'), findsOneWidget);
    // Rows are built lazily: check the visible suggestions first...
    expect(pickerTitles(tester).take(3), [
      '아름답다 — to be beautiful',
      '아름답고 — pretty',
      '예쁘다 — beautiful',
    ]);
    expect(find.textContaining('same word'), findsOneWidget);
    expect(find.textContaining('similar word'), findsOneWidget);
    expect(find.textContaining('same meaning'), findsNWidgets(2));

    // ...then scroll to the "All other words" section.
    await tester.scrollUntilVisible(
      find.text('크다 — big'),
      100,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('크다 — big'), findsOneWidget);
    expect(find.text('All other words'), findsOneWidget);
  });

  testWidgets('Merge picker searches Korean variants and English', (
    tester,
  ) async {
    final current = vg('cur', '아름답다', 'beautiful', language: 'ko');
    await openDialog(
      tester,
      () => MergePickerDialog(
        current: current,
        groups: [
          current,
          vg('same', '아름답다', 'to be beautiful', language: 'ko'),
          vg('variant', '아름답고', 'pretty', language: 'ko'),
          vg('meaning', '예쁘다', 'beautiful', language: 'ko'),
        ],
      ),
      (_) {},
    );
    List<String?> titles() => pickerTitles(tester);

    await tester.enterText(find.byType(TextField), '아름답습니다');
    await tester.pump();
    expect(titles(), containsAll(['아름답다 — to be beautiful', '아름답고 — pretty']));
    expect(titles(), isNot(contains('예쁘다 — beautiful')));
    expect(
      find.text('Suggestions'),
      findsNothing,
    ); // headers only before typing

    await tester.enterText(find.byType(TextField), 'pretty');
    await tester.pump();
    expect(titles(), ['아름답고 — pretty']);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(find.text('No matching vocabulary.'), findsOneWidget);
  });
  group('Batch merge', () {
    Future<void> tickUnderstood(WidgetTester tester) async {
      // A batch can be taller than the screen: the box is at the bottom.
      await tester.ensureVisible(
        find.byKey(const ValueKey('merge-understood')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('merge-understood')));
      await tester.pump();
    }

    testWidgets('a pair where one word has no reviews asks nothing', (
      tester,
    ) async {
      Object? result;
      await openDialog(
        tester,
        () => ConfirmMergeDialog.pair(
          a: vg('a', '美しい', 'beautiful'),
          b: vg('b', '美しい', 'to be beautiful', reviews: 3),
        ),
        (r) => result = r,
      );
      expect(find.byType(RadioListTile<String>), findsNothing);
      expect(
        find.text('Keep progress of 美しい — to be beautiful'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('merge-auto-resolve')), findsNothing);
      await tickUnderstood(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();
      expect(result, ['b']);
    });

    testWidgets('several words: radios only for the ones with reviews', (
      tester,
    ) async {
      Object? result;
      await openDialog(
        tester,
        () => ConfirmMergeDialog(
          sets: [
            VocabMergeSet([
              vg('a', '大きい', 'big', reviews: 2),
              vg('b', '大きい', 'large', reviews: 4),
              vg('c', '大きい', 'huge'),
            ]),
          ],
        ),
        (r) => result = r,
      );
      expect(find.byType(RadioListTile<String>), findsNWidgets(2));
      expect(find.text('Also merged, no reviews: 大きい — huge'), findsOneWidget);
      await tester.tap(find.text('Keep progress of 大きい — big'));
      await tickUnderstood(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();
      expect(result, ['a']);
    });

    testWidgets(
      'resolve the rest keeps touched choices and the most reviewed elsewhere',
      (tester) async {
        Object? result;
        await openDialog(
          tester,
          () => ConfirmMergeDialog(
            sets: [
              VocabMergeSet([
                vg('a1', '가', 'x', reviews: 5, language: 'ko'),
                vg('a2', '가', 'y', reviews: 1, language: 'ko'),
              ]),
              VocabMergeSet([
                vg('b1', '나', 'x', reviews: 1, language: 'ko'),
                vg('b2', '나', 'y', reviews: 5, language: 'ko'),
              ]),
              VocabMergeSet([
                vg('c1', '다', 'x', language: 'ko'),
                vg('c2', '다', 'y', language: 'ko'),
              ]),
            ],
          ),
          (r) => result = r,
        );
        expect(find.text('Merge 3 groups?'), findsOneWidget);
        expect(find.byType(RadioListTile<String>), findsNWidgets(4));
        expect(find.text('Keep progress of 다 — x'), findsOneWidget);

        await tester.tap(find.text('Keep progress of 가 — y'));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('merge-auto-resolve')));
        await tester.pump();
        // The touched choice stays; the other one is resolved and hidden.
        expect(find.byType(RadioListTile<String>), findsNWidgets(2));
        expect(find.text('Keep progress of 나 — y'), findsOneWidget);

        await tickUnderstood(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Merge 3'));
        await tester.pumpAndSettle();
        expect(result, ['a2', 'b2', 'c1']);
      },
    );

    testWidgets('the picker returns every ticked word, in the order ticked', (
      tester,
    ) async {
      Object? result;
      final current = vg('c', '大きい', 'big');
      await openDialog(
        tester,
        () => MergePickerDialog(
          current: current,
          groups: [
            current,
            vg('s', '大きい', 'to be big'),
            vg('t', 'でかい', 'large'),
          ],
        ),
        (r) => result = r,
      );
      final merge = find.widgetWithText(FilledButton, 'Merge selected (0)');
      expect(tester.widget<FilledButton>(merge).onPressed, isNull);
      await tester.tap(find.text('でかい — large'));
      await tester.pump();
      // A search keeps what was ticked.
      await tester.enterText(find.byType(TextField), 'to be');
      await tester.pump();
      await tester.tap(find.text('大きい — to be big'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.tap(find.text('Merge selected (2)'));
      await tester.pumpAndSettle();
      expect([for (final g in result as List<VocabGroup>) g.id], ['t', 's']);
    });

    testWidgets('the edit dialog merges several words into one', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final a = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        '梨',
        'pear',
        reading: 'なし',
      );
      final b = await seed(
        tester,
        provider,
        'L2',
        'nouns',
        '梨',
        'a pear',
        reading: 'なし',
      );
      final c = await seed(
        tester,
        provider,
        'L3',
        'nouns',
        '梨',
        'the pear',
        reading: 'なし',
      );
      await pumpWith(
        tester,
        provider,
        opener(
          (context) => VocabEditDialog.show(context, only(a), lessonId: a.id),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Merge with another word…'));
      await tester.tap(find.text('Merge with another word…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('梨 — a pear'));
      await tester.tap(find.text('梨 — the pear'));
      await tester.pump();
      await tester.tap(find.text('Merge selected (2)'));
      await tester.pumpAndSettle();

      await tickUnderstood(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmMergeDialog),
          matching: find.widgetWithText(FilledButton, 'Merge'),
        ),
      );
      await tester.pump();
      await waitFor(tester, () => provider.mergeHistory.length == 1);
      await tester.pumpAndSettle();

      expect(only(b).id, only(a).id);
      expect(only(c).id, only(a).id);
      expect(provider.mergeHistory.single.entries, hasLength(2));
    });

    /// A 360 by 640 dp phone with the system font at 130%.
    void narrowPhone(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    /// [finder] is on screen across its whole width, and its text, if any,
    /// isn't cut short.
    void expectFits(WidgetTester tester, Finder finder) {
      for (final element in finder.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(rect.left, greaterThanOrEqualTo(0), reason: '$element');
        expect(rect.right, lessThanOrEqualTo(360), reason: '$element');
      }
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: finder, matching: find.byType(RichText)),
      )) {
        expect(paragraph.didExceedMaxLines, isFalse);
      }
    }

    testWidgets('on a narrow phone, the picker rows and button fit', (
      tester,
    ) async {
      narrowPhone(tester);
      final current = vg('c', '梨', 'pear');
      await openDialog(
        tester,
        () => MergePickerDialog(
          current: current,
          groups: [current, vg('s', '梨', 'a pear'), vg('t', '梨', 'the pear')],
        ),
        (_) {},
      );
      // The picker starts with likely duplicates; a search lists both.
      await tester.enterText(find.byType(TextField), '梨');
      await tester.pump();
      for (final word in ['梨 — a pear', '梨 — the pear']) {
        await tester.scrollUntilVisible(
          find.text(word),
          40,
          scrollable: find
              .descendant(
                of: find.byType(MergePickerDialog),
                matching: find.byType(Scrollable),
              )
              .last,
        );
        await tester.pump();
        await tester.tap(find.text(word));
        await tester.pump();
      }

      expect(tester.takeException(), isNull);
      expectFits(tester, find.byType(CheckboxListTile));
      expectFits(
        tester,
        find.widgetWithText(FilledButton, 'Merge selected (2)'),
      );
    });

    testWidgets(
      'on a narrow phone, Find duplicates and its confirm fit, and scroll',
      (tester) async {
        final provider = await loadedProvider(tester);
        for (final (title, word, reading, meaning) in [
          ('L1', '水', 'みず', 'water'),
          ('L2', '水', 'みず', 'the water'),
          ('L3', '大きい', 'おおきい', 'big'),
          ('L4', '大きい', 'おおきい', 'to be big'),
        ]) {
          await seed(
            tester,
            provider,
            title,
            'nouns',
            word,
            meaning,
            reading: reading,
          );
        }
        await pumpWith(tester, provider, opener(showSuggestMerges));
        narrowPhone(tester);
        await tester.pump();
        await tester.tap(find.text('open'));
        await tester.pump();
        await waitForDuplicates(tester);

        final pairs = find.descendant(
          of: find.byType(DuplicateMergesDialog),
          matching: find.byType(CheckboxListTile),
        );
        expect(pairs, findsNWidgets(2));
        expectFits(tester, pairs);
        await tester.tap(pairs.first);
        await tester.tap(pairs.last);
        await tester.pump();
        final merge = find.widgetWithText(FilledButton, 'Merge selected (2)');
        final cancel = find.descendant(
          of: find.byType(DuplicateMergesDialog),
          matching: find.widgetWithText(TextButton, 'Cancel'),
        );
        expectFits(tester, merge);
        expectFits(tester, cancel);
        // Both buttons fit, beside each other or stacked. Where they sit
        // can't be checked here: the test font draws every letter as a
        // square, much wider than a phone's font.
        expect(tester.takeException(), isNull);

        await tester.tap(merge);
        await tester.pumpAndSettle();
        expect(find.text('Merge 2 groups?'), findsOneWidget);
        // The confirm fits the screen and scrolls to what is below.
        expect(
          tester.getSize(find.byType(AlertDialog).last).height,
          lessThanOrEqualTo(640),
        );
        expect(
          find.descendant(
            of: find.byType(ConfirmMergeDialog),
            matching: find.byType(Scrollable),
          ),
          findsWidgets,
        );
        await tickUnderstood(tester);
        expectFits(tester, find.byKey(const ValueKey('merge-understood')));
        expectFits(tester, find.widgetWithText(FilledButton, 'Merge 2'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Undo on the snack bar takes back every merge of a batch', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final p1 = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        '梨',
        'pear',
        reading: 'なし',
      );
      final p2 = await seed(
        tester,
        provider,
        'L2',
        'nouns',
        '梨',
        'a pear',
        reading: 'なし',
      );
      final w1 = await seed(
        tester,
        provider,
        'L3',
        'nouns',
        '水',
        'water',
        reading: 'みず',
      );
      final w2 = await seed(
        tester,
        provider,
        'L4',
        'nouns',
        '水',
        'the water',
        reading: 'みず',
      );
      await pumpWith(tester, provider, opener(showSuggestMerges));
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitForDuplicates(tester);
      final pairs = find.descendant(
        of: find.byType(DuplicateMergesDialog),
        matching: find.byType(CheckboxListTile),
      );
      await tester.tap(pairs.first);
      await tester.tap(pairs.last);
      await tester.pump();
      await tester.tap(find.text('Merge selected (2)'));
      await tester.pumpAndSettle();
      await tickUnderstood(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge 2'));
      await tester.pump();
      await waitFor(tester, () => provider.mergeHistory.length == 2);
      await tester.pumpAndSettle();
      expect(only(p2).id, only(p1).id);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
      await tester.pump();
      await waitFor(tester, () => provider.mergeHistory.isEmpty);
      await tester.pumpAndSettle();

      expect(only(p2).id, isNot(only(p1).id));
      expect(only(w2).id, isNot(only(w1).id));
    });

    testWidgets('Find duplicates merges ticked pairs after one confirm', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final p1 = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        '梨',
        'pear',
        reading: 'なし',
      );
      final p2 = await seed(
        tester,
        provider,
        'L2',
        'nouns',
        '梨',
        'a pear',
        reading: 'なし',
      );
      final w1 = await seed(
        tester,
        provider,
        'L3',
        'nouns',
        '水',
        'water',
        reading: 'みず',
      );
      final w2 = await seed(
        tester,
        provider,
        'L4',
        'nouns',
        '水',
        'the water',
        reading: 'みず',
      );
      await pumpWith(tester, provider, opener(showSuggestMerges));
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitForDuplicates(tester);

      final pairs = find.descendant(
        of: find.byType(DuplicateMergesDialog),
        matching: find.byType(CheckboxListTile),
      );
      expect(pairs, findsNWidgets(2));
      await tester.tap(pairs.first);
      await tester.tap(pairs.last);
      await tester.pump();
      await tester.tap(find.text('Merge selected (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Merge 2 groups?'), findsOneWidget);
      expect(provider.mergeHistory, isEmpty);

      await tickUnderstood(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge 2'));
      await tester.pump();
      await waitFor(tester, () => provider.mergeHistory.length == 2);
      await tester.pumpAndSettle();
      expect(only(p2).id, only(p1).id);
      expect(only(w2).id, only(w1).id);
      expect(find.text('Merged 2 groups.'), findsOneWidget);
    });
  });

  group('Duplicate words, before an import (#501)', () {
    VocabGroup jaWord(String id, String meaning, {int reviews = 0}) =>
        VocabGroup(
          id: id,
          entry: VocabItem(
            id: id,
            targetWord: '食べる',
            reading: 'たべる',
            translation: meaning,
            pos: 'verbs',
          ),
          reviews: reviews,
        )..lessonTitles.add(id == 'old' ? 'Food' : 'More food');

    ImportDuplicate pairOf({int newReviews = 0, int oldReviews = 0}) => (
      incoming: jaWord('new', 'eat; consume', reviews: newReviews),
      other: jaWord('old', 'to eat', reviews: oldReviews),
    );

    /// Opens [askImportDuplicates] for [pairs]; its answer goes in [answer].
    Future<void> ask(
      WidgetTester tester,
      List<ImportDuplicate> pairs,
      void Function(Object?) answer,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  answer(await askImportDuplicates(context, pairs)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    List<({String survivorId, List<String> absorbedIds})> merges(
      Object? answer,
    ) => answer! as List<({String survivorId, List<String> absorbedIds})>;

    testWidgets('lists each pair ticked; one tap merges them, keeping the '
        'saved word when neither has reviews', (tester) async {
      Object? answer = 'unset';
      await ask(tester, [pairOf()], (a) => answer = a);

      expect(find.text('Duplicate words'), findsOneWidget);
      expect(find.text('食べる (たべる) — eat; consume'), findsOneWidget);
      expect(find.text('Same as 食べる (たべる) — to eat\nin Food'), findsOneWidget);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      await tester.tap(find.text('Import and merge (1)'));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmMergeDialog), findsNothing);
      expect(merges(answer).single.survivorId, 'old');
      expect(merges(answer).single.absorbedIds, ['new']);
    });

    testWidgets('the word with reviews keeps its progress, unasked', (
      tester,
    ) async {
      Object? answer = 'unset';
      await ask(tester, [pairOf(newReviews: 4)], (a) => answer = a);
      await tester.tap(find.text('Import and merge (1)'));
      await tester.pumpAndSettle();
      expect(merges(answer).single.survivorId, 'new');
    });

    testWidgets('asks whose progress to keep when both have reviews; Cancel '
        'goes back to the list', (tester) async {
      Object? answer = 'unset';
      await ask(tester, [
        pairOf(newReviews: 4, oldReviews: 2),
      ], (a) => answer = a);
      await tester.tap(find.text('Import and merge (1)'));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmMergeDialog), findsOneWidget);
      expect(find.textContaining('Nothing is saved yet'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ImportDuplicatesDialog), findsOneWidget);
      expect(answer, 'unset');

      await tester.tap(find.text('Import and merge (1)'));
      await tester.pumpAndSettle();
      final confirm = find.byType(ConfirmMergeDialog);
      await tester.tap(find.text('Keep progress of 食べる — to eat'));
      await tester.tap(
        find
            .descendant(of: confirm, matching: find.byType(CheckboxListTile))
            .last,
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: confirm,
          matching: find.widgetWithText(FilledButton, 'Merge'),
        ),
      );
      await tester.pumpAndSettle();
      expect(merges(answer).single.survivorId, 'old');
    });

    testWidgets('unticked, Import keeps both; Back imports nothing', (
      tester,
    ) async {
      Object? answer = 'unset';
      await ask(tester, [pairOf()], (a) => answer = a);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await tester.pumpAndSettle();
      expect(answer, isEmpty);

      await ask(tester, [pairOf()], (a) => answer = a);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(answer, isNull);
    });

    testWidgets('asks nothing when there is no pair', (tester) async {
      Object? answer = 'unset';
      await ask(tester, const [], (a) => answer = a);
      expect(find.byType(ImportDuplicatesDialog), findsNothing);
      expect(answer, isEmpty);
    });

    // Pairs enough to scroll.
    final many = <ImportDuplicate>[
      for (var i = 0; i < 8; i++)
        (
          incoming: vg('new$i', '食べる$i', 'eat; consume; have a meal ($i)'),
          other: vg('old$i', '食べる$i', 'to eat ($i)'),
        ),
    ];

    Future<void> openMany(WidgetTester tester) =>
        openDialog(tester, () => ImportDuplicatesDialog(pairs: many), (_) {});

    testWidgets('on a narrow phone, the rows and buttons fit, and scroll', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openMany(tester);

      expect(tester.takeException(), isNull);
      final dialog = find.byType(ImportDuplicatesDialog);
      final list = find
          .descendant(of: dialog, matching: find.byType(Scrollable))
          .last;
      // At this text size the text above the pairs may fill the list: the
      // pairs are below it.
      await tester.scrollUntilVisible(
        find.text('食べる0 — eat; consume; have a meal (0)'),
        80,
        scrollable: list,
      );
      await tester.pumpAndSettle();
      for (final finder in [
        find.descendant(of: dialog, matching: find.byType(CheckboxListTile)),
        find.widgetWithText(TextButton, 'Back'),
        find.widgetWithText(FilledButton, 'Import and merge (8)'),
      ]) {
        expect(finder, findsWidgets);
        for (final element in finder.evaluate()) {
          final rect = tester.getRect(find.byWidget(element.widget));
          expect(rect.left, greaterThanOrEqualTo(0), reason: '$element');
          expect(rect.right, lessThanOrEqualTo(360), reason: '$element');
        }
      }
      // The last pair can be scrolled to and unticked.
      final last = find.text('食べる7 — eat; consume; have a meal (7)');
      await tester.scrollUntilVisible(last, 80, scrollable: list);
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      await tester.pump();
      expect(find.text('Import and merge (7)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('in a desktop window, the list keeps to a readable width', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await openMany(tester);

      expect(tester.takeException(), isNull);
      final rows = find.descendant(
        of: find.byType(ImportDuplicatesDialog),
        matching: find.byType(CheckboxListTile),
      );
      expect(tester.getSize(rows.first).width, lessThanOrEqualTo(520));
    });
  });
}

/// The words listed in the merge picker, in order.
List<String?> pickerTitles(WidgetTester tester) => tester
    .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
    .map((t) => (t.title as Text?)?.data)
    .toList();
