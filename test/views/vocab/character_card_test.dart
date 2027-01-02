import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/word_characters.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';
import 'package:lingua_srs/services/dictionary/word_fill.dart';
import 'package:lingua_srs/views/vocab/character_card.dart';
import 'package:lingua_srs/views/vocab/vocab_edit_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/wiktionary_sample.dart';

/// *Add kanji card…* in the word editor.
void main() {
  setUpAppHarness();

  final storeBefore = WiktionaryStore.of;
  tearDown(() => WiktionaryStore.of = storeBefore);

  Lesson addLesson(
    AppProvider provider,
    String language,
    List<VocabItem> words,
  ) {
    final lesson = Lesson(
      title: 'Food $language',
      targetLanguage: language,
      meaningLanguage: 'en',
      vocabularies: words,
    );
    provider.lessons.add(lesson);
    return lesson;
  }

  Future<void> openPicker(
    WidgetTester tester,
    Lesson lesson,
    VocabItem vocab,
    String action,
  ) async {
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        vocab,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String character) async {
    await tester.tap(find.byKey(ValueKey('character-$character')));
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.descendant(
    of: find.byType(VocabEditDialog).last,
    matching: find.byKey(ValueKey(key)),
  );
  String textOf(WidgetTester tester, String key) =>
      tester.widget<TextField>(field(key)).controller!.text;

  Future<void> save(WidgetTester tester, String meaning) async {
    await tester.enterText(
      find.widgetWithText(TextField, 'English *').last,
      meaning,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
  }

  VocabItem eat() => VocabItem(
    targetWord: '食べる',
    reading: 'たべる',
    translation: 'to eat',
    pos: 'verbs',
  );

  for (final size in const [
    Size(360, 640),
    Size(750, 832),
    Size(832, 750),
    Size(1440, 900),
  ]) {
    testWidgets('adds a kanji of a word without AI, at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final provider = await pumpApp(tester);
      expect(provider.canUseAi, isFalse);
      final word = eat();
      final lesson = addLesson(provider, 'ja', [word]);

      await openPicker(tester, lesson, word, 'Add kanji card…');
      expect(find.text('た.べる'), findsOneWidget);
      await pick(tester, '食');
      expect(textOf(tester, 'vocab-kunyomi-field'), 'た.べる');
      await tester.enterText(field('vocab-onyomi-field'), 'ショク');
      await save(tester, 'eat, food');

      final kanji = lesson.vocabularies.last;
      expect(lesson.vocabularies, hasLength(2));
      expect(kanji.targetWord, '食');
      expect(kanji.translation, 'eat, food');
      expect(kanji.onyomi, 'ショク');
      expect(kanji.kunyomi, 'た.べる');
      expect(kanji.isKanjiEntryIn(LanguageSupport.of('ja')), isTrue);
      expect(kanji.cardTargetToNative.isEnabled, isTrue);
      expect(kanji.cardNativeToTarget.isEnabled, isFalse);
      expect(provider.wordsUsingCharacter(kanji, 'ja'), [word]);
      expect(find.text('Added a card for 食.'), findsOneWidget);
      // The word's own editor is still open.
      expect(find.byType(VocabEditDialog), findsOneWidget);
    });
  }

  testWidgets('a kanji that has a card can\'t be added again, but the word '
      'of one kanji can', (tester) async {
    final provider = await pumpApp(tester);
    final dining = VocabItem(
      targetWord: '食堂',
      reading: 'しょくどう',
      translation: 'dining hall',
      pos: 'nouns',
    );
    final lesson = addLesson(provider, 'ja', [
      dining,
      VocabItem(
        targetWord: '食',
        translation: 'eat',
        pos: 'kanji',
        sectionPath: ['Extra', '漢字'],
        isCharacter: true,
      ),
      // A word, not the kanji.
      VocabItem(targetWord: '堂', translation: 'hall', pos: 'nouns'),
    ]);

    await openPicker(tester, lesson, dining, 'Add kanji card…');
    expect(find.text('Already in your lessons'), findsOneWidget);
    await pick(tester, '食');
    expect(find.byType(CharacterPickerDialog), findsOneWidget);
    await pick(tester, '堂');
    await tester.enterText(
      find.widgetWithText(TextField, 'English *').last,
      'public hall',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    // The word 堂 has the same front.
    await tester.tap(find.text('Add anyway'));
    await tester.pumpAndSettle();
    // In the section of kanji the lesson has.
    expect(lesson.vocabularies.last.sectionPath, ['Extra', '漢字']);
    expect(
      lesson.vocabularies.last.isKanjiEntryIn(LanguageSupport.of('ja')),
      isTrue,
    );
  });

  testWidgets('closing the new card adds nothing', (tester) async {
    final provider = await pumpApp(tester);
    final word = eat();
    final lesson = addLesson(provider, 'ja', [word]);
    await openPicker(tester, lesson, word, 'Add kanji card…');
    await pick(tester, '食');
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(lesson.vocabularies, [word]);
    expect(find.byType(VocabEditDialog), findsOneWidget);
  });

  testWidgets('adds a Hanja with its Hangul, kept apart from Japanese', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final student = VocabItem(
      targetWord: '학생',
      hanja: '學生',
      translation: 'student',
      pos: 'nouns',
    );
    addLesson(provider, 'ja', [
      VocabItem(
        targetWord: '學',
        translation: 'study',
        pos: 'character',
        isCharacter: true,
      ),
    ]);
    final lesson = addLesson(provider, 'ko', [student]);
    await openPicker(tester, lesson, student, 'Add Hanja card…');
    expect(find.text('Already in your lessons'), findsNothing);
    await pick(tester, '學');
    expect(textOf(tester, 'vocab-reading-field'), '학');
    await save(tester, 'learn');
    final hanja = lesson.vocabularies.last;
    expect(hanja.reading, '학');
    expect(hanja.sectionPath, ['character']);
    expect(hanja.isKanjiEntryIn(LanguageSupport.of('ko')), isFalse);
    expect(hanja.isCharacter, isTrue);
    expect(provider.wordsUsingCharacter(hanja, 'ko'), [student]);
  });

  testWidgets('adds a Chinese character with no dictionary downloaded', (
    tester,
  ) async {
    WiktionaryStore.of = (source) => MemoryWiktionaryStore(source: source);
    final provider = await pumpApp(tester);
    final school = VocabItem(
      targetWord: '学校',
      reading: 'xuéxiào',
      traditional: '學校',
      translation: 'school',
      pos: 'nouns',
    );
    final lesson = addLesson(provider, 'zh-CN', [
      school,
      // In Chinese the word is the character.
      VocabItem(targetWord: '校', translation: 'school', pos: 'nouns'),
    ]);
    await openPicker(tester, lesson, school, 'Add Hanzi card…');
    expect(find.text('Already in your lessons'), findsOneWidget);
    await pick(tester, '学');
    expect(textOf(tester, 'vocab-reading-field'), 'xué');
    expect(textOf(tester, 'vocab-traditional-field'), '學');
    await save(tester, 'to study');
    expect(lesson.vocabularies.last.sectionPath, ['character']);
    expect(provider.wordsUsingCharacter(lesson.vocabularies.last, 'zh-cn'), [
      school,
    ]);
  });

  group('readings from other words', () {
    VocabItem word(String target, String reading, {String hanja = ''}) =>
        VocabItem(
          targetWord: target,
          reading: reading,
          hanja: hanja,
          translation: 'x',
          pos: 'nouns',
        );
    WordCharacter read(
      AppProvider provider,
      VocabItem vocab,
      String character,
      String key,
    ) => provider.withReadingsInLessons(
      vocab
          .charactersIn(LanguageSupport.of(key))
          .firstWhere((c) => c.character == character),
      key,
    );

    testWidgets('are added after the word\'s own, from every lesson of its '
        'language only', (tester) async {
      final provider = await pumpApp(tester);
      final bank = word('银行', 'yínháng');
      final student = word('学生', 'xuésheng');
      addLesson(provider, 'zh-CN', [word('行人', 'xíngrén'), bank, student]);
      addLesson(provider, 'zh-CN', [
        word('生活', 'shēnghuó'),
        word('旅行', 'lǚxíng'),
      ]);
      addLesson(provider, 'zh-TW', [word('行列', 'hángliè')]);
      addLesson(provider, 'yue', [word('行人', 'hang4 jan4')]);
      expect(read(provider, bank, '行', 'zh-cn').reading, 'háng / xíng');
      expect(read(provider, student, '生', 'zh-cn').reading, 'shēng');
    });

    testWidgets('are a kanji\'s kun\'yomi and a Hanja\'s Hangul', (
      tester,
    ) async {
      final provider = await pumpApp(tester);
      final dining = word('食堂', 'しょくどう');
      addLesson(provider, 'ja', [dining, word('食べる', 'たべる'), word('食う', 'くう')]);
      final music = word('음악', '', hanja: '音樂');
      addLesson(provider, 'ko', [music, word('오락', '', hanja: '娛樂')]);
      final eat = read(provider, dining, '食', 'ja');
      expect(eat.kunyomi, 'た.べる / く.う');
      expect(eat.reading, isEmpty);
      expect(read(provider, music, '樂', 'ko').reading, '악 / 락');
    });

    testWidgets('are in the new card', (tester) async {
      final provider = await pumpApp(tester);
      final dining = word('食堂', 'しょくどう');
      final lesson = addLesson(provider, 'ja', [dining, eat()]);
      await openPicker(tester, lesson, dining, 'Add kanji card…');
      await pick(tester, '食');
      expect(textOf(tester, 'vocab-kunyomi-field'), 'た.べる');
      await save(tester, 'eat');
      expect(lesson.vocabularies.last.kunyomi, 'た.べる');
    });
  });

  testWidgets('isn\'t offered for a word without Han characters', (
    tester,
  ) async {
    final provider = await pumpApp(tester);
    final word = VocabItem(targetWord: 'ありがとう', translation: 'thanks', pos: '');
    final lesson = addLesson(provider, 'ja', [word]);
    unawaited(
      VocabEditDialog.show(
        tester.element(find.byType(Scaffold).first),
        word,
        lessonId: lesson.id,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More word actions'));
    await tester.pumpAndSettle();
    expect(find.text('Copy as new word'), findsOneWidget);
    expect(find.text('Add kanji card…'), findsNothing);
  });

  test('a Chinese character gets its meaning, and the source with it, from '
      'the dictionary on the device', () async {
    WiktionaryStore.of = (source) =>
        MemoryWiktionaryStore(source: source, kept: wiktionarySampleFile());
    const character = WordCharacter('行', reading: 'háng');
    const word = WordToFill('行', reading: 'háng');
    final fill = (await LanguageSupport.of(
      'zh-CN',
    ).wordDictionary('zh-CN')!.lookUp([word]))![word.key]!.first;
    final entry = characterEntryOf(
      character,
      Lesson(title: 'Bank', targetLanguage: 'zh-CN'),
      fill: fill,
    );
    expect(entry.translation, fill.meaning);
    expect(entry.reading, 'háng');
    expect(entry.notes, contains('license: CC BY-SA'));
    // Its own word, not the dictionary's.
    expect(entry.id, isNot(fill.id));
  });
}
