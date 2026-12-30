import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/languages/reading_style.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/widgets/raised_text.dart';
import 'package:lingua_srs/widgets/vocab_forms.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';

/// How a card's Pinyin or Jyutping is shown, chosen in a review's ⋮ menu.
void main() {
  setUpAppHarness();

  Future<AppProvider> openReview(
    WidgetTester tester, {
    String language = 'zh-CN',
    String word = '学生',
    String reading = 'xuésheng',
    Size size = const Size(360, 640),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final provider = await loadedProvider(tester);
    final lesson = (await tester.runAsync(
      () => provider.importYaml(
        vocabYaml(
          'Words',
          'nouns',
          word,
          'student',
          language: language,
          reading: reading,
        ),
      ),
    ))!;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: provider),
          ChangeNotifierProvider<AudioService>(
            create: (_) => FakeAudioService(),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: StudyView(lessonId: lesson.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.text('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String key) async {
    final button = find.byKey(ValueKey(key));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Text reading(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('vocab-reading')));

  /// Each piece of the reading as shown, with the colour it is given.
  List<(String, Color?)> pieces(WidgetTester tester) {
    final found = <(String, Color?)>[];
    reading(tester).textSpan!.visitChildren((span) {
      if (span is TextSpan && span.text != null) {
        found.add((span.text!, span.style?.color));
      } else if (span is WidgetSpan) {
        final raised = span.child as RaisedText;
        found.add((raised.text, raised.style?.color));
      }
      return true;
    });
    return found;
  }

  String shown(WidgetTester tester) =>
      pieces(tester).map((piece) => piece.$1).join();
  Map<String, Color?> colors(WidgetTester tester) => {
    for (final (text, color) in pieces(tester)) text: color,
  };

  testWidgets('pinyin changes to numbers and colours while the menu is open', (
    tester,
  ) async {
    final provider = await openReview(tester);
    await openMenu(tester);
    expect(find.text('Pinyin'), findsOneWidget);
    expect(shown(tester), 'xuésheng');
    // The same muted colour for both.
    expect(colors(tester).values.toSet(), hasLength(1));

    await choose(tester, 'reading-tones-1');
    expect(shown(tester), 'xue2sheng5');
    await choose(tester, 'reading-tone-colors');
    final options = LanguageSupport.of('zh').readingOptions!;
    expect(colors(tester), {
      'xue2': options.colorOf(2, Brightness.light),
      'sheng5': options.colorOf(5, Brightness.light),
    });
    // A screen reader hears the reading as before.
    expect(reading(tester).semanticsLabel, 'xuésheng');
    // The word keeps its reading as written.
    expect(only(provider.lessons.single).reading, 'xuésheng');

    await choose(tester, 'reading-tones-0');
    expect(shown(tester), 'xuésheng');
    expect(colors(tester)['xué'], options.colorOf(2, Brightness.light));
  });

  testWidgets('Jyutping raises its numbers and has six colours', (
    tester,
  ) async {
    await openReview(
      tester,
      language: 'yue',
      word: '學生',
      reading: 'hok6 saang1',
      brightness: Brightness.dark,
    );
    await openMenu(tester);
    expect(find.text('Jyutping'), findsOneWidget);
    expect(find.text('1 2 3 4 5 6'), findsOneWidget);
    await choose(tester, 'reading-tones-1');
    await choose(tester, 'reading-tone-colors');
    expect(shown(tester), 'hok⁶ saang¹');
    final options = LanguageSupport.of('yue').readingOptions!;
    expect(colors(tester)['hok⁶'], options.colorOf(6, Brightness.dark));
    expect(colors(tester)['saang¹'], options.colorOf(1, Brightness.dark));
  });

  testWidgets('the character zoom shows the reading the same way', (
    tester,
  ) async {
    final provider = await openReview(tester);
    await tester.runAsync(
      () => provider.setReadingStyle(
        'zh-CN',
        const ReadingStyle(otherTones: true),
      ),
    );
    await tester.tap(find.text('Show Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vocab-zoom-word')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(CharacterZoom),
        matching: find.text('xue2sheng5'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a language without tones has no such menu', (tester) async {
    await openReview(tester, language: 'ja', word: '学生', reading: 'がくせい');
    await openMenu(tester);
    expect(find.byKey(const ValueKey('reading-tone-colors')), findsNothing);
    expect(shown(tester), 'がくせい');
  });

  for (final (name, size) in const [
    ('phone', Size(360, 640)),
    ('foldable', Size(750, 832)),
    ('foldable on its side', Size(832, 750)),
    ('desktop', Size(1440, 900)),
  ]) {
    testWidgets('the menu fits a $name with large text', (tester) async {
      await openReview(
        tester,
        language: 'yue',
        word: '學生',
        reading: 'hok6 saang1',
        size: size,
        textScale: 1.3,
      );
      await openMenu(tester);
      for (final key in [
        'reading-tones-0',
        'reading-tones-1',
        'reading-tone-colors',
      ]) {
        final button = find.byKey(ValueKey(key));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        final rect = tester.getRect(button);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(button.hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each language keeps its own style, over a restart', (
    tester,
  ) async {
    const numbers = ReadingStyle(otherTones: true);
    const colored = ReadingStyle(toneColors: true);
    final provider = await loadedProvider(tester);
    await tester.runAsync(() async {
      // Plain zh is Mainland Mandarin in the language switch.
      await provider.setReadingStyle('zh', numbers);
      await provider.setReadingStyle('zh-HK', colored);
    });
    for (final p in [provider, await _restarted(tester)]) {
      expect(p.readingStyleOf('zh-CN'), numbers);
      expect(p.readingStyleOf('yue'), colored);
      expect(p.readingStyleOf('zh-TW'), const ReadingStyle());
      expect(p.readingStyleOf(null), const ReadingStyle());
    }
    await tester.runAsync(
      () => provider.setReadingStyle('zh-CN', const ReadingStyle()),
    );
    expect(await tester.runAsync(StorageService.loadReadingStyles), {
      'yue': colored,
    });
  });

  testWidgets('a word\'s IPA is off, and each language has its own switch, '
      'over a restart', (tester) async {
    final provider = await loadedProvider(tester);
    for (final language in ['fr', 'de', 'ko']) {
      expect(provider.showWordSound(language), isFalse);
    }
    await tester.runAsync(() => provider.toggleWordSound('fr'));
    final restarted = await _restarted(tester);
    for (final p in [provider, restarted]) {
      expect(p.showWordSound('fr'), isTrue);
      expect(p.showWordSound('de'), isFalse);
      expect(p.showWordSound('ko'), isFalse);
    }
    await tester.runAsync(() => restarted.toggleWordSound('fr'));
    expect(await tester.runAsync(StorageService.loadReadingStyles), isEmpty);
  });
}

/// A provider loaded again from what is saved.
Future<AppProvider> _restarted(WidgetTester tester) async {
  final styles = await tester.runAsync(StorageService.loadReadingStyles);
  final provider = await loadedProvider(tester);
  await tester.runAsync(() async {
    await StorageService.saveReadingStyles(styles!);
    await provider.init();
  });
  return provider;
}
