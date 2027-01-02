import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_split_record.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/ai/split_update_suggestions.dart';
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
      en: to walk; row
      tts: 行走
      examples:
        - zh: 我们**行**走了很久。
          en: We **walked** for a long time.
        - zh: 我在银**行**工作。
          en: I work at a bank.
---
# Split senses
''';

void main() {
  setUpAppHarness();

  Future<(AppProvider, Lesson, VocabItem)> openEditor(
    WidgetTester tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(_lesson)))!;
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
    return (provider, lesson, xing);
  }

  Future<void> menu(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('More word actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, item));
    await tester.pumpAndSettle();
  }

  /// Copies 行 as a new word meaning "row" and saves it: the offer to
  /// update 行 opens.
  Future<void> copyAsRow(WidgetTester tester) async {
    await menu(tester, 'Copy as new word');
    final copy = find.byType(VocabEditDialog).last;
    await tester.enterText(
      find.descendant(
        of: copy,
        matching: find.widgetWithText(TextField, 'English *'),
      ),
      'row',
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
  }

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(SplitUpdateDialog), matching: finder);

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens after Copy as new word, with what 行 has now', (
    tester,
  ) async {
    await openEditor(tester);
    await copyAsRow(tester);

    expect(find.text('Update "行" too?'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('split-update-meaning')))
          .controller!
          .text,
      'to walk; row',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('split-update-reading')))
          .controller!
          .text,
      'xing2',
    );
    // A copy typed in by hand: both examples offered, none ticked.
    final ticks = tester.widgetList<CheckboxListTile>(
      inDialog(find.byType(CheckboxListTile)),
    );
    expect(ticks, hasLength(2));
    expect(ticks.every((tile) => tile.value == false), isTrue);
  });

  testWidgets('Skip changes nothing', (tester) async {
    final (provider, lesson, xing) = await openEditor(tester);
    await copyAsRow(tester);
    await tester.tap(inDialog(find.widgetWithText(TextButton, 'Skip')));
    await settle(tester);

    expect(find.byType(SplitUpdateDialog), findsNothing);
    expect(xing.translation, 'to walk; row');
    expect(xing.sentenceIds, hasLength(2));
    expect(provider.splitHistory.single.originalUpdate, isNull);
    expect(find.text('Added "行" as a new word.'), findsOneWidget);
  });

  testWidgets('Save narrows 行, moves the examples ticked, and leaves its '
      'editor with nothing to save', (tester) async {
    final (provider, lesson, xing) = await openEditor(tester);
    await copyAsRow(tester);
    final bank = provider
        .examplesSharedBy(provider.splitHistory.single)
        .firstWhere((sentence) => sentence.targetText == '我在银行工作。');

    await tester.enterText(
      find.byKey(const ValueKey('split-update-meaning')),
      'to walk',
    );
    await tester.enterText(
      find.byKey(const ValueKey('split-update-tts')),
      '行走',
    );
    await tester.tap(find.byKey(ValueKey('split-update-example-${bank.id}')));
    await tester.pump();
    await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Save')));
    await settle(tester);

    expect(xing.translation, 'to walk');
    expect(xing.ttsText, '行走');
    expect(xing.sentenceIds, isNot(contains(bank.id)));
    final row = lesson.vocabularies.last;
    expect(row.sentenceIds, contains(bank.id));
    expect(provider.splitHistory.single.originalUpdate?.movedSentenceIds, [
      bank.id,
    ]);
    // The editor of 行 shows what was saved, and closes without asking.
    final editor = find.byType(VocabEditDialog);
    expect(
      find.descendant(
        of: editor,
        matching: find.widgetWithText(TextField, 'to walk'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: editor, matching: find.text('我在银行工作。')),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
  });

  testWidgets('a kanji card: Save narrows its on\'yomi and kun\'yomi, in its '
      'editor too', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
---
target: ja
meaning: en
vocabulary:
  kanji:
    - target: 行
      onyomi: [コウ, ギョウ]
      kunyomi: [い.く, おこな.う]
      meaning: go, carry out
---
# Kanji
'''),
    ))!;
    final kou = lesson.vocabularies.single;
    expect(kou.isKanjiEntryIn(LanguageSupport.of('ja')), isTrue);
    await pumpWith(
      tester,
      provider,
      opener(
        (context) => VocabEditDialog.show(context, kou, lessonId: lesson.id),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await menu(tester, 'Copy as new word');
    final copy = find.byType(VocabEditDialog).last;
    await tester.enterText(
      find.descendant(
        of: copy,
        matching: find.widgetWithText(TextField, 'English *'),
      ),
      'carry out',
    );
    for (final (key, text) in [
      ('vocab-onyomi-field', 'ギョウ'),
      ('vocab-kunyomi-field', 'おこな.う'),
    ]) {
      await tester.enterText(
        find.descendant(of: copy, matching: find.byKey(ValueKey(key))),
        text,
      );
    }
    await tester.tap(
      find.descendant(
        of: copy,
        matching: find.widgetWithText(FilledButton, 'Save'),
      ),
    );
    await settle(tester);

    expect(find.text('The new card: ギョウ'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('split-update-meaning')),
      'go',
    );
    await tester.enterText(
      find.byKey(const ValueKey('split-update-onyomi')),
      'コウ',
    );
    await tester.enterText(
      find.byKey(const ValueKey('split-update-kunyomi')),
      'い.く',
    );
    await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Save')));
    await settle(tester);

    expect(kou.onyomi, 'コウ');
    expect(kou.kunyomi, 'い.く');
    expect(lesson.vocabularies.last.onyomi, 'ギョウ');
    final editor = find.byType(VocabEditDialog);
    String field(String key) => tester
        .widget<TextField>(
          find.descendant(of: editor, matching: find.byKey(ValueKey(key))),
        )
        .controller!
        .text;
    expect(field('vocab-onyomi-field'), 'コウ');
    expect(field('vocab-kunyomi-field'), 'い.く');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(VocabEditDialog), findsNothing);
  });

  testWidgets('a meaning left blank is required', (tester) async {
    final (_, _, xing) = await openEditor(tester);
    await copyAsRow(tester);
    await tester.enterText(
      find.byKey(const ValueKey('split-update-meaning')),
      ' ',
    );
    await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Save')));
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    expect(find.byType(SplitUpdateDialog), findsOneWidget);
    expect(xing.translation, 'to walk; row');
  });

  testWidgets('Update after split… opens it later, only on 行', (tester) async {
    final (provider, lesson, xing) = await openEditor(tester);
    await copyAsRow(tester);
    await tester.tap(inDialog(find.widgetWithText(TextButton, 'Skip')));
    await settle(tester);

    await menu(tester, 'Update after split…');
    expect(find.byType(SplitUpdateDialog), findsOneWidget);
    await tester.tap(inDialog(find.widgetWithText(TextButton, 'Skip')));
    await tester.pumpAndSettle();

    // The new word's own editor doesn't offer it.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    final row = lesson.vocabularies.last;
    await pumpWith(
      tester,
      provider,
      opener(
        (context) => VocabEditDialog.show(context, row, lessonId: lesson.id),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    expect(find.text('Update after split…'), findsNothing);
    expect(find.text('Undo split…'), findsOneWidget);
  });

  group('Suggest changes', () {
    final curry = Sentence(
      id: 'curry',
      targetText: 'このカレーは辛い。',
      translationText: 'This curry is spicy.',
    );
    final work = Sentence(
      id: 'work',
      targetText: '仕事が辛い。',
      translationText: 'Work is hard.',
    );
    VocabItem karai() => VocabItem(
      id: 'karai',
      targetWord: '辛い',
      translation: 'spicy; painful',
      reading: 'からい / つらい',
      variants: '鹹い / 辛い',
      pos: 'adjectives',
    );
    VocabItem tsurai() => VocabItem(
      id: 'tsurai',
      targetWord: '辛い',
      translation: 'painful',
      reading: 'つらい',
      pos: 'adjectives',
    );
    final record = VocabSplitRecord(
      id: 's',
      createdAt: DateTime.utc(2026),
      source: VocabSplitRecord.sourceAi,
      originalId: 'karai',
      original: const SplitSense(word: '辛い', meaning: 'spicy; painful'),
      newId: 'tsurai',
      lessonId: 'l',
      saved: const SplitSense(word: '辛い', meaning: 'painful', reading: 'つらい'),
    );
    const suggestion = SplitUpdateSuggestion(
      meaning: 'spicy',
      reading: 'からい',
      forms: {'variants': '鹹い'},
      tts: 'からい',
      hint: 'taste',
      newWordHint: 'feeling',
      examples: {'curry': false, 'work': true},
    );

    Future<void> open(
      WidgetTester tester, {
      required Future<SplitUpdateSuggestion> Function()? suggest,
      VocabItem? original,
      void Function(SplitOriginalChange? change)? onResult,
    }) => openDialog(
      tester,
      () => SplitUpdateDialog(
        record: record,
        original: original ?? karai(),
        newWord: tsurai(),
        examples: [curry, work],
        suggest: suggest,
      ),
      (result) => onResult?.call(result as SplitOriginalChange?),
    );

    String text(WidgetTester tester, String key) => tester
        .widget<TextField>(find.byKey(ValueKey('split-update-$key')))
        .controller!
        .text;
    bool? tick(WidgetTester tester, String id) => tester
        .widget<CheckboxListTile>(
          find.byKey(ValueKey('split-update-example-$id')),
        )
        .value;

    testWidgets('fills in every field and tick, says what was there, and '
        'saves only on Save', (tester) async {
      SplitOriginalChange? change;
      await open(
        tester,
        suggest: () async => suggestion,
        onResult: (result) => change = result,
      );
      expect(find.byKey(const ValueKey('split-update-tts')), findsNothing);
      await tester.tap(find.text('Suggest changes'));
      await tester.pumpAndSettle();

      expect(text(tester, 'meaning'), 'spicy');
      expect(text(tester, 'reading'), 'からい');
      expect(text(tester, 'variants'), '鹹い');
      expect(text(tester, 'tts'), 'からい');
      expect(text(tester, 'targetToNativeHint'), 'taste');
      expect(text(tester, 'new-hint'), 'feeling');
      expect(tick(tester, 'curry'), isFalse);
      expect(tick(tester, 'work'), isTrue);
      expect(find.textContaining('Was: spicy; painful'), findsOneWidget);
      expect(find.textContaining('Was: からい / つらい'), findsOneWidget);
      expect(find.textContaining('Was empty'), findsWidgets);
      expect(find.textContaining('Same as before'), findsWidgets);
      expect(find.textContaining('Filled in by the AI'), findsOneWidget);
      expect(change, isNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(change!.meaning, 'spicy');
      expect(change!.reading, 'からい');
      expect(change!.forms, {'variants': '鹹い'});
      expect(change!.ttsText, 'からい');
      expect(change!.details['targetToNativeHint'], 'taste');
      expect(change!.newWordDetails, {'targetToNativeHint': 'feeling'});
      expect(change!.move, ['work']);
    });

    testWidgets('leaves what the learner changed, and a hint already there', (
      tester,
    ) async {
      await open(
        tester,
        suggest: () async => suggestion,
        original: karai()..disambiguation = 'flavour',
      );
      await tester.enterText(
        find.byKey(const ValueKey('split-update-meaning')),
        'hot (food)',
      );
      final workTile = find.byKey(const ValueKey('split-update-example-work'));
      await tester.ensureVisible(workTile);
      await tester.tap(workTile);
      await tester.pump();
      await tester.ensureVisible(find.text('Suggest changes'));
      await tester.tap(find.text('Suggest changes'));
      await tester.pumpAndSettle();

      expect(text(tester, 'meaning'), 'hot (food)');
      expect(tick(tester, 'work'), isFalse);
      expect(tick(tester, 'curry'), isFalse);
      expect(text(tester, 'hint'), 'flavour');
      // The new word's goes in the same field, for both directions.
      expect(text(tester, 'new-hint'), 'feeling');
      expect(text(tester, 'reading'), 'からい');
    });

    testWidgets('waits, and offers it again after an error', (tester) async {
      var asked = 0;
      final first = Completer<SplitUpdateSuggestion>();
      await open(
        tester,
        suggest: () => ++asked == 1 ? first.future : Future.value(suggestion),
      );
      await tester.tap(find.text('Suggest changes'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      first.completeError(const FormatException('no answer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not get suggestions'), findsOneWidget);
      expect(text(tester, 'meaning'), 'spicy; painful');

      await tester.tap(find.text('Suggest changes'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not get suggestions'), findsNothing);
      expect(text(tester, 'meaning'), 'spicy');
    });

    testWidgets('without AI there is no button, and the hints are typed in', (
      tester,
    ) async {
      SplitOriginalChange? change;
      await open(tester, suggest: null, onResult: (r) => change = r);
      expect(find.text('Suggest changes'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('split-update-new-hint')),
        'feeling',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(change!.newWordDetails, {'targetToNativeHint': 'feeling'});
      expect(change!.meaning, 'spicy; painful');
    });

    for (final (name, size, scale) in [
      ('a phone with large text', const Size(360, 640), 1.3),
      ('the foldable unfolded', const Size(750, 832), 1.0),
      ('the foldable on its side', const Size(832, 750), 1.0),
      ('a desktop window', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('fits $name once filled in', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester, suggest: () async => suggestion);
        await tester.tap(find.text('Suggest changes'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final finder in [
          find.textContaining('Was: spicy; painful'),
          find.textContaining('Hints tell the two'),
          find.text('Suggest changes'),
          find.textContaining('Filled in by the AI'),
        ]) {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(of: finder, matching: find.byType(RichText)),
                )
                .didExceedMaxLines,
            isFalse,
          );
        }
        final save = tester.getRect(find.widgetWithText(FilledButton, 'Save'));
        expect(save.right, lessThanOrEqualTo(size.width));
        expect(save.bottom, lessThanOrEqualTo(size.height));
      });
    }

    testWidgets('from the word editor: asks the AI with the saved words, and '
        'Save changes both', (tester) async {
      final (provider, lesson, xing) = await openEditor(tester);
      await tester.runAsync(() => provider.setDeepSeekApiKey('k'));
      late String asked;
      provider.aiClient = MockClient((request) async {
        asked = utf8.decode(request.bodyBytes);
        final content = jsonEncode({
          'meaning': 'to walk',
          'reading': 'xing2',
          'tts': '行走',
          'hint': 'movement',
          'new_word_hint': 'a line',
          'examples_of_new_word_only': [2],
        });
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': content},
                },
              ],
            }),
          ),
          200,
        );
      });
      await copyAsRow(tester);
      await tester.tap(inDialog(find.text('Suggest changes')));
      await settle(tester);
      expect(asked, contains('我在银**行**工作。'));
      expect(xing.translation, 'to walk; row');
      await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Save')));
      await settle(tester);

      expect(xing.translation, 'to walk');
      expect(xing.cardTargetToNative.frontHint, 'movement');
      expect(xing.sentenceIds, hasLength(1));
      final row = lesson.vocabularies.last;
      expect(row.cardTargetToNative.frontHint, 'a line');
      expect(row.sentenceIds, hasLength(2));
      // Nothing left to save in the editor of 行.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsNothing);
    });
  });

  group('the dialog alone', () {
    final sentences = [
      Sentence(
        id: 'walk',
        targetText: '我们行走了很久。',
        translationText: 'We walked.',
      ),
      Sentence(
        id: 'bank',
        targetText: '我在银行工作，这是一个很长的句子，用来看它会不会换行。',
        translationText: 'I work at a bank, a long sentence to see it wrap.',
      ),
    ];
    final original = VocabItem(
      id: 'xing',
      targetWord: '行',
      translation: 'to walk; row; a long meaning to see the field',
      reading: 'xing2',
      traditional: '行',
      variants: '彳亍',
      pos: 'verbs',
    );
    final hang = VocabItem(
      id: 'hang',
      targetWord: '行',
      translation: 'row',
      reading: 'hang2',
      simplified: '行',
      pos: 'verbs',
    );
    VocabSplitRecord record(String source) => VocabSplitRecord(
      id: 's',
      createdAt: DateTime.utc(2026),
      source: source,
      originalId: 'xing',
      original: const SplitSense(word: '行', meaning: 'to walk; row'),
      newId: 'hang',
      lessonId: 'l',
      saved: const SplitSense(word: '行', meaning: 'row', reading: 'hang2'),
    );

    testWidgets('an AI split starts with its examples ticked', (tester) async {
      await openDialog(
        tester,
        () => SplitUpdateDialog(
          record: record(VocabSplitRecord.sourceAi),
          original: original,
          newWord: hang,
          examples: sentences,
        ),
        (_) {},
      );
      final ticks = tester.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(ticks.every((tile) => tile.value == true), isTrue);
      expect(find.text('The new word: hang2'), findsOneWidget);
    });

    testWidgets('only the fields either word has text in', (tester) async {
      SplitOriginalChange? change;
      final ship = VocabItem(
        id: 'ship',
        targetWord: '배',
        translation: 'ship',
        pos: 'nouns',
      )..disambiguation = 'vehicle';
      await openDialog(
        tester,
        () => SplitUpdateDialog(
          record: VocabSplitRecord.fromJson({
            ...record(VocabSplitRecord.sourceManual).toJson(),
            'saved': const SplitSense(word: '배', meaning: 'ship').toJson(),
          }),
          original: VocabItem(
            id: 'pear',
            targetWord: '배',
            translation: 'pear; ship',
            pos: 'nouns',
            notes: 'Also a belly.',
          ),
          newWord: ship,
          examples: const [],
        ),
        (result) => change = result as SplitOriginalChange?,
      );
      for (final key in ['meaning', 'hint', 'pos']) {
        expect(find.byKey(ValueKey('split-update-$key')), findsOneWidget);
      }
      expect(find.text('The new word: vehicle'), findsOneWidget);
      expect(find.text('The new word: ship'), findsOneWidget);
      // Not a field to compare with the new word's: left to the editor.
      expect(find.text('Also a belly.'), findsNothing);
      // Empty on both: left to the editor.
      for (final key in [
        'reading',
        'tts',
        'hanja',
        'variants',
        'targetToNativeHint',
        'nativeToTargetHint',
      ]) {
        expect(find.byKey(ValueKey('split-update-$key')), findsNothing);
      }
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.text('Examples to remove'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('split-update-hint')),
        'fruit',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(change!.forms, isEmpty);
      expect(change!.details, {'pos': 'nouns', 'hint': 'fruit'});
      expect(change!.reading, '');
      expect(change!.ttsText, isNull);
    });

    testWidgets('the forms either word has, with the new word\'s', (
      tester,
    ) async {
      SplitOriginalChange? change;
      await openDialog(
        tester,
        () => SplitUpdateDialog(
          record: record(VocabSplitRecord.sourceManual),
          original: original,
          newWord: hang,
          examples: sentences,
        ),
        (result) => change = result as SplitOriginalChange?,
      );
      // 行 has Traditional and Also written; the new word, Simplified.
      for (final field in ['simplified', 'traditional', 'variants']) {
        expect(find.byKey(ValueKey('split-update-$field')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('split-update-hanja')), findsNothing);
      expect(find.byKey(const ValueKey('split-update-kanji')), findsNothing);
      expect(find.text('The new word: 行'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Also written'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('split-update-variants')),
        '',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(change!.forms, {
        'simplified': '',
        'traditional': '行',
        'variants': '',
      });
    });

    testWidgets('a kanji card: its on\'yomi and kun\'yomi', (tester) async {
      VocabItem kanji(String id, String meaning, String on, String kun) =>
          VocabItem(
            id: id,
            targetWord: '行',
            translation: meaning,
            onyomi: on,
            kunyomi: kun,
            pos: 'character',
            isCharacter: true,
          );
      SplitOriginalChange? change;
      await openDialog(
        tester,
        () => SplitUpdateDialog(
          record: VocabSplitRecord.fromJson({
            ...record(VocabSplitRecord.sourceManual).toJson(),
            'saved': const SplitSense(
              word: '行',
              meaning: 'carry out',
              forms: {'onyomi': 'ギョウ', 'kunyomi': 'おこな.う'},
            ).toJson(),
          }),
          original: kanji('kou', 'go, carry out', 'コウ / ギョウ', 'い.く / おこな.う'),
          newWord: kanji('gyou', 'carry out', 'ギョウ', 'おこな.う'),
          examples: const [],
          language: 'ja',
        ),
        (result) => change = result as SplitOriginalChange?,
      );
      expect(find.textContaining('is now a kanji card of its own'), findsOne);
      expect(find.widgetWithText(TextField, "On'yomi"), findsOneWidget);
      expect(find.widgetWithText(TextField, "Kun'yomi"), findsOneWidget);
      expect(find.text('The new card: ギョウ'), findsOneWidget);
      expect(find.byKey(const ValueKey('split-update-tts')), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('split-update-onyomi')),
        'コウ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('split-update-kunyomi')),
        'い.く',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(change!.forms, {'onyomi': 'コウ', 'kunyomi': 'い.く'});
    });

    for (final (name, size, scale) in [
      ('a phone with large text', const Size(360, 640), 1.3),
      ('the foldable unfolded', const Size(750, 832), 1.0),
      ('a desktop window', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('fits $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openDialog(
          tester,
          () => SplitUpdateDialog(
            record: record(VocabSplitRecord.sourceAi),
            original: original,
            newWord: hang,
            examples: sentences,
          ),
          (_) {},
        );

        expect(tester.takeException(), isNull);
        // The test font draws each letter as a square, so it can't tell
        // whether a field's label fits on one line (AGENTS.md): the web
        // checks do, in a real font. The rest wraps.
        final labels = {
          for (final field in tester.widgetList<TextField>(
            find.descendant(
              of: find.byType(SplitUpdateDialog),
              matching: find.byType(TextField),
            ),
          ))
            field.decoration?.labelText,
        };
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(SplitUpdateDialog),
            matching: find.byType(RichText),
          ),
        )) {
          if (labels.contains(paragraph.text.toPlainText())) continue;
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: paragraph.text.toPlainText(),
          );
        }
        // The buttons stay on screen; the rest scrolls.
        final save = tester.getRect(find.widgetWithText(FilledButton, 'Save'));
        expect(save.right, lessThanOrEqualTo(size.width));
        expect(save.bottom, lessThanOrEqualTo(size.height));
        final last = find.byKey(const ValueKey('split-update-example-bank'));
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(tester.getRect(last).bottom, lessThanOrEqualTo(size.height));
        // Not stretched across a wide window.
        expect(
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(SplitUpdateDialog),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .width,
          lessThanOrEqualTo(640),
        );
      });
    }
  });
}
