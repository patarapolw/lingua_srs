import 'package:material_ui/material_ui.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/views/lesson/lesson_detail_view.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:lingua_srs/widgets/markdown/markdown_content.dart';
import 'package:lingua_srs/widgets/markdown/markdown_notes_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/providers/app_provider.dart';

import '../../support/app_harness.dart';
import '../../support/emphasis_field_helpers.dart';

void main() {
  setUpAppHarness();

  group('Add vocabulary dialog', () {
    Future<(AppProvider, VocabItem)> openAdd(
      WidgetTester tester, {
      List<Sentence> pool = const [],
      String language = 'ja',
    }) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
        language: language,
      );
      for (final sentence in pool) {
        await tester.runAsync(() => provider.addSentenceToPool(sentence));
      }
      final draft = VocabItem(targetWord: '', translation: '', pos: '');
      await pumpWith(
        tester,
        provider,
        opener(
          (context) => VocabEditDialog.show(
            context,
            draft,
            lessonId: lesson.id,
            isNew: true,
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (provider, draft);
    }

    /// Types [word], its [reading], [meaning] and [pos] into the open dialog.
    Future<void> fill(
      WidgetTester tester, {
      String word = '',
      String reading = '',
      String meaning = '',
      String pos = '',
    }) async {
      Future<void> type(String label, String text) async {
        if (text.isEmpty) return;
        await tester.enterText(find.widgetWithText(TextField, label), text);
      }

      await type('Japanese *', word);
      await type('Reading', reading);
      await type('English *', meaning);
      await type('Part of speech *', pos);
      await tester.pump();
    }

    /// Save when it writes to storage (new examples join the pool).
    Future<void> saveAndWait(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      for (
        var i = 0;
        i < 50 && find.byType(VocabEditDialog).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
    }

    Finder inSentenceDialog(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(TextField, label),
    );

    /// Selects [start]–[end] of the [label] field of the open dialog and taps
    /// [button] (Emphasize or Remove emphasis) in its selection toolbar.
    Future<void> toggleEmphasis(
      WidgetTester tester,
      String label,
      int start,
      int end, {
      String button = 'Emphasize',
    }) async {
      await selectWithToolbar(tester, inSentenceDialog(label), start, end);
      await tester.tap(toolbarButton(button));
      await tester.pump();
    }

    /// Unlocks the text of a pool sentence in the open example editor.
    Future<void> unlockText(WidgetTester tester) async {
      await tester.tap(find.text('Edit text'));
      await tester.pump();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
    }

    /// The row of an example (linked or picked from the pool). Other tiles in
    /// the dialog, such as the collapsed TTS one, are ListTiles too.
    Finder exampleTile() => find.byKey(const ValueKey('example-card')).first;

    /// The TTS text is collapsed; opens the tile (inside the sentence dialog
    /// when [inDialog] is set).
    Future<void> expandTts(WidgetTester tester, {bool inDialog = false}) async {
      final title = find.text('Text-to-speech');
      await tester.tap(
        inDialog
            ? find.descendant(of: find.byType(AlertDialog), matching: title)
            : title,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('its close and clear buttons have tooltips', (tester) async {
      await openAdd(
        tester,
        pool: [
          Sentence(targetText: 'りんごが好きです', translationText: 'I like apples'),
        ],
      );
      await fill(tester, word: 'りんご');

      await tester.tap(find.byTooltip('Add from pool'));
      await tester.pumpAndSettle();
      expect(find.text('Select examples from the pool'), findsOneWidget);
      // The dialog's close button and the picker's.
      expect(find.byTooltip('Close'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.byTooltip('Clear search'), findsNothing);

      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      expect(find.text('Select examples from the pool'), findsNothing);

      // The word typed is asked about before it is dropped (#280).
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsNothing);
      // The controllers are disposed a second after their routes close.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('has a title and the fields of a new word', (tester) async {
      await openAdd(tester);

      expect(find.text('Add vocabulary'), findsOneWidget);
      // The word, its reading, meaning, audio, TTS text and notes, plus the
      // required part of speech.
      expect(find.widgetWithText(TextField, 'Japanese *'), findsOneWidget);
      // The reading shows when adding a word too (#514); the language's other
      // forms wait, folded, in Other forms.
      expect(find.widgetWithText(TextField, 'Reading'), findsOneWidget);
      expect(find.text('Other forms'), findsOneWidget);
      expect(find.text('Kanji, Also written'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Kanji'), findsNothing);
      // The TTS text is collapsed until opened, to keep the dialog short.
      expect(find.text('Text-to-speech'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'TTS text (optional)'),
        findsNothing,
      );
      final tts = find.widgetWithText(
        TextField,
        'TTS text (optional)',
        skipOffstage: false,
      );
      expect(tts, findsOneWidget);
      // An example in the lesson's language, not Korean's (#514).
      final decoration = tester.widget<TextField>(tts).decoration!;
      expect(decoration.hintText, 'e.g. みっつ for 3つ');
      expect(
        decoration.helperText,
        'Spoken instead of the word when there is no recording.',
      );
      expect(find.widgetWithText(TextField, 'English *'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Audio URL'), findsOneWidget);
      expect(find.text('Add vocab note'), findsOneWidget);
      expect(find.text('Examples (0)'), findsOneWidget);
      expect(find.byTooltip('Add from pool'), findsOneWidget);
      expect(find.byTooltip('Create new sentence'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Part of speech *'),
        findsOneWidget,
      );
      for (final hidden in [
        'ID',
        'Front hint, both directions',
        'JA ➔ EN',
        'EN ➔ JA (cloze)',
      ]) {
        expect(
          find.text(hidden, skipOffstage: false),
          findsNothing,
          reason: hidden,
        );
      }
      for (final korean in ['Korean', '세 개']) {
        expect(
          find.textContaining(korean, skipOffstage: false),
          findsNothing,
          reason: korean,
        );
      }
    });

    testWidgets('saves the reading and other forms with the new word (#514)', (
      tester,
    ) async {
      final (_, draft) = await openAdd(tester);
      await fill(
        tester,
        word: 'すし',
        reading: 'すし',
        meaning: 'sushi',
        pos: 'nouns',
      );
      await tester.tap(find.text('Other forms'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Kanji'), '寿司');
      await tester.enterText(
        find.widgetWithText(TextField, 'Also written'),
        '鮨',
      );
      await save(tester);

      expect(find.byType(VocabEditDialog), findsNothing);
      expect(draft.targetWord, 'すし');
      expect(draft.reading, 'すし');
      expect(draft.kanji, '寿司');
      expect(draft.variants, '鮨');
    });

    testWidgets('in a Korean lesson, adding offers Hanja and a Korean TTS '
        'example, and no reading', (tester) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        '사과',
        'apple',
        language: 'ko',
      );
      final draft = VocabItem(targetWord: '', translation: '', pos: '');
      await pumpWith(
        tester,
        provider,
        opener(
          (context) => VocabEditDialog.show(
            context,
            draft,
            lessonId: lesson.id,
            isNew: true,
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Korean *'), findsOneWidget);
      // Hangul is how a Korean word is read: no reading field.
      expect(find.widgetWithText(TextField, 'Reading'), findsNothing);
      expect(find.text('Hanja, Also written'), findsOneWidget);
      final tts = find.widgetWithText(
        TextField,
        'TTS text (optional)',
        skipOffstage: false,
      );
      expect(
        tester.widget<TextField>(tts).decoration!.hintText,
        'e.g. 세 개 for 3개',
      );

      await tester.enterText(find.widgetWithText(TextField, 'Korean *'), '학생');
      await tester.enterText(
        find.widgetWithText(TextField, 'English *'),
        'student',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Part of speech *'),
        'nouns',
      );
      await tester.tap(find.text('Other forms'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Hanja'), '學生');
      await save(tester);

      expect(draft.targetWord, '학생');
      expect(draft.hanja, '學生');
    });

    testWidgets('part of speech starts empty and is required', (tester) async {
      final (_, draft) = await openAdd(tester);
      final pos = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Part of speech *'),
      );
      expect(pos.controller!.text, isEmpty);

      await fill(tester, word: '梨', reading: 'なし', meaning: 'pear');
      await save(tester);

      expect(find.text('Required'), findsOneWidget);
      expect(find.byType(VocabEditDialog), findsOneWidget);
      expect(draft.targetWord, isEmpty);
    });

    testWidgets('the word and its meaning are required too', (tester) async {
      await openAdd(tester);
      await fill(tester, pos: 'nouns');
      await save(tester);

      expect(find.text('Required'), findsNWidgets(2));
      expect(find.byType(VocabEditDialog), findsOneWidget);
    });

    testWidgets('saves a new word without a duplicate warning', (tester) async {
      final (_, draft) = await openAdd(tester);
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await save(tester);

      expect(find.byType(VocabEditDialog), findsNothing);
      expect(find.text('Similar vocabulary exists'), findsNothing);
      expect(draft.targetWord, '梨');
      expect(draft.reading, 'なし');
      expect(draft.pos, 'nouns');
    });

    testWidgets('starts in the word field and saves on Ctrl+S', (tester) async {
      final (_, draft) = await openAdd(tester);
      final word = find.descendant(
        of: find.widgetWithText(TextField, 'Japanese *'),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(word).focusNode.hasFocus, isTrue);

      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byType(VocabEditDialog), findsNothing);
      expect(draft.targetWord, '梨');
      expect(draft.translation, 'pear');
    });

    testWidgets('Ctrl+Enter checks the required fields like Save', (
      tester,
    ) async {
      await openAdd(tester);
      await fill(tester, word: '梨', reading: 'なし');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.text('Required'), findsNWidgets(2));
      expect(find.byType(VocabEditDialog), findsOneWidget);
    });

    testWidgets('saves the TTS text, audio and notes with the new word', (
      tester,
    ) async {
      final (_, draft) = await openAdd(tester);
      await fill(
        tester,
        word: '3つ',
        reading: 'みっつ',
        meaning: 'three things',
        pos: 'numbers',
      );
      await expandTts(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'TTS text (optional)'),
        'みっつ',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Audio URL'),
        'https://example.com/three.mp3',
      );
      await tester.ensureVisible(find.text('Add vocab note'));
      await tester.tap(find.text('Add vocab note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              (widget.decoration?.hintText ?? '').startsWith('Markdown notes'),
        ),
        'Counting things, read みっつ.',
      );
      await save(tester);

      expect(draft.ttsText, 'みっつ');
      expect(draft.speechText, 'みっつ');
      expect(draft.audioUrl, 'https://example.com/three.mp3');
      expect(draft.notes, 'Counting things, read みっつ.');
    });

    testWidgets('a blank TTS text leaves speech on the word', (tester) async {
      final (_, draft) = await openAdd(tester);
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await save(tester);

      expect(draft.ttsText, isNull);
      expect(draft.speechText, '梨');
    });

    Sentence recordedSentence() => Sentence(
      targetText: '梨とりんごを食べます',
      translationText: 'I eat a pear and an apple',
      audioUrl: 'https://example.com/fruit.mp3',
    );

    testWidgets('each example can use its recording or TTS', (tester) async {
      final pooled = recordedSentence();
      final (provider, _) = await openAdd(tester, pool: [pooled]);
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      final useRecording = find.widgetWithText(FilterChip, 'Use recording');
      expect(tester.widget<FilterChip>(useRecording).selected, isTrue);
      await tester.tap(useRecording);
      await tester.pump();
      expect(tester.widget<FilterChip>(useRecording).selected, isFalse);
      expect(pooled.useAudio, isTrue, reason: 'applied on Save, not before');

      await saveAndWait(tester);

      final saved = provider.sentences.firstWhere(
        (s) => s.targetText == '梨とりんごを食べます',
      );
      expect(saved.useAudio, isFalse);
      expect(saved.audioUrl, 'https://example.com/fruit.mp3');
      expect(saved.playableAudioUrl, isNull);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('cancelling leaves an example on its recording', (
      tester,
    ) async {
      final pooled = recordedSentence();
      await openAdd(tester, pool: [pooled]);
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.tap(find.widgetWithText(FilterChip, 'Use recording'));
      await tester.pump();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(pooled.useAudio, isTrue);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('an example without a recording has no choice', (tester) async {
      await openAdd(
        tester,
        pool: [
          Sentence(targetText: '梨とりんごを食べます', translationText: 'I eat fruit'),
        ],
      );
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      expect(exampleTile(), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Use recording'), findsNothing);
    });

    testWidgets('a new example can be set to TTS before the word is saved', (
      tester,
    ) async {
      final (provider, _) = await openAdd(tester);

      await tester.tap(find.byTooltip('Create new sentence'));
      await tester.pumpAndSettle();
      await tester.enterText(inSentenceDialog('Sentence'), '**3つ**ください');
      await tester.enterText(
        inSentenceDialog('Audio URL'),
        'https://e.com/3.mp3',
      );
      await tester.enterText(
        inSentenceDialog('English translation'),
        'Three, please',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilterChip, 'Use recording'));
      await tester.pump();
      await fill(
        tester,
        word: '3つ',
        reading: 'みっつ',
        meaning: 'three things',
        pos: 'numbers',
      );
      await saveAndWait(tester);

      final added = provider.sentences.firstWhere(
        (s) => s.targetText == '3つください',
      );
      expect(added.useAudio, isFalse);
      expect(added.audioUrl, 'https://e.com/3.mp3');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the Audio URL and TTS sections sit together, URL first', (
      tester,
    ) async {
      await openAdd(tester);

      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final pos = top(find.widgetWithText(TextField, 'Part of speech *'));
      final url = top(find.widgetWithText(TextField, 'Audio URL'));
      final tts = top(find.text('Text-to-speech'));
      expect(pos, lessThan(url));
      expect(url, lessThan(tts));
      expect(
        top(find.widgetWithText(TextField, 'Japanese *')),
        lessThan(pos),
        reason: 'TTS no longer sits under the word field',
      );
    });

    testWidgets('a recording can be switched off without losing its URL', (
      tester,
    ) async {
      final (_, draft) = await openAdd(tester);
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      expect(find.text('Use this recording'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Audio URL'),
        'https://example.com/pear.mp3',
      );
      await tester.pump();
      final checkbox = find.byType(CheckboxListTile);
      expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);

      await tester.tap(checkbox);
      await tester.pump();
      await save(tester);

      expect(draft.audioUrl, 'https://example.com/pear.mp3');
      expect(draft.useAudio, isFalse);
      expect(draft.playableAudioUrl, isNull);
    });

    testWidgets(
      'suggests pool sentences for the typed word and links the pick',
      (tester) async {
        final (provider, draft) = await openAdd(
          tester,
          pool: [
            Sentence(targetText: '梨を食べます', translationText: 'I eat a pear'),
          ],
        );
        final before = provider.sentences.length;
        expect(find.text('Suggested from the pool'), findsNothing);

        await fill(
          tester,
          word: '梨',
          reading: 'なし',
          meaning: 'pear',
          pos: 'nouns',
        );
        expect(find.text('Suggested from the pool'), findsOneWidget);
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();
        expect(find.text('Examples (1)'), findsOneWidget);
        expect(find.text('Suggested from the pool'), findsNothing);

        await save(tester);
        expect(
          provider.sentences.length,
          before,
          reason: 'nothing new in the pool',
        );
        expect(draft.sentenceIds, [
          provider.sentences.firstWhere((s) => s.targetText == '梨を食べます').id,
        ]);
      },
    );

    testWidgets('finds pool sentences with a French word in another form', (
      tester,
    ) async {
      await openAdd(
        tester,
        language: 'fr',
        pool: [
          Sentence(targetText: 'Nous mangeons.', translationText: 'We eat.'),
          Sentence(targetText: 'Il dort.', translationText: 'He sleeps.'),
        ],
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'French *'),
        'manger',
      );
      await tester.pump();
      expect(find.text('Suggested from the pool'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsOneWidget);

      await tester.tap(find.byTooltip('Add from pool'));
      await tester.pumpAndSettle();
      final picker = find.byType(BottomSheet);
      Finder shown(String text) => find.descendant(
        of: picker,
        matching: find.textContaining(text, findRichText: true),
      );
      expect(shown('mangeons'), findsWidgets);
      expect(shown('dort'), findsNothing);
    });

    testWidgets('a new sentence already in the pool offers the existing one', (
      tester,
    ) async {
      final (provider, _) = await openAdd(
        tester,
        pool: [Sentence(targetText: '梨を食べます', translationText: 'I eat a pear')],
      );
      final before = provider.sentences.length;

      await tester.tap(find.byTooltip('Create new sentence'));
      await tester.pumpAndSettle();
      await tester.enterText(inSentenceDialog('Sentence'), '**梨**を食べます');
      await tester.enterText(
        inSentenceDialog('English translation'),
        'I eat a pear',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.text('Sentence already exists'), findsOneWidget);
      await tester.tap(find.text('Use existing'));
      await tester.pumpAndSettle();
      expect(find.text('Examples (1)'), findsOneWidget);
      expect(provider.sentences.length, before);

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a new example joins the pool only when the word is saved', (
      tester,
    ) async {
      final (provider, draft) = await openAdd(tester);
      final before = provider.sentences.length;

      await tester.tap(find.byTooltip('Create new sentence'));
      await tester.pumpAndSettle();
      await tester.enterText(inSentenceDialog('Sentence'), '**3つ**ください');
      await expandTts(tester, inDialog: true);
      await tester.enterText(
        inSentenceDialog('TTS text (optional)'),
        'みっつください',
      );
      await tester.enterText(
        inSentenceDialog('English translation'),
        'Three, please',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.text('Examples (1)'), findsOneWidget);
      expect(provider.sentences.length, before, reason: 'still only a draft');

      await fill(
        tester,
        word: '3つ',
        reading: 'みっつ',
        meaning: 'three things',
        pos: 'numbers',
      );
      await saveAndWait(tester);

      expect(provider.sentences.length, before + 1);
      final added = provider.sentences.firstWhere(
        (s) => s.targetText == '3つください',
      );
      expect(added.ttsText, 'みっつください');
      expect(draft.sentenceIds, [added.id]);

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('cancelling discards new examples', (tester) async {
      final (provider, draft) = await openAdd(tester);
      final before = provider.sentences.length;

      await tester.tap(find.byTooltip('Create new sentence'));
      await tester.pumpAndSettle();
      await tester.enterText(inSentenceDialog('Sentence'), '**3つ**ください');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove example'));
      await tester.pump();
      expect(find.text('Examples (0)'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(provider.sentences.length, before);
      expect(draft.sentenceIds, isEmpty);

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('tapping an example edits its emphasis with several segments', (
      tester,
    ) async {
      final (provider, draft) = await openAdd(
        tester,
        pool: [
          Sentence(
            targetText: '梨とりんごを食べます',
            translationText: 'I eat a pear and an apple',
          ),
        ],
      );
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.tap(exampleTile());
      await tester.pumpAndSettle();
      expect(find.text('Edit Example'), findsOneWidget);
      // A pool sentence opens with its text locked; only emphasis changes.
      expect(
        tester.widget<TextField>(inSentenceDialog('Sentence')).readOnly,
        isTrue,
      );
      // りんご is at 6–9 of the suggested `**梨**とりんごを食べます`.
      await toggleEmphasis(tester, 'Sentence', 6, 9);
      expect(
        tester.widget<TextField>(inSentenceDialog('Sentence')).controller!.text,
        '**梨**と**りんご**を食べます',
      );
      expect(find.textContaining('Cloze: (___)と(___)を食べます'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();

      final pooled = provider.sentences.firstWhere(
        (s) => s.translationText == 'I eat a pear and an apple',
      );
      expect(draft.sentenceEmphasis, isEmpty, reason: 'applied on Save');

      await saveAndWait(tester);
      // The pool keeps the plain text; the marking is the word's own. The
      // translation also gets a suggested emphasis for the typed meaning.
      expect(pooled.targetText, '梨とりんごを食べます');
      expect(pooled.translationText, 'I eat a pear and an apple');
      expect(draft.sentenceIds, [pooled.id]);
      expect(draft.targetTextFor(pooled), '**梨**と**りんご**を食べます');
      expect(draft.translationTextFor(pooled), 'I eat a **pear** and an apple');
      expect(draft.clozeFor(pooled), '(___)と(___)を食べます');

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    for (final meaning in ['to go', 'go', '(coll.) to go']) {
      testWidgets('the verb "$meaning" is suggested in the translation, '
          'opened or only linked', (tester) async {
        final (provider, draft) = await openAdd(
          tester,
          pool: [
            Sentence(
              targetText: '来年京都に行く',
              translationText: 'I am going to Kyoto',
            ),
          ],
        );
        await fill(
          tester,
          word: '行く',
          reading: 'いく',
          meaning: meaning,
          pos: 'Verbs',
        );
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();

        await tester.tap(exampleTile());
        await tester.pumpAndSettle();
        expect(find.text('I am **going** to Kyoto'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Cancel'),
          ),
        );
        await tester.pumpAndSettle();

        await saveAndWait(tester);
        final pooled = provider.sentences.firstWhere(
          (s) => s.translationText == 'I am going to Kyoto',
        );
        expect(draft.translationTextFor(pooled), 'I am **going** to Kyoto');

        // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('cancelling the example editor leaves the sentence alone', (
      tester,
    ) async {
      final (provider, _) = await openAdd(
        tester,
        pool: [
          Sentence(targetText: '梨とりんごを食べます', translationText: 'I eat fruit'),
        ],
      );
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.tap(exampleTile());
      await tester.pumpAndSettle();
      await unlockText(tester);
      await tester.enterText(inSentenceDialog('Sentence'), '**梨**とりんごを食べました');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      await save(tester);

      final pooled = provider.sentences.firstWhere(
        (s) => s.translationText == 'I eat fruit',
      );
      expect(pooled.targetText, '梨とりんごを食べます');

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the example editor needs ** in the sentence', (tester) async {
      await openAdd(
        tester,
        pool: [
          Sentence(targetText: '梨とりんごを食べます', translationText: 'I eat fruit'),
        ],
      );
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.tap(exampleTile());
      await tester.pumpAndSettle();
      // 梨 is at 2–3 of the suggested `**梨**とりんごを食べます`.
      await toggleEmphasis(tester, 'Sentence', 2, 3, button: 'Remove emphasis');
      expect(
        tester.widget<TextField>(inSentenceDialog('Sentence')).controller!.text,
        '梨とりんごを食べます',
      );

      expect(
        find.textContaining('Wrap the word being studied in ** **'),
        findsOneWidget,
      );
      final apply = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Apply'),
      );
      expect(apply.onPressed, isNull);
    });

    testWidgets('the example editor fields start one line tall', (
      tester,
    ) async {
      await openAdd(
        tester,
        pool: [
          Sentence(targetText: '梨とりんごを食べます', translationText: 'I eat fruit'),
        ],
      );
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.tap(exampleTile());
      await tester.pumpAndSettle();

      for (final label in ['Sentence', 'Translation']) {
        final field = tester.widget<TextField>(inSentenceDialog(label));
        expect(field.minLines, 1, reason: label);
      }
      expect(find.text('Japanese sentence'), findsNothing);

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
      'the Add Example notes start as a button and can be previewed',
      (tester) async {
        await openAdd(tester);

        await tester.tap(find.byTooltip('Create new sentence'));
        await tester.pumpAndSettle();
        final inDialog = find.byType(AlertDialog);
        expect(
          find.descendant(of: inDialog, matching: find.text('Preview')),
          findsNothing,
        );
        await tester.tap(
          find.descendant(
            of: inDialog,
            matching: find.text('Add sentence note'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: inDialog,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is TextField &&
                  (widget.decoration?.hintText ?? '').startsWith(
                    'Markdown notes',
                  ),
            ),
          ),
          'Eat **slowly**',
        );
        await tester.tap(
          find.descendant(of: inDialog, matching: find.text('Preview')),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: inDialog, matching: find.byType(MarkdownContent)),
          findsOneWidget,
        );
      },
    );

    testWidgets('a new example without ** is not added', (tester) async {
      final (provider, _) = await openAdd(tester);
      final before = provider.sentences.length;

      await tester.tap(find.byTooltip('Create new sentence'));
      await tester.pumpAndSettle();
      await tester.enterText(inSentenceDialog('Sentence'), '3つください');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Wrap the word being studied in ** **'),
        findsOneWidget,
      );
      expect(find.text('Examples (0)'), findsOneWidget);
      expect(provider.sentences.length, before);
    });

    testWidgets('editing the text of an example changes the shared sentence', (
      tester,
    ) async {
      final (provider, draft) = await openAdd(
        tester,
        pool: [
          Sentence(targetText: '梨とりんごを食べます', translationText: 'I eat fruit'),
        ],
      );
      await fill(
        tester,
        word: '梨',
        reading: 'なし',
        meaning: 'pear',
        pos: 'nouns',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();

      await tester.tap(exampleTile());
      await tester.pumpAndSettle();
      await unlockText(tester);
      await tester.enterText(inSentenceDialog('Sentence'), '**梨**とりんごを食べました');
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();
      await saveAndWait(tester);

      final pooled = provider.sentences.singleWhere(
        (s) => s.translationText == 'I eat fruit',
      );
      expect(pooled.targetText, '梨とりんごを食べました');
      expect(draft.targetTextFor(pooled), '**梨**とりんごを食べました');

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
      'the example editor warns when other words share the sentence',
      (tester) async {
        final (provider, _) = await openAdd(
          tester,
          pool: [
            Sentence(targetText: '梨とりんごを食べます', translationText: 'I eat fruit'),
          ],
        );
        final sentence = provider.sentences.singleWhere(
          (s) => s.translationText == 'I eat fruit',
        );
        provider.lessons.first.vocabularies.first.sentenceIds.add(sentence.id);
        await fill(
          tester,
          word: '梨',
          reading: 'なし',
          meaning: 'pear',
          pos: 'nouns',
        );
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();

        await tester.tap(exampleTile());
        await tester.pumpAndSettle();

        // While the text is locked only the emphasis can change, which is
        // this word's own, so the warning waits for Edit text.
        expect(find.textContaining('also used by 1 other word'), findsNothing);
        await unlockText(tester);
        expect(
          find.textContaining('also used by 1 other word'),
          findsOneWidget,
        );

        // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets('verbs get the EN ➔ JA card by default', (tester) async {
      final (_, draft) = await openAdd(tester);
      await fill(
        tester,
        word: '作る',
        reading: 'つくる',
        meaning: 'to make',
        pos: 'verbs',
      );
      await save(tester);

      expect(draft.cardTargetToNative.isEnabled, isFalse);
      expect(draft.cardNativeToTarget.isEnabled, isTrue);
    });

    testWidgets('warns before adding a word with an existing card front', (
      tester,
    ) async {
      final (_, draft) = await openAdd(tester);
      await fill(tester, word: 'はし', meaning: 'chopsticks', pos: 'nouns');
      await save(tester);

      expect(find.text('Similar vocabulary exists'), findsOneWidget);
      expect(find.textContaining('はし — bridge'), findsOneWidget);
      expect(draft.targetWord, isEmpty, reason: 'nothing is applied yet');

      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsOneWidget);
      expect(draft.targetWord, isEmpty);

      await save(tester);
      await tester.tap(find.text('Add anyway'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsNothing);
      expect(draft.targetWord, 'はし');
    });

    testWidgets('editing an existing word still shows every field', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
      );
      await pumpWith(
        tester,
        provider,
        opener(
          (context) =>
              VocabEditDialog.show(context, only(lesson), lessonId: lesson.id),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('はし'), findsWidgets);
      expect(find.text('Add vocabulary'), findsNothing);
      expect(find.text('Audio URL', skipOffstage: false), findsOneWidget);
      expect(find.text('TTS text', skipOffstage: false), findsOneWidget);
      expect(find.text('ID', skipOffstage: false), findsOneWidget);
      expect(find.text('JA ➔ EN', skipOffstage: false), findsWidgets);
    });

    Future<void> openEdit(
      WidgetTester tester,
      AppProvider provider,
      Lesson lesson,
    ) async {
      await pumpWith(
        tester,
        provider,
        opener(
          (context) =>
              VocabEditDialog.show(context, only(lesson), lessonId: lesson.id),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    /// A saved word with one linked pool sentence that has notes.
    Future<(AppProvider, Lesson, Sentence)> seedLinked(
      WidgetTester tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
      );
      final sentence = Sentence(
        targetText: 'はしを渡ります',
        translationText: 'I cross the bridge',
        notes: 'Suggested by AI',
      );
      await tester.runAsync(() => provider.addSentenceToPool(sentence));
      only(lesson).sentenceIds = [sentence.id];
      return (provider, lesson, sentence);
    }

    testWidgets('the word editor shows each example\'s sentence notes', (
      tester,
    ) async {
      final (provider, lesson, _) = await seedLinked(tester);
      await openEdit(tester, provider, lesson);

      expect(find.byKey(const ValueKey('example-notes')), findsOneWidget);
      expect(find.text('Suggested by AI'), findsOneWidget);

      // The notes get the card's width, not what is left beside the buttons.
      final notes = tester.getSize(find.byKey(const ValueKey('example-notes')));
      final card = tester.getSize(find.byKey(const ValueKey('example-card')));
      expect(notes.width, greaterThan(card.width * 0.8));
    });

    testWidgets('a tap on an example\'s notes opens it, as on the card', (
      tester,
    ) async {
      final (provider, lesson, _) = await seedLinked(tester);
      await openEdit(tester, provider, lesson);

      await tester.tap(find.text('Suggested by AI'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Example'), findsOneWidget);
    });

    testWidgets('example audio and notes are edited from the word editor and '
        'saved with the word', (tester) async {
      final (provider, lesson, sentence) = await seedLinked(tester);
      await openEdit(tester, provider, lesson);

      await tester.tap(exampleTile());
      await tester.pumpAndSettle();
      expect(find.text('Edit Example'), findsOneWidget);
      expect(find.text('Sentence notes'), findsOneWidget);
      await tester.enterText(
        inSentenceDialog('Audio URL (Optional)'),
        'https://example.com/a.mp3',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();
      expect(sentence.audioUrl, isNull, reason: 'applied on Save');

      await saveAndWait(tester);
      expect(sentence.audioUrl, 'https://example.com/a.mp3');
      expect(sentence.notes, 'Suggested by AI');

      // _disposeAfterRouteExit keeps a 1s timer for the closed dialog.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('editing keeps the Audio URL and TTS sections together', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
      );
      await openEdit(tester, provider, lesson);

      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final url = top(find.widgetWithText(TextField, 'Audio URL'));
      final tts = top(find.text('Text-to-speech'));
      expect(url, lessThan(tts));
      // Hints, the ID and the other fields are outside the audio pair.
      for (final other in [
        find.text('Hints'),
        find.widgetWithText(TextField, 'ID'),
        find.widgetWithText(TextField, 'Part of speech'),
        find.widgetWithText(TextField, 'Japanese *'),
      ]) {
        final y = top(other);
        expect(y < url || y > tts, isTrue, reason: 'between the audio panels');
      }
    });

    testWidgets('review notes are collapsed, with a preview for each', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
      );
      await openEdit(tester, provider, lesson);

      final koEn = find.byKey(const ValueKey('review-notes-ko-en'));
      final enKo = find.byKey(const ValueKey('review-notes-en-ko'));
      expect(find.text('Review notes', skipOffstage: false), findsOneWidget);
      // Only the word's own notes are shown; the review notes are collapsed.
      expect(find.byType(MarkdownNotesField), findsOneWidget);
      expect(koEn, findsNothing);
      expect(enKo, findsNothing);

      await tester.ensureVisible(find.text('Review notes'));
      await tester.tap(find.text('Review notes'));
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownNotesField), findsNWidgets(3));
      expect(koEn, findsOneWidget);
      expect(enKo, findsOneWidget);

      // Each field is a button until a note is started.
      expect(
        find.descendant(of: koEn, matching: find.byType(TextField)),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: koEn,
          matching: find.text('Add JA ➔ EN review note'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: koEn, matching: find.byType(TextField)),
        'Use **polite** form',
      );
      await tester.tap(
        find.descendant(of: koEn, matching: find.text('Preview')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: koEn, matching: find.byType(TextField)),
        findsNothing,
      );
      expect(
        find.descendant(of: koEn, matching: find.byType(MarkdownContent)),
        findsOneWidget,
      );
      // The other card's field is independent and still just a button.
      expect(
        find.descendant(
          of: enKo,
          matching: find.text('Add EN ➔ JA review note'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.descendant(of: koEn, matching: find.text('Edit')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: koEn, matching: find.byType(TextField)),
            )
            .controller!
            .text,
        'Use **polite** form',
      );

      await saveAndWait(tester);
      final vocab = only(lesson);
      expect(vocab.cardTargetToNative.backNotes, 'Use **polite** form');
      expect(vocab.cardNativeToTarget.backNotes, isEmpty);
    });

    testWidgets('hint fields are collapsed unless the word needs a hint', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
      );
      await openEdit(tester, provider, lesson);

      const label = 'Front hint, both directions';
      expect(find.widgetWithText(TextField, label), findsNothing);
      expect(find.text('Hints', skipOffstage: false), findsOneWidget);

      await tester.ensureVisible(find.text('Hints'));
      await tester.tap(find.text('Hints'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, label), findsOneWidget);
      expect(find.text('JA ➔ EN front hint'), findsOneWidget);
      expect(find.text('EN ➔ JA front hint'), findsOneWidget);
    });

    testWidgets('hints start expanded when another card has the same front', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await seed(tester, provider, 'L1', 'nouns', 'はし', 'bridge');
      final second = await seed(
        tester,
        provider,
        'L2',
        'nouns',
        'はし',
        'chopsticks',
      );
      await openEdit(tester, provider, second);

      expect(
        find.widgetWithText(TextField, 'Front hint, both directions'),
        findsOneWidget,
      );
      expect(find.textContaining('has the same front prompt'), findsOneWidget);
    });

    testWidgets('the vocab list warns about a duplicate front prompt', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      await seed(tester, provider, 'L1', 'nouns', 'はし', 'bridge');
      final second = await seed(
        tester,
        provider,
        'L2',
        'nouns',
        'はし',
        'chopsticks',
      );
      await pumpWith(tester, provider, LessonDetailView(lessonId: second.id));

      expect(
        find.textContaining('JA ➔ EN card has the same front as はし — bridge'),
        findsOneWidget,
      );

      await tester.tap(find.textContaining('has the same front as'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Front hint, both directions'),
        findsOneWidget,
      );
    });

    testWidgets('the vocab list has no warning without duplicates', (
      tester,
    ) async {
      final provider = await loadedProvider(tester);
      final lesson = await seed(
        tester,
        provider,
        'L1',
        'nouns',
        'はし',
        'bridge',
      );
      await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));

      expect(find.textContaining('has the same front as'), findsNothing);
    });

    testWidgets(
      'lesson menu offers one word or YAML, prefilled with the name',
      (tester) async {
        final provider = await loadedProvider(tester);
        final lesson = await seed(
          tester,
          provider,
          'L1',
          'nouns',
          'はし',
          'bridge',
        );
        await pumpWith(tester, provider, LessonDetailView(lessonId: lesson.id));

        await tester.tap(find.byIcon(Icons.add_circle_outline));
        await tester.pumpAndSettle();
        expect(find.text('Add manually'), findsOneWidget);
        expect(find.text('Add from YAML'), findsOneWidget);

        await tester.tap(find.text('Add from YAML'));
        await tester.pumpAndSettle();
        expect(find.byType(YamlImportView), findsOneWidget);
        final texts = tester
            .widgetList<TextField>(find.byType(TextField))
            .map((field) => field.controller?.text)
            .toList();
        expect(texts, contains('L1'));
      },
    );
  });
}
