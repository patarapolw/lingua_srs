import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/views/vocab/split_sense_dialog.dart';
import 'package:lingua_srs/views/vocab/split_update_dialog.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

const _lesson = '''
---
target: zh-CN
vocabulary:
  verbs:
    - zh: 行
      pinyin: xing2
      en: to walk; to go
      examples:
        - zh: 我们**行**走了很久。
          en: We **walked** for a long time.
        - zh: 我在银**行**工作。
          en: I work at a bank.
---
# Split senses
''';

const _hang = {
  'zh': '行',
  'en': 'row; firm',
  'reading': 'hang2',
  'notes': 'Read háng in 银行.',
  'examples_of_this_word': [2],
  'examples': [
    {'zh': '这家银**行**很大。', 'en': 'This **bank** is big.'},
  ],
};

/// [aiOk] for content that isn't Latin-1, such as Chinese.
http.Response _aiOk(Object content) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'choices': [
        {
          'message': {'content': jsonEncode(content)},
        },
      ],
    }),
  ),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUpAppHarness();

  Future<(AppProvider, VocabItem)> openEditor(
    WidgetTester tester, {
    Map<String, Object> prefs = const {'lingua_srs_deepseek_api_key': 'k'},
    http.Client? ai,
  }) async {
    final provider = await loadedProvider(tester, prefs);
    final lesson = (await tester.runAsync(() => provider.importYaml(_lesson)))!;
    provider.aiClient = ai;
    final xing = lesson.vocabularies.single;
    await pumpWith(
      tester,
      provider,
      opener(
        (context) => VocabEditDialog.show(context, xing, lessonId: lesson.id),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    return (provider, xing);
  }

  /// Skips the offer to update the word split from, which opens after a
  /// split-off sense is saved.
  Future<void> skipUpdate(WidgetTester tester) async {
    expect(find.byType(SplitUpdateDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SplitUpdateDialog),
        matching: find.widgetWithText(TextButton, 'Skip'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder splitItem() =>
      find.widgetWithText(PopupMenuItem<String>, 'Split off another sense…');

  /// Moves the test clock until the dialog stops asking: the request
  /// completes on the test clock, and the spinner keeps pumpAndSettle busy.
  Future<void> waitForSenses(WidgetTester tester) async {
    final spinner = find.descendant(
      of: find.byType(SplitSenseDialog),
      matching: find.byType(CircularProgressIndicator),
    );
    for (var i = 0; i < 100 && spinner.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(spinner, findsNothing, reason: 'the senses never came');
  }

  Future<void> splitAndWait(WidgetTester tester) async {
    await tester.tap(find.text('Split off another sense…'));
    await tester.pump();
    await waitForSenses(tester);
    await tester.pumpAndSettle();
  }

  testWidgets('the menu offers Copy as new word and Split off another sense', (
    tester,
  ) async {
    await openEditor(tester);
    expect(find.text('Copy as new word'), findsOneWidget);
    expect(tester.widget<PopupMenuItem<String>>(splitItem()).enabled, isTrue);
  });

  testWidgets('Split is off without a DeepSeek key', (tester) async {
    await openEditor(tester, prefs: const {});
    expect(tester.widget<PopupMenuItem<String>>(splitItem()).enabled, isFalse);
  });

  testWidgets('Split is gone with AI features turned off', (tester) async {
    await openEditor(
      tester,
      prefs: const {
        'lingua_srs_deepseek_api_key': 'k',
        'lingua_srs_show_ai': false,
      },
    );
    expect(find.text('Copy as new word'), findsOneWidget);
    expect(splitItem(), findsNothing);
  });

  testWidgets('a sense picked opens as a new word, saved beside the word', (
    tester,
  ) async {
    late String request;
    final (provider, xing) = await openEditor(
      tester,
      ai: MockClient((r) async {
        request = r.body;
        return _aiOk({
          'new_words': [_hang],
        });
      }),
    );
    await splitAndWait(tester);

    expect(request, contains('xing2'));
    expect(request, contains('我在银**行**工作。'));
    expect(find.text('Other senses of 行'), findsOneWidget);
    // One sense: already picked.
    await tester.tap(find.widgetWithText(FilledButton, 'Copy as new word'));
    await tester.pumpAndSettle();

    expect(find.text('Copy of 行'), findsOneWidget);
    final copy = find.byType(VocabEditDialog).last;
    expect(
      find.descendant(
        of: copy,
        matching: find.widgetWithText(TextField, 'hang2'),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: copy,
        matching: find.widgetWithText(FilledButton, 'Save'),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    await skipUpdate(tester);

    final words = provider.lessons.single.vocabularies;
    expect(words, hasLength(2));
    final added = words.last;
    expect(added.translation, 'row; firm');
    expect(added.reading, 'hang2');
    expect(added.cardTargetToNative.status, SrsStatus.isNew);
    expect(
      [
        for (final id in added.sentenceIds)
          provider.getSentenceById(id)!.targetText,
      ],
      ['我在银行工作。', '这家银行很大。'],
    );
    expect(xing.translation, 'to walk; to go');
    expect(xing.sentenceIds, hasLength(2));
    expect(find.text('Added "行" as a new word.'), findsOneWidget);
  });

  /// Splits off 行 háng and saves it as it comes, with the AI's [_hang].
  Future<(AppProvider, VocabItem)> splitOffHang(WidgetTester tester) async {
    final (provider, xing) = await openEditor(
      tester,
      ai: MockClient(
        (_) async => _aiOk({
          'new_words': [_hang],
        }),
      ),
    );
    await splitAndWait(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Copy as new word'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(VocabEditDialog).last,
        matching: find.widgetWithText(FilledButton, 'Save'),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    await skipUpdate(tester);
    return (provider, xing);
  }

  testWidgets('the split is recorded, with the sense the AI suggested (#478)', (
    tester,
  ) async {
    final (provider, xing) = await splitOffHang(tester);
    final hang = provider.lessons.single.vocabularies.last;
    final record = provider.splitHistory.single;
    expect(record.isAi, isTrue);
    expect(record.originalId, xing.id);
    expect(record.newId, hang.id);
    expect(record.lessonId, provider.lessons.single.id);
    expect(record.original.reading, 'xing2');
    expect(record.suggested?.meaning, 'row; firm');
    expect(record.saved.reading, 'hang2');
    // The new example, not the one copied from 行 xíng.
    expect(
      [
        for (final id in record.addedSentenceIds)
          provider.getSentenceById(id)!.targetText,
      ],
      ['这家银行很大。'],
    );
    expect(provider.isSplitPair(xing.id, hang.id), isTrue);
  });

  testWidgets("the snack bar's Undo takes the split back (#478)", (
    tester,
  ) async {
    final (provider, xing) = await splitOffHang(tester);
    final added = provider.splitHistory.single.addedSentenceIds.single;
    expect(find.text('Added "行" as a new word.'), findsOneWidget);

    await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(provider.lessons.single.vocabularies, [xing]);
    expect(provider.splitHistory, isEmpty);
    expect(provider.getSentenceById(added), isNull);
    expect(xing.sentenceIds, hasLength(2));
  });

  testWidgets('several senses: Copy is off until one is picked', (
    tester,
  ) async {
    await openEditor(
      tester,
      ai: MockClient(
        (_) async => _aiOk({
          'new_words': [
            _hang,
            {'zh': '行', 'en': 'capable; OK', 'reading': 'xing2'},
          ],
        }),
      ),
    );
    await splitAndWait(tester);

    final copy = find.widgetWithText(FilledButton, 'Copy as new word');
    expect(tester.widget<FilledButton>(copy).onPressed, isNull);
    await tester.tap(find.text('行 (xing2) — capable; OK'));
    await tester.pump();
    expect(tester.widget<FilledButton>(copy).onPressed, isNotNull);
  });

  group('after the editor closes, the senses are listed again', () {
    const capable = {'zh': '行', 'en': 'capable; OK', 'reading': 'xing2'};

    Future<(AppProvider, int Function())> openTwoSenses(
      WidgetTester tester,
    ) async {
      var calls = 0;
      final (provider, _) = await openEditor(
        tester,
        ai: MockClient((_) async {
          calls++;
          return _aiOk({
            'new_words': [_hang, capable],
          });
        }),
      );
      await splitAndWait(tester);
      return (provider, () => calls);
    }

    Finder copyButton() =>
        find.widgetWithText(FilledButton, 'Copy as new word');

    Future<void> pickAndCopy(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.tap(copyButton());
      await tester.pumpAndSettle();
      expect(find.text('Copy of 行'), findsOneWidget);
    }

    Future<void> saveCopy(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(VocabEditDialog).last,
          matching: find.widgetWithText(FilledButton, 'Save'),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await skipUpdate(tester);
    }

    RadioListTile<int> tile(WidgetTester tester, String label) =>
        tester.widget<RadioListTile<int>>(
          find.widgetWithText(RadioListTile<int>, label),
        );

    testWidgets('a second sense is picked without asking the AI again', (
      tester,
    ) async {
      final (provider, calls) = await openTwoSenses(tester);
      await pickAndCopy(tester, '行 (hang2) — row; firm');
      await saveCopy(tester);

      // The list again, from the first answer.
      expect(calls(), 1);
      expect(find.text('Other senses of 行'), findsOneWidget);
      expect(find.text('Added as a new word'), findsOneWidget);
      expect(tile(tester, '行 (hang2) — row; firm').enabled, isFalse);
      // The one left is already picked.
      expect(tester.widget<FilledButton>(copyButton()).onPressed, isNotNull);
      expect(find.widgetWithText(TextButton, 'Close'), findsOneWidget);

      await tester.tap(copyButton());
      await tester.pumpAndSettle();
      await saveCopy(tester);

      // Every sense added: the list doesn't open again.
      expect(calls(), 1);
      expect(find.byType(SplitSenseDialog), findsNothing);
      expect(
        [
          for (final word in provider.lessons.single.vocabularies)
            word.translation,
        ],
        ['to walk; to go', 'row; firm', 'capable; OK'],
      );
      expect(find.text('Added 2 new words from "行".'), findsOneWidget);
    });

    testWidgets('a copy cancelled lists the senses again, and Close ends', (
      tester,
    ) async {
      final (provider, calls) = await openTwoSenses(tester);
      await pickAndCopy(tester, '行 (xing2) — capable; OK');
      await tester.tap(
        find.descendant(
          of: find.byType(VocabEditDialog).last,
          matching: find.widgetWithText(OutlinedButton, 'Cancel'),
        ),
      );
      await tester.pumpAndSettle();

      expect(calls(), 1);
      expect(find.text('Other senses of 行'), findsOneWidget);
      expect(find.text('Added as a new word'), findsNothing);
      expect(tile(tester, '行 (xing2) — capable; OK').enabled, isTrue);

      await pickAndCopy(tester, '行 (hang2) — row; firm');
      await saveCopy(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Close'));
      await tester.pumpAndSettle();

      expect(find.byType(SplitSenseDialog), findsNothing);
      expect(provider.lessons.single.vocabularies, hasLength(2));
      expect(find.text('Added "行" as a new word.'), findsOneWidget);
    });
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openEditor(
      tester,
      ai: MockClient(
        (_) async => _aiOk({
          'new_words': [
            _hang,
            {
              'zh': '行',
              'en': 'capable; competent; OK, a long gloss to wrap',
              'notes': 'As in 你真行 and 不行, which say whether it works.',
            },
          ],
        }),
      ),
    );
    tester.view.physicalSize = const Size(360, 640);
    await tester.pump();
    await splitAndWait(tester);

    expect(tester.takeException(), isNull);
    final dialog = find.byType(SplitSenseDialog);
    for (final paragraph in tester.renderObjectList<RenderParagraph>(
      find.descendant(of: dialog, matching: find.byType(RichText)),
    )) {
      expect(paragraph.didExceedMaxLines, isFalse);
    }
    final copy = find.widgetWithText(FilledButton, 'Copy as new word');
    expect(tester.getRect(copy).right, lessThanOrEqualTo(360));
    expect(tester.getRect(copy).bottom, lessThanOrEqualTo(640));
  });

  testWidgets('says when the AI finds no other sense', (tester) async {
    await openEditor(
      tester,
      ai: MockClient((_) async => _aiOk({'new_words': <Object>[]})),
    );
    await splitAndWait(tester);

    expect(find.textContaining('found no other sense of "行"'), findsOneWidget);
    final copy = find.widgetWithText(FilledButton, 'Copy as new word');
    expect(tester.widget<FilledButton>(copy).onPressed, isNull);
  });

  testWidgets('an error offers Retry, and Retry asks again', (tester) async {
    var calls = 0;
    await openEditor(
      tester,
      ai: MockClient((_) async {
        calls++;
        return calls == 1
            ? http.Response('busy', 503)
            : _aiOk({
                'new_words': [_hang],
              });
      }),
    );
    await splitAndWait(tester);
    expect(find.textContaining('Could not get other senses'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await waitForSenses(tester);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('行 (hang2) — row; firm'), findsOneWidget);
  });
}
