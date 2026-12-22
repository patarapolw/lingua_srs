import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../support/app_harness.dart';

/// Romaji typed in a Japanese reading card's answer turns into kana as it
/// is typed, with a button in the answer box to turn it off on this device.
void main() {
  setUpAppHarness();

  /// A lesson made from [yaml], whose only card on is its [direction]
  /// reading card, studied.
  Future<AppProvider> openOnly(
    WidgetTester tester,
    String yaml,
    CardDirection direction, {
    Size size = const Size(1200, 2400),
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
    for (final card in only(lesson).cards) {
      card.isEnabled = card.direction == direction;
    }
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: MaterialApp(home: StudyView(lessonId: lesson.id)),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  String lesson(String target, String reading, {String cards = 'reading'}) =>
      '''
target: ja
meaning: en
title: Words
vocabulary:
  nouns:
    - target: $target
      reading: $reading
      meaning: something
      cards: $cards
''';

  final field = find.byKey(const ValueKey('answer-text'));
  final toggle = find.byKey(const ValueKey('answer-conversion'));
  String typed(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!.text;

  /// The kana button's text, and whether it is slashed as off.
  (String, {bool off}) label(WidgetTester tester) {
    final paint = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('answer-conversion-label')),
    );
    final painter = paint.painter as dynamic;
    return (painter.label as String, off: painter.off as bool);
  }

  testWidgets('romaji turns into kana in the box, and is checked as kana', (
    tester,
  ) async {
    await openOnly(tester, lesson('食べる', 'たべる'), CardDirection.wordToReading);

    expect(label(tester), ('あ', off: false));
    await tester.enterText(field, 'taberu');
    await tester.pump();
    expect(typed(tester), 'たべる');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('a final n waits, and turns into ん when the card is turned '
      'over with Show Answer', (tester) async {
    await openOnly(tester, lesson('本', 'ほん'), CardDirection.wordToReading);

    await tester.enterText(field, 'hon');
    await tester.pump();
    expect(typed(tester), 'ほn');
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    expect(typed(tester), 'ほん');
    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('an on\'yomi card turns romaji into katakana', (tester) async {
    await openOnly(tester, '''
target: ja
meaning: en
title: Kanji
vocabulary:
  kanji:
    - target: 食
      onyomi: ショク
      meaning: eat
      cards: onyomi
''', CardDirection.wordToOnyomi);

    // Its button says what it turns letters into.
    expect(label(tester), ('ア', off: false));
    await tester.enterText(field, 'shoku');
    await tester.pump();
    expect(typed(tester), 'ショク');
  });

  testWidgets('the button turns it off, on this device, and on again turns '
      'what was typed', (tester) async {
    final provider = await openOnly(
      tester,
      lesson('食べる', 'たべる'),
      CardDirection.wordToReading,
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(provider.kanaInput, isFalse);
    expect(await tester.runAsync(StorageService.loadKanaInput), isFalse);
    expect(label(tester), ('あ', off: true));
    await tester.enterText(field, 'taberu');
    await tester.pump();
    expect(typed(tester), 'taberu');

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(provider.kanaInput, isTrue);
    expect(typed(tester), 'たべる');
    expect(label(tester), ('あ', off: false));
  });

  for (final (name, size) in const [
    ('phone', Size(360, 640)),
    ('foldable', Size(750, 832)),
    ('foldable on its side', Size(832, 750)),
    ('desktop', Size(1440, 900)),
  ]) {
    testWidgets('the button fits the answer box\'s title row on a $name', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openOnly(
        tester,
        lesson('食べる', 'たべる'),
        CardDirection.wordToReading,
        size: size,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      final button = tester.getRect(toggle);
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(size.width));
      // On the row of the box's other buttons.
      expect(
        tester.getCenter(find.byTooltip('Draw')).dy,
        closeTo(button.center.dy, 1),
      );
    });
  }

  for (final (name, size, title) in const [
    ('phone', Size(360, 640), 'Answer'),
    ('desktop', Size(1440, 900), 'Your answer'),
  ]) {
    testWidgets('the title stays on one line beside the button on a $name: '
        '"$title"', (tester) async {
      await openOnly(
        tester,
        lesson('食べる', 'たべる'),
        CardDirection.wordToReading,
        size: size,
      );
      final label = find.byKey(const ValueKey('answer-title'));
      expect(tester.widget<Text>(label).data, title);
      // No taller than the row's buttons: a second line would push the
      // field down.
      expect(
        tester.getRect(label).height,
        lessThanOrEqualTo(tester.getRect(toggle).height),
      );
    });
  }

  for (final (name, yaml) in [
    ('Japanese', lesson('食べる', 'たべる')),
    (
      'Mandarin',
      '---\ntarget: zh-CN\nmeaning: en\nvocabulary:\n  nouns:\n'
          '    - target: 学生\n      pinyin: xue2sheng5\n      meaning: student\n'
          '      cards: reading\n---\n',
    ),
    (
      'Cantonese',
      '---\ntarget: zh-HK\nmeaning: en\nvocabulary:\n  nouns:\n'
          '    - target: 學生\n      jyutping: hok6 saang1\n'
          '      meaning: student\n      cards: reading\n---\n',
    ),
  ]) {
    testWidgets('a $name reading card\'s box has no autocorrect, and keeps '
        'its suggestions', (tester) async {
      await openOnly(tester, yaml, CardDirection.wordToReading);
      final box = tester.widget<TextField>(field);
      expect(box.autocorrect, isFalse);
      // Without suggestions, Gboard would show Latin letters only (#570).
      expect(box.enableSuggestions, isTrue);
    });
  }

  testWidgets('a meaning card\'s box keeps autocorrect', (tester) async {
    await openOnly(tester, lesson('食べる', 'たべる'), CardDirection.targetToNative);
    await tester.tap(find.text('Your answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Type'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).autocorrect, isTrue);
  });

  testWidgets('other languages\' reading cards have no button', (tester) async {
    await openOnly(tester, '''
target: zh-CN
meaning: en
title: Words
vocabulary:
  nouns:
    - target: 学生
      pinyin: xue2sheng5
      meaning: student
      cards: reading
''', CardDirection.wordToReading);

    expect(field, findsOneWidget);
    expect(toggle, findsNothing);
    await tester.enterText(field, 'xue2sheng');
    await tester.pump();
    expect(typed(tester), 'xue2sheng');
  });
}
