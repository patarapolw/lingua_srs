import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/widgets/lesson/import_preview_list.dart';
import 'package:material_ui/material_ui.dart';

/// A Japanese lesson with a kanji, words with a reading or their kanji,
/// examples, reading cards for the lesson and for one word, a word with
/// no meaning and a word listed twice.
const _lesson = '''
---
target: ja
meaning: en
cards: reading
vocabulary:
  kanji:
    - target: 食
      onyomi: ショク
      kunyomi: [た.べる, く.う]
      meaning: eat, food
  nouns:
    - target: 水
      reading: みず
      meaning: water
      examples:
        - target: "**水**をください。"
          meaning: "**Water**, please."
    - target: すし
      kanji: 寿司
      meaning: sushi
      cards: []
    - target: 箸
      reading: はし
      meaning: ""
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      cards: [reading, meaning-reading]
    - target: 食べる
      reading: たべる
      meaning: to eat
---
# At the restaurant
''';

void main() {
  testWidgets('a new word whose cloze card the import turns off shows the '
      'card it gets', (tester) async {
    final preview = YamlParserService.parseLessonYaml(
      'target: ja\nmeaning: en\nvocabulary:\n  verbs:\n'
      '    - target: 泳ぐ\n      reading: およぐ\n      meaning: to swim\n',
    );
    Future<void> pump(Set<String> withoutCloze) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportPreviewList(
            preview: preview,
            savedWords: const {},
            withoutCloze: withoutCloze,
          ),
        ),
      ),
    );

    await pump(const {});
    expect(find.text('Card: EN ➔ JA', findRichText: true), findsOneWidget);
    await pump({preview.lesson.vocabularies.single.id});
    expect(find.text('Card: JA ➔ EN', findRichText: true), findsOneWidget);
  });

  late YamlParseResult preview;
  late VocabItem saved;

  setUp(() {
    preview = YamlParserService.parseLessonYaml(_lesson);
    // 水 is already in the app, with only its meaning card on.
    saved = YamlParserService.parseLessonYaml(
      'target: ja\nvocabulary:\n  nouns:\n'
      '    - target: 水\n      reading: みず\n      meaning: water\n',
    ).lesson.vocabularies.single;
    saved.cardTargetToNative.isEnabled = false;
    saved.cardNativeToTarget.isEnabled = true;
  });

  String idOf(String word) => preview.lesson.vocabularies
      .firstWhere((vocab) => vocab.targetWord == word)
      .id;

  Future<void> pump(WidgetTester tester, Size size, {double text = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportPreviewList(
            preview: preview,
            savedWords: {idOf('水'): saved},
          ),
        ),
      ),
    );
  }

  /// Scrolls the list until [finder] is built and on screen.
  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );

  /// No text cut short, and nothing overflowing, among what is built.
  void whole(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    for (final paragraph in tester.renderObjectList<RenderParagraph>(
      find.byType(RichText),
    )) {
      expect(paragraph.didExceedMaxLines, isFalse, reason: '${paragraph.text}');
    }
  }

  // A phone with large text, the foldable unfolded and on its side, and a
  // desktop window: the same page at each.
  for (final (size, text) in const [
    (Size(360, 640), 1.3),
    (Size(750, 832), 1.0),
    (Size(832, 750), 1.0),
    (Size(1440, 900), 1.0),
  ]) {
    testWidgets('sums up the words and shows each in full at $size', (
      tester,
    ) async {
      await pump(tester, size, text: text);

      // The summary: languages and counts, new and already in the app,
      // the sections, and what may be wrong.
      expect(
        find.text('JA ➔ EN · 6 words · 1 example sentence'),
        findsOneWidget,
      );
      expect(find.text('5 new'), findsOneWidget);
      expect(find.text('1 already in the app'), findsOneWidget);
      expect(
        find.text('Words already in the app keep their progress.'),
        findsOneWidget,
      );
      expect(find.text('Kanji 1 · Nouns 3 · Verbs 2'), findsOneWidget);
      expect(find.text('1 word has no meaning: 箸.'), findsOneWidget);
      expect(
        find.text('Listed more than once, sharing one set of cards: 食べる.'),
        findsOneWidget,
      );
      whole(tester);

      // Each word with its details, under its section.
      await scrollTo(tester, find.text('Kanji · 1'));
      await scrollTo(tester, find.text("Kun: た.べる, く.う"));
      expect(find.text('On: ショク'), findsOneWidget);
      expect(
        find.text("Cards: JA ➔ EN, JA ➔ On'yomi, JA ➔ Kun'yomi"),
        findsOneWidget,
      );
      whole(tester);

      await scrollTo(tester, find.text('Nouns · 3'));
      await scrollTo(tester, find.text('Water, please.'));
      expect(find.text('水をください。'), findsOneWidget);
      // 水 keeps its saved cards (the word from its meaning), and gets the
      // reading card the lesson turns on.
      expect(find.text('Cards: EN ➔ JA, JA ➔ Reading'), findsOneWidget);
      expect(find.text('In app'), findsOneWidget);
      whole(tester);

      await scrollTo(tester, find.text('Kanji: 寿司'));
      // cards: [] turns the lesson's reading cards off for すし.
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Kanji: 寿司'),
            matching: find.byType(Card),
          ),
          matching: find.text('Card: JA ➔ EN'),
        ),
        findsOneWidget,
      );
      whole(tester);

      await scrollTo(tester, find.text('No meaning'));
      whole(tester);

      await scrollTo(tester, find.text('Verbs · 2'));
      await scrollTo(
        tester,
        find.text('Cards: EN ➔ JA, JA ➔ Reading, EN ➔ Reading').first,
      );
      expect(find.text('New'), findsWidgets);
      whole(tester);
    });
  }

  testWidgets('a lesson whose words are all new says so', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportPreviewList(preview: preview, savedWords: const {}),
        ),
      ),
    );

    expect(find.text('6 new'), findsOneWidget);
    expect(find.text('0 already in the app'), findsOneWidget);
    expect(
      find.text('Words already in the app keep their progress.'),
      findsNothing,
    );
  });

  test('groups words by section, in the order they first appear', () {
    expect(
      [
        for (final section in importPreviewSections(preview.lesson))
          '${section.name} ${section.words.map((v) => v.targetWord).join()}',
      ],
      ['Kanji 食', 'Nouns 水すし箸', 'Verbs 食べる食べる'],
    );
  });

  test('reads a reading card the lesson turns on as the word gets it', () {
    final water = preview.lesson.vocabularies.firstWhere(
      (vocab) => vocab.targetWord == '水',
    );
    expect(
      water.shared.readingCards[CardDirection.wordToReading]?.isEnabled,
      isTrue,
    );
  });
}
