import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:lingua_srs/models/lesson.dart';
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
      expect(
        find.text('Word ➔ meaning front hint', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Meaning ➔ word front hint', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byIcon(Icons.auto_awesome, skipOffstage: false),
        findsNothing,
      );
    },
  );

  testWidgets('Edit dialog suspends and unsuspends a direction on Save', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final vocab = VocabItem(targetWord: '배', translation: 'pear', pos: 'nouns')
      ..cardNativeToTarget.isEnabled = true;
    vocab.cardTargetToNative
      ..isSuspended = true
      ..suspendedAt = DateTime(2026, 11, 1);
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

    final toNative = find.byKey(const ValueKey('suspend-targetToNative'));
    final toTarget = find.byKey(const ValueKey('suspend-nativeToTarget'));
    expect(tester.widget<CheckboxListTile>(toNative).value, isTrue);
    expect(tester.widget<CheckboxListTile>(toTarget).value, isFalse);
    for (final box in [toNative, toTarget]) {
      await tester.ensureVisible(box);
      await tester.pumpAndSettle();
      await tester.tap(box);
      await tester.pumpAndSettle();
    }
    expect(vocab.cardTargetToNative.isSuspended, isTrue, reason: 'not saved');

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(vocab.cardTargetToNative.isSuspended, isFalse);
    expect(vocab.cardTargetToNative.suspendedAt, isNull);
    expect(vocab.cardNativeToTarget.isSuspended, isTrue);
    expect(vocab.cardNativeToTarget.isEnabled, isTrue);
    expect(vocab.cardNativeToTarget.suspendedAt, isNotNull);
  });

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
      expect(
        find.text('Word ➔ meaning front hint', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Meaning ➔ word front hint', skipOffstage: false),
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
        find.text('Simplified, Traditional, Also written'),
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
      expect(find.text('Simplified, Also written'), findsOneWidget);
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
        find.text('Simplified, Traditional, Also written'),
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
      expect(find.text('Simplified, Also written'), findsOneWidget);
    });
  });
}

/// Opens the edit dialog's collapsed *Other forms* section (#349).
Future<void> openOtherForms(WidgetTester tester) async {
  final title = find.text('Other forms');
  await tester.ensureVisible(title);
  await tester.tap(title);
  await tester.pumpAndSettle();
}
