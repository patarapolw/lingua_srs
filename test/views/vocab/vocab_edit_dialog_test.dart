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
    expect(find.widgetWithText(TextField, 'Hanja (optional)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Pinyin (optional)'), findsNothing);
    expect(find.widgetWithText(TextField, 'Reading (optional)'), findsNothing);
    expect(
      find.widgetWithText(TextField, 'Traditional (optional)'),
      findsNothing,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Hanja (optional)'),
      ' 學生 ',
    );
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
    final reading = find.widgetWithText(TextField, 'Reading (optional)');
    expect(tester.widget<TextField>(reading).controller!.text, 'haksaeng');
    expect(find.widgetWithText(TextField, 'Hanja (optional)'), findsOneWidget);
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

    expect(
      find.widgetWithText(TextField, 'Reading (optional)'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Kanji (optional)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Hanja (optional)'), findsNothing);
    expect(find.widgetWithText(TextField, 'Pinyin (optional)'), findsNothing);
    expect(
      find.widgetWithText(TextField, 'Simplified (optional)'),
      findsNothing,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Kanji (optional)'),
      ' 寿司 ',
    );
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
    expect(find.widgetWithText(TextField, 'Hanja (optional)'), findsNothing);
    expect(
      find.widgetWithText(TextField, 'Reading (optional)'),
      findsOneWidget,
    );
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

    final pinyin = find.widgetWithText(TextField, 'Pinyin (optional)');
    expect(tester.widget<TextField>(pinyin).controller!.text, 'xuésheng');
    expect(
      find.widgetWithText(TextField, 'Simplified (optional)'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(TextField, 'Traditional (optional)'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Hanja (optional)'), findsNothing);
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
}
