import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/audio/tts_voice.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/widgets/answer_workspace.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../support/app_harness.dart';

/// Reading cards on the study screen (#470): a front that asks for the
/// reading without giving it away, an answer typed in that Enter turns
/// over, and a back that shows the reading and what was typed, checked.
/// Counts what would be said aloud.
class _RecordingAudioService extends ChangeNotifier implements AudioService {
  final calls = <Symbol>[];

  @override
  TtsVoiceUsed? get lastVoice => null;
  @override
  bool get isPlaying => false;
  @override
  String? get currentlyPlayingKey => null;
  @override
  bool get usesOfflineTts => true;
  @override
  void prefetchAudios(List<String?> urls) {}
  @override
  String getTtsUrl(String text, {String? language}) => '';
  @override
  Future<void> stop() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(invocation.memberName);
    return Future<void>.value();
  }
}

void main() {
  setUpAppHarness();

  /// A lesson with 食べる, whose only card on is its [direction] reading
  /// card, studied.
  Future<(AppProvider, Lesson)> openReading(
    WidgetTester tester,
    CardDirection direction, {
    Size size = const Size(1200, 2400),
    AudioService? audio,
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml('''
target: ja
meaning: en
title: Verbs
vocabulary:
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
      cards: ${direction == CardDirection.wordToReading ? 'reading' : 'meaning-reading'}
      examples:
        - target: パンを**食べる**。
          meaning: I eat bread.
'''),
    ))!;
    final word = only(lesson);
    word.cardTargetToNative.isEnabled = false;
    word.cardNativeToTarget.isEnabled = false;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => audio ?? FakeAudioService(),
          ),
        ],
        child: MaterialApp(home: StudyView(lessonId: lesson.id)),
      ),
    );
    await tester.pumpAndSettle();
    return (provider, lesson);
  }

  testWidgets('the word front shows the word and its cloze sentence, asks '
      'for its reading and gives nothing away', (tester) async {
    await openReading(tester, CardDirection.wordToReading);

    expect(find.text('JA ➔ Reading'), findsOneWidget);
    // Told from the other cards at a glance: its band and tinted card.
    expect(find.byKey(const ValueKey('reading-card')), findsOneWidget);
    final band = find.byKey(const ValueKey('reading-band'));
    expect(
      find.descendant(of: band, matching: find.text('READING')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reading-front')), findsOneWidget);
    expect(find.text('食べる'), findsOneWidget);
    expect(find.text('Reading?'), findsOneWidget);
    // No reading or meaning on the front, and the sentence with the word
    // blanked out.
    expect(find.textContaining('たべる'), findsNothing);
    expect(find.textContaining('to eat'), findsNothing);
    expect(find.textContaining('パンを'), findsOneWidget);
    expect(find.textContaining('食べる'), findsOneWidget);
    // The answer box is open to type in, on one line.
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('answer-text')),
    );
    expect(field.maxLines, 1);
  });

  testWidgets('Enter in the typed answer turns the card over, and the back '
      'shows the reading and what was typed', (tester) async {
    await openReading(tester, CardDirection.wordToReading);

    await tester.enterText(find.byKey(const ValueKey('answer-text')), 'たへる');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('BACK'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-band')), findsOneWidget);
    // Checked, in the answer box: たへる is not たべる.
    expect(find.textContaining('Wrong'), findsOneWidget);
    expect(
      tester
          .widget<RichText>(
            find.descendant(
              of: find.byKey(const ValueKey('typed-checked')),
              matching: find.byType(RichText),
            ),
          )
          .text
          .toPlainText(),
      'たへる',
    );
    // The back is the whole word, with its reading, as on every card.
    expect(find.text('to eat'), findsOneWidget);
    expect(find.textContaining('たべる'), findsWidgets);
  });

  testWidgets('R does not say the word on the front, where it would give '
      'the reading', (tester) async {
    final audio = _RecordingAudioService();
    await openReading(tester, CardDirection.wordToReading, audio: audio);
    audio.calls.clear();
    // Tests run as Android, where the answer box doesn't take focus: the
    // shortcuts have it.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(audio.calls, isNot(contains(#speak)));
    expect(audio.calls, isNot(contains(#playAudio)));

    // On the back it does.
    await tester.tap(find.textContaining('Show Answer'));
    await tester.pumpAndSettle();
    audio.calls.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(audio.calls, contains(#speak));
  });

  testWidgets('the meaning front shows the meaning and the cloze sentence, '
      'and asks for the reading', (tester) async {
    await openReading(tester, CardDirection.meaningToReading);

    expect(find.text('EN ➔ Reading'), findsOneWidget);
    expect(find.text('to eat'), findsOneWidget);
    expect(find.text('Reading?'), findsOneWidget);
    expect(find.textContaining('食べる'), findsNothing);
    expect(find.textContaining('たべる'), findsNothing);
    expect(find.textContaining('パン'), findsOneWidget);
  });

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('foldable', const Size(750, 832)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('fits a $name with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openReading(tester, CardDirection.wordToReading, size: size);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byKey(const ValueKey('answer-text')), 'たべる');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('typed-verdict')), findsOneWidget);
    });
  }

  /// A lesson of [language] made from [yaml], its vocabulary, whose only
  /// card on is its [direction] reading card, studied.
  Future<void> openOnly(
    WidgetTester tester,
    String yaml,
    CardDirection direction, {
    Size size = const Size(1200, 2400),
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(() => provider.importYaml(yaml)))!;
    final word = only(lesson);
    for (final card in word.cards) {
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
  }

  Future<void> answer(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('answer-text')), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  const kanjiLesson = '''
target: ja
meaning: en
title: Kanji
vocabulary:
  kanji:
    - target: 食
      onyomi: ショク / ジキ
      kunyomi: た.べる / く.う
      meaning: eat
      cards: [onyomi, kunyomi]
''';

  testWidgets('a kanji\'s on\'yomi card takes any one of its on\'yomi, in '
      'hiragana or katakana', (tester) async {
    await openOnly(tester, kanjiLesson, CardDirection.wordToOnyomi);
    await answer(tester, 'しょく');

    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('on a phone, a kanji card\'s checked answer is shown in '
      'full', (tester) async {
    await openOnly(
      tester,
      kanjiLesson,
      CardDirection.wordToOnyomi,
      size: const Size(360, 640),
    );
    await answer(tester, 'しょく');

    final verdict = find.byKey(const ValueKey('typed-verdict'));
    expect(verdict, findsOneWidget);
    // The whole box, between the app bar and the rating bar.
    final box = tester.getRect(find.byType(AnswerWorkspace));
    expect(box.top, greaterThan(kToolbarHeight));
    expect(
      box.bottom,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('rate-again'))).dy),
    );
  });

  testWidgets('Right or Wrong and what was typed share a vertical centre', (
    tester,
  ) async {
    await openOnly(tester, kanjiLesson, CardDirection.wordToKunyomi);
    await answer(tester, 'の');
    final verdict = tester.getCenter(
      find.byKey(const ValueKey('typed-verdict')),
    );
    final typed = tester.getCenter(find.byKey(const ValueKey('typed-checked')));
    expect((verdict.dy - typed.dy).abs(), lessThan(0.5));
  });

  testWidgets('a kun\'yomi is right as its stem or the whole word', (
    tester,
  ) async {
    await openOnly(tester, kanjiLesson, CardDirection.wordToKunyomi);
    await answer(tester, 'た、くう');

    expect(find.textContaining('Right'), findsOneWidget);
    // た, typed as the stem of た.べる, shows the rest of it after it, muted.
    final spans = <TextSpan>[];
    tester
        .widget<RichText>(
          find.descendant(
            of: find.byKey(const ValueKey('typed-checked')),
            matching: find.byType(RichText),
          ),
        )
        .text
        .visitChildren((span) {
          if (span is TextSpan && span.text != null) spans.add(span);
          return true;
        });
    expect(spans.map((span) => span.text), ['た', 'べる', ' / ', 'くう']);
    expect(spans[1].style?.color, isNotNull);
    expect(spans[1].style?.decoration, isNull);
  });

  testWidgets('a Korean word\'s Hangul, from its Hanja, is checked', (
    tester,
  ) async {
    await openOnly(tester, '''
target: ko
meaning: en
title: Nouns
vocabulary:
  nouns:
    - target: 학생
      hanja: 學生
      meaning: student
      cards: reading
''', CardDirection.wordToReading);
    await answer(tester, '학생');

    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('a Cantonese word asks for its Jyutping, checked as written '
      '(#566)', (tester) async {
    await openOnly(tester, '''
target: zh-HK
meaning: en
title: Nouns
vocabulary:
  nouns:
    - target: 學生
      jyutping: hok6 saang1
      pinyin: xue2sheng5
      meaning: student
      cards: reading
''', CardDirection.wordToReading);

    expect(find.text('ZH-HK ➔ Jyutping'), findsOneWidget);
    expect(find.text('Jyutping?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('answer-text')),
      'hok6 saang1',
    );
    await tester.pump();
    // Jyutping's tone numbers are how it is written: no tone marks.
    expect(find.textContaining('hók'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Right'), findsOneWidget);
    // Its pinyin is on the back, with tone marks.
    expect(find.text('Pinyin: xuésheng'), findsOneWidget);
  });

  testWidgets('a Cantonese word\'s pinyin card asks for it, checked as '
      'pinyin (#566)', (tester) async {
    await openOnly(tester, '''
target: zh-HK
meaning: en
title: Nouns
vocabulary:
  nouns:
    - target: 學生
      jyutping: hok6 saang1
      pinyin: xue2sheng5
      meaning: student
      cards: [reading, pinyin]
''', CardDirection.wordToPinyin);

    expect(find.text('ZH-HK ➔ Pinyin'), findsOneWidget);
    expect(find.text('Pinyin?'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('answer-text')), 'xue2');
    await tester.pump();
    expect(find.textContaining('xué'), findsOneWidget);
    // The neutral tone may be left out, as in a Mandarin lesson.
    await answer(tester, 'xue2sheng');
    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('a Mandarin word\'s Jyutping and Zhuyin cards ask for them '
      'as written (#566)', (tester) async {
    const yaml = '''
target: zh-TW
meaning: en
title: Nouns
vocabulary:
  nouns:
    - target: 學生
      pinyin: xue2sheng5
      jyutping: hok6 saang1
      zhuyin: ㄒㄩㄝˊ ㄕㄥ˙
      meaning: student
      cards: [jyutping, zhuyin]
''';
    await openOnly(tester, yaml, CardDirection.wordToJyutping);
    expect(find.text('ZH-TW ➔ Jyutping'), findsOneWidget);
    await answer(tester, 'hok6 saang1');
    expect(find.textContaining('Right'), findsOneWidget);
  });

  testWidgets('a Zhuyin card takes Zhuyin with its tone marks (#566)', (
    tester,
  ) async {
    await openOnly(tester, '''
target: zh-TW
meaning: en
title: Nouns
vocabulary:
  nouns:
    - target: 學生
      pinyin: xue2sheng5
      zhuyin: ㄒㄩㄝˊ ㄕㄥ˙
      meaning: student
      cards: zhuyin
''', CardDirection.wordToZhuyin);
    expect(find.text('ZH-TW ➔ Zhuyin'), findsOneWidget);
    expect(find.text('Zhuyin?'), findsOneWidget);
    await answer(tester, 'ㄒㄩㄝˋ ㄕㄥ˙');
    expect(find.textContaining('Wrong'), findsOneWidget);
  });

  for (final direction in [
    CardDirection.wordToReading,
    CardDirection.meaningToReading,
  ]) {
    testWidgets('the answer box comes before the sentence, front and back '
        '(${direction.name})', (tester) async {
      await openReading(tester, direction);
      double boxTop() => tester.getTopLeft(find.byType(AnswerWorkspace)).dy;
      double sentenceTop() =>
          tester.getTopLeft(find.textContaining('パンを').first).dy;
      expect(boxTop(), lessThan(sentenceTop()));

      await tester.enterText(find.byKey(const ValueKey('answer-text')), 'たべる');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('BACK'), findsOneWidget);
      expect(boxTop(), lessThan(sentenceTop()));
    });
  }

  for (final direction in [
    CardDirection.wordToReading,
    CardDirection.meaningToReading,
  ]) {
    testWidgets('a tap on the front does not turn the card over, and Show '
        'Answer does (${direction.name})', (tester) async {
      await openReading(tester, direction);
      await tester.enterText(find.byKey(const ValueKey('answer-text')), 'たべ');

      await tester.tap(find.byKey(const ValueKey('reading-band')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('パンを').first);
      await tester.pumpAndSettle();
      expect(find.text('BACK'), findsNothing);
      expect(find.text('たべ'), findsOneWidget);

      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
      expect(find.text('BACK'), findsOneWidget);
    });
  }

  testWidgets('a tap on a meaning card turns it over only while its answer '
      'box is closed', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(tester, provider, 'L', 'nouns', '単語', 'word');
    only(lesson).cardTargetToNative.isEnabled = false;
    only(lesson).cardNativeToTarget.isEnabled = true;
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Your answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('word'));
    await tester.pumpAndSettle();
    expect(find.text('BACK'), findsNothing);

    await tester.tap(find.byTooltip('Hide scratchpad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('word'));
    await tester.pumpAndSettle();
    expect(find.text('BACK'), findsOneWidget);
  });

  testWidgets('a tap on the front of another card turns it over', (
    tester,
  ) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(tester, provider, 'L', 'nouns', '単語', 'word');
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await tester.pumpAndSettle();
    expect(find.text('BACK'), findsNothing);
    await tester.tap(find.text('単語'));
    await tester.pumpAndSettle();
    expect(find.text('BACK'), findsOneWidget);
  });

  testWidgets('the other cards have no reading band', (tester) async {
    final provider = await loadedProvider(tester);
    final lesson = await seed(
      tester,
      provider,
      'L',
      'nouns',
      '単語',
      'word',
      reading: 'たんご',
    );
    await pumpWith(tester, provider, StudyView(lessonId: lesson.id));
    await tester.pumpAndSettle();
    expect(find.text('JA ➔ EN'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-band')), findsNothing);
    expect(find.byKey(const ValueKey('reading-card')), findsNothing);
  });
}
