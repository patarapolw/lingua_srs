import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

void main() {
  setUpAppHarness();

  testWidgets(
    'Edit dialog has both hint fields; AI buttons only with a DeepSeek key',
    (tester) async {
      Future<void> open(Map<String, Object> prefs) async {
        await pumpApp(tester, prefs);
        unawaited(
          VocabEditDialog.show(
            tester.element(find.byType(Scaffold).first),
            VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open({});
      expect(find.text('Word front hint', skipOffstage: false), findsOneWidget);
      expect(
        find.text('Meaning front hint', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byIcon(Icons.auto_awesome, skipOffstage: false),
        findsNothing,
      );
    },
  );

  testWidgets('Edit dialog offers Hanja for a Korean word and saves it', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: '학생',
      translation: 'student',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Korean',
      targetLanguage: 'ko',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();

    // The word's field is named after its lesson's language (#296).
    expect(find.widgetWithText(TextField, 'Korean *'), findsOneWidget);
    // Empty, Hanja waits in the collapsed section (#349).
    expect(find.widgetWithText(TextField, 'Hanja'), findsNothing);
    await openOtherForms(tester);
    expect(find.widgetWithText(TextField, 'Hanja'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Pinyin'), findsNothing);
    expect(find.widgetWithText(TextField, 'Reading'), findsNothing);
    expect(find.widgetWithText(TextField, 'Traditional'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Hanja'), ' 學生 ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(vocab.hanja, '學生');
  });

  testWidgets('Edit dialog shows a Korean word\'s reading when it has one', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: '학생',
      translation: 'student',
      reading: 'haksaeng',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Korean',
      targetLanguage: 'ko',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();

    // Korean offers no reading field, but one with text stays editable.
    final reading = find.widgetWithText(TextField, 'Reading');
    expect(tester.widget<TextField>(reading).controller!.text, 'haksaeng');
    expect(
      find.widgetWithText(TextField, 'Hanja', skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('Edit dialog offers a reading and kanji for a Japanese word', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: 'すし',
      translation: 'sushi',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Japanese',
      targetLanguage: 'ja',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Reading'), findsOneWidget);
    // Empty, Kanji waits in the collapsed section (#349).
    expect(find.widgetWithText(TextField, 'Kanji'), findsNothing);
    await openOtherForms(tester);
    expect(find.widgetWithText(TextField, 'Kanji'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Hanja'), findsNothing);
    expect(find.widgetWithText(TextField, 'Pinyin'), findsNothing);
    expect(find.widgetWithText(TextField, 'Simplified'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Kanji'), ' 寿司 ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(vocab.kanji, '寿司');
  });

  testWidgets('Edit dialog offers on\'yomi and kun\'yomi for a kanji', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final kanji = VocabItem(
      targetWord: '食',
      translation: 'eat, food',
      pos: 'character',
      isCharacter: true,
      onyomi: 'ショク',
    );
    final word = VocabItem(
      targetWord: '食べる',
      translation: 'to eat',
      pos: 'verbs',
    );
    final lesson = Lesson(
      title: 'Japanese',
      targetLanguage: 'ja',
      vocabularies: [kanji, word],
    );
    provider.lessons.add(lesson);
    Future<void> edit(VocabItem vocab) async {
      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          vocab,
          lessonId: lesson.id,
        ),
      );
      await tester.pumpAndSettle();
    }

    // A word isn't a kanji: no fields for a kanji's readings.
    await edit(word);
    expect(find.byKey(const ValueKey('vocab-onyomi-field')), findsNothing);
    expect(find.byKey(const ValueKey('vocab-kunyomi-field')), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await edit(kanji);
    final onyomi = find.byKey(const ValueKey('vocab-onyomi-field'));
    final kunyomi = find.byKey(const ValueKey('vocab-kunyomi-field'));
    expect(tester.widget<TextField>(onyomi).controller!.text, 'ショク');
    // Shown empty too, as a kanji's readings are what its card is about.
    expect(tester.widget<TextField>(kunyomi).controller!.text, '');
    await tester.enterText(kunyomi, ' た.べる / く.う ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(kanji.onyomi, 'ショク');
    expect(kanji.kunyomi, 'た.べる / く.う');
  });

  testWidgets('Edit dialog assumes no language without the word\'s lesson', (
    tester,
  ) async {
    await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: '학생',
      translation: 'student',
      pos: 'nouns',
    );
    unawaited(
      VocabEditDialog.show(tester.element(find.byType(Scaffold).first), vocab),
    );
    await tester.pumpAndSettle();

    // Not Korean: only the fields every language has (#296).
    expect(find.widgetWithText(TextField, 'Word *'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Hanja'), findsNothing);
    expect(find.widgetWithText(TextField, 'Reading'), findsOneWidget);
  });

  testWidgets('Edit dialog names card directions in the lesson languages', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: '学生',
      translation: 'student',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Chinese',
      targetLanguage: 'zh-CN',
      meaningLanguage: 'en',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();

    // Not KO: the word's lesson is Chinese (#309).
    expect(
      find.text('ZH-CN ➔ EN front hint', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('EN ➔ ZH-CN front hint', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.textContaining('KO', skipOffstage: false), findsNothing);
  });

  testWidgets('Edit dialog offers pinyin and both forms for a Chinese word', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: '学生',
      translation: 'student',
      reading: 'xuésheng',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Chinese',
      targetLanguage: 'zh-TW',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();

    final pinyin = find.widgetWithText(TextField, 'Pinyin');
    expect(tester.widget<TextField>(pinyin).controller!.text, 'xuésheng');
    await openOtherForms(tester);
    expect(find.widgetWithText(TextField, 'Simplified'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Traditional'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Hanja'), findsNothing);
  });

  testWidgets('Edit dialog shows one AI button per direction with a key', (
    tester,
  ) async {
    await pumpApp(tester, {'lingua_srs_deepseek_api_key': 'test-key'});
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byIcon(Icons.auto_awesome, skipOffstage: false),
      findsNWidgets(2),
    );
  });

  testWidgets(
    'Edit dialog: manual search button always, AI buttons only with a key',
    (tester) async {
      final provider = await loadedProvider(tester);
      await pumpWith(
        tester,
        provider,
        opener((context) async {
          await VocabEditDialog.show(
            context,
            VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
          );
        }),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Word front hint', skipOffstage: false), findsOneWidget);
      expect(
        find.text('Meaning front hint', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byTooltip('Find similar English meanings', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byIcon(Icons.auto_awesome, skipOffstage: false),
        findsNothing,
      );
    },
  );

  testWidgets('Edit dialog: a DeepSeek key adds one AI button per direction', (
    tester,
  ) async {
    final provider = await loadedProvider(tester, {
      'lingua_srs_deepseek_api_key': 'test-key',
    });
    await pumpWith(
      tester,
      provider,
      opener((context) async {
        await VocabEditDialog.show(
          context,
          VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
        );
      }),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      find.byIcon(Icons.auto_awesome, skipOffstage: false),
      findsNWidgets(2),
    );
    expect(
      find.byTooltip('Find similar English meanings', skipOffstage: false),
      findsOneWidget,
    );
  });

  group('Other forms (#349)', () {
    /// Opens [vocab] in a Mandarin lesson, returning the lesson's id.
    Future<String> open(WidgetTester tester, VocabItem vocab) async {
      final provider = await pumpApp(tester);
      final lesson = Lesson(
        title: 'Chinese',
        targetLanguage: 'zh-CN',
        vocabularies: [vocab],
      );
      provider.lessons.add(lesson);
      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          vocab,
          lessonId: lesson.id,
        ),
      );
      await tester.pumpAndSettle();
      return lesson.id;
    }

    Finder field(String label) => find.widgetWithText(TextField, label);

    testWidgets('hold the empty forms, collapsed, under the reading', (
      tester,
    ) async {
      await open(
        tester,
        VocabItem(
          targetWord: '学生',
          translation: 'student',
          reading: 'xuésheng',
          pos: 'nouns',
        ),
      );

      expect(field('Pinyin'), findsOneWidget);
      expect(field('Simplified'), findsNothing);
      expect(field('Traditional'), findsNothing);
      expect(field('Also written'), findsNothing);
      expect(
        find.text('Simplified, Traditional, Jyutping, Zhuyin, Also written'),
        findsOneWidget,
      );

      await openOtherForms(tester);
      expect(field('Simplified'), findsOneWidget);
      expect(field('Traditional'), findsOneWidget);
      expect(field('Also written'), findsOneWidget);
    });

    testWidgets('leave out a form with text', (tester) async {
      await open(
        tester,
        VocabItem(
          targetWord: '学生',
          translation: 'student',
          traditional: '學生',
          pos: 'nouns',
        ),
      );

      expect(field('Traditional'), findsOneWidget);
      expect(
        find.text('Simplified, Jyutping, Zhuyin, Also written'),
        findsOneWidget,
      );
    });

    testWidgets('keep a field being cleared out until saved', (tester) async {
      await open(
        tester,
        VocabItem(
          targetWord: '学生',
          translation: 'student',
          traditional: '學生',
          pos: 'nouns',
        ),
      );

      await tester.enterText(field('Traditional'), '');
      await tester.pumpAndSettle();
      expect(field('Traditional'), findsOneWidget);
    });

    testWidgets('save a form typed there, shown out of it next time', (
      tester,
    ) async {
      final vocab = VocabItem(
        targetWord: '学生',
        translation: 'student',
        pos: 'nouns',
      );
      final lessonId = await open(tester, vocab);

      await openOtherForms(tester);
      await tester.enterText(field('Traditional'), '學生');
      await tester.pumpAndSettle();
      // Still in the section while it is being typed.
      expect(
        find.text('Simplified, Traditional, Jyutping, Zhuyin, Also written'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(vocab.traditional, '學生');

      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          vocab,
          lessonId: lessonId,
        ),
      );
      await tester.pumpAndSettle();
      final traditional = field('Traditional');
      expect(tester.widget<TextField>(traditional).controller!.text, '學生');
      expect(
        find.text('Simplified, Jyutping, Zhuyin, Also written'),
        findsOneWidget,
      );
    });

    testWidgets('a Mandarin word saves its Jyutping and Zhuyin (#566)', (
      tester,
    ) async {
      final vocab = VocabItem(
        targetWord: '学生',
        translation: 'student',
        reading: 'xue2sheng5',
        pos: 'nouns',
      );
      await open(tester, vocab);

      await openOtherForms(tester);
      await tester.enterText(field('Jyutping'), 'hok6 saang1');
      await tester.enterText(field('Zhuyin (Bopomofo)'), 'ㄒㄩㄝˊ ㄕㄥ˙');
      await tester.pumpAndSettle();
      // Each offers reading cards of its own, from the word and the meaning.
      final cards = find.byKey(const ValueKey('reading-cards'));
      await tester.ensureVisible(cards);
      await tester.tap(cards);
      await tester.pumpAndSettle();
      for (final label in [
        'ZH-CN ➔ Pinyin',
        'ZH-CN ➔ Jyutping',
        'ZH-CN ➔ Zhuyin',
        'Meaning ➔ Jyutping',
        'Meaning ➔ Zhuyin',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(vocab.reading, 'xue2sheng5');
      expect(vocab.jyutping, 'hok6 saang1');
      expect(vocab.zhuyin, 'ㄒㄩㄝˊ ㄕㄥ˙');
      expect(vocab.pinyin, isEmpty);
    });

    for (final language in ['zh-HK', 'yue']) {
      testWidgets('a Cantonese word ($language) has Jyutping for its reading '
          'and pinyin among its other forms (#566)', (tester) async {
        final provider = await pumpApp(tester);
        final vocab = VocabItem(
          targetWord: '學生',
          translation: 'student',
          reading: 'hok6 saang1',
          pos: 'nouns',
        );
        final lesson = Lesson(
          title: 'Cantonese',
          targetLanguage: language,
          vocabularies: [vocab],
        );
        provider.lessons.add(lesson);
        unawaited(
          VocabEditDialog.show(
            tester.element(find.byType(Scaffold).first),
            vocab,
            lessonId: lesson.id,
          ),
        );
        await tester.pumpAndSettle();

        expect(field('Jyutping'), findsOneWidget);
        expect(field('Pinyin'), findsNothing);
        expect(
          find.text('Simplified, Traditional, Pinyin, Also written'),
          findsOneWidget,
        );
        await openOtherForms(tester);
        await tester.enterText(field('Pinyin'), 'xue2sheng5');
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(vocab.reading, 'hok6 saang1');
        expect(vocab.pinyin, 'xue2sheng5');
      });
    }
  });

  group('Leaving with unsaved changes (#280)', () {
    Finder field(String label) => find.widgetWithText(TextField, label);
    final question = find.text('Discard changes?');
    Finder button(String label) => find.widgetWithText(OutlinedButton, label);

    /// Opens the editor on a saved word; completes with what it returned.
    Future<(VocabItem, Future<bool?>)> open(
      WidgetTester tester, {
      List<Sentence> draftExamples = const [],
    }) async {
      final provider = await pumpApp(tester);
      final vocab = VocabItem(
        targetWord: '배',
        translation: 'pear',
        pos: 'nouns',
      );
      final lesson = Lesson(
        title: 'Korean',
        targetLanguage: 'ko',
        vocabularies: [vocab],
      );
      provider.lessons.add(lesson);
      final result = VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
        draftExamples: draftExamples,
      );
      await tester.pumpAndSettle();
      return (vocab, result);
    }

    testWidgets('Cancel, Close and back with no changes leave', (tester) async {
      await open(tester);
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);

      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);

      unawaited(
        VocabEditDialog.show(
          tester.element(find.byType(Scaffold).first),
          VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);
    });

    testWidgets('an edit undone by hand leaves without asking', (tester) async {
      await open(tester);
      await tester.enterText(field('English *'), 'a pear');
      await tester.pump();
      await tester.enterText(field('English *'), 'pear');
      await tester.pump();

      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);
    });

    testWidgets('Cancel with an edit asks; Keep editing keeps it', (
      tester,
    ) async {
      final (vocab, _) = await open(tester);
      await tester.enterText(field('English *'), 'a pear');
      await tester.pump();

      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      expect(find.text('Keep editing'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsOneWidget);
      expect(
        tester.widget<TextField>(field('English *')).controller!.text,
        'a pear',
      );
      expect(vocab.translation, 'pear');
    });

    testWidgets('Close with an edit asks, and Discard leaves it unsaved', (
      tester,
    ) async {
      final (vocab, result) = await open(tester);
      await tester.enterText(field('English *'), 'a pear');
      await tester.pump();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);
      expect(vocab.translation, 'pear');
      expect(await result, isNull);
    });

    testWidgets('back with an edit asks, and Discard leaves', (tester) async {
      await open(tester);
      await tester.enterText(field('English *'), 'a pear');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      expect(find.byType(VocabEditDialog), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsNothing);
    });

    testWidgets('a tap outside with an edit does not close it', (tester) async {
      await open(tester);
      await tester.enterText(field('English *'), 'a pear');
      await tester.pump();

      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byType(VocabEditDialog), findsOneWidget);
    });

    testWidgets('Save with an edit leaves without asking', (tester) async {
      final (vocab, result) = await open(tester);
      await tester.enterText(field('English *'), 'a pear');
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);
      expect(vocab.translation, 'a pear');
      expect(await result, isTrue);
    });

    testWidgets('given examples count only once changed', (tester) async {
      await open(
        tester,
        draftExamples: [
          Sentence(targetText: '**배**가 좋아요', translationText: 'I like pears'),
        ],
      );
      // Left as they came, as an AI chat suggested them: no question.
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(VocabEditDialog), findsNothing);

      await open(
        tester,
        draftExamples: [
          Sentence(targetText: '**배**가 좋아요', translationText: 'I like pears'),
        ],
      );
      await tester.ensureVisible(find.byTooltip('Remove example'));
      await tester.tap(find.byTooltip('Remove example'));
      await tester.pump();
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
    });
  });

  testWidgets('Edit dialog offers the reading cards the word has a reading '
      'for, as it is typed, and Save turns them on (#470)', (tester) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(
      targetWord: '食べる',
      translation: 'to eat',
      pos: 'nouns',
    );
    final lesson = Lesson(
      title: 'Japanese',
      targetLanguage: 'ja',
      meaningLanguage: 'en',
      vocabularies: [vocab],
    );
    provider.lessons.add(lesson);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();

    Finder readingSwitch(CardDirection direction) => find.byKey(
      ValueKey('card-switch-${direction.name}'),
      skipOffstage: false,
    );
    // No reading yet: nothing to ask.
    expect(readingSwitch(CardDirection.wordToReading), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Reading'), 'たべる');
    await tester.pumpAndSettle();
    // Collapsed under Reading cards, off.
    final section = find.byKey(const ValueKey('reading-cards'));
    expect(section, findsOneWidget);
    expect(find.text('Off', skipOffstage: false), findsOneWidget);
    await tester.ensureVisible(section);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reading cards'));
    await tester.pumpAndSettle();
    expect(readingSwitch(CardDirection.wordToReading), findsOneWidget);
    expect(readingSwitch(CardDirection.meaningToReading), findsOneWidget);
    expect(find.text('JA ➔ Reading', skipOffstage: false), findsOneWidget);
    expect(find.text('EN ➔ Reading', skipOffstage: false), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(readingSwitch(CardDirection.wordToReading))
          .value,
      isFalse,
    );

    await tester.ensureVisible(readingSwitch(CardDirection.wordToReading));
    await tester.pumpAndSettle();
    await tester.tap(readingSwitch(CardDirection.wordToReading));
    await tester.pumpAndSettle();
    expect(find.text('1 on', skipOffstage: false), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(vocab.cardOf(CardDirection.wordToReading)?.isEnabled, isTrue);
    // Never switched on: not made.
    expect(vocab.cardOf(CardDirection.meaningToReading), isNull);
  });
}

/// Opens the edit dialog's collapsed *Other forms* section (#349).
Future<void> openOtherForms(WidgetTester tester) async {
  final title = find.text('Other forms');
  await tester.ensureVisible(title);
  await tester.tap(title);
  await tester.pumpAndSettle();
}
