import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/han_locale.dart';
import 'package:lingua_srs/services/fallback_fonts.dart';
import 'package:lingua_srs/services/han_fonts.dart';
import 'package:lingua_srs/widgets/han_language_scope.dart';
import 'package:lingua_srs/widgets/lesson/lesson_html.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

/// Japanese, Chinese and Korean text is drawn with its own language's
/// shapes of the Han characters (#474).

/// A Google Fonts stylesheet, cut down: slice 0 has 食 and 直, slice 1 the
/// kana, slice 2 骨 and a `?` range, slice 3 Latin.
String _css(String font, String file) =>
    '''
/* [0] */
@font-face {
  font-family: '$font';
  font-style: normal;
  font-weight: 400;
  font-display: swap;
  src: url(https://fonts.gstatic.com/s/$file.0.woff2) format('woff2');
  unicode-range: U+98df, U+76f4, U+20000-2000f;
}
/* [1] */
@font-face {
  font-family: '$font';
  src: url(https://fonts.gstatic.com/s/$file.1.woff2) format('woff2');
  unicode-range: U+3041-3096, U+30a1-30fa;
}
/* [2] */
@font-face {
  font-family: '$font';
  src: url(https://fonts.gstatic.com/s/$file.2.woff2) format('woff2');
  unicode-range: U+9aa8, U+ac0?;
}
/* [3] */
@font-face {
  font-family: '$font';
  src: url(https://fonts.gstatic.com/s/$file.3.woff2) format('woff2');
  unicode-range: U+0000-00ff;
}
''';

void main() {
  group('the locale of a language', () {
    test('keeps ja, zh-CN, zh-TW, zh-HK and ko apart', () {
      final cases = {
        'ja': 'ja-JP',
        'ja-JP': 'ja-JP',
        'zh': 'zh-Hans-CN',
        'zh-CN': 'zh-Hans-CN',
        'zh-cn': 'zh-Hans-CN',
        'cmn': 'zh-Hans-CN',
        'zh-Hans': 'zh-Hans-CN',
        'zh-SG': 'zh-Hans-CN',
        'zh-TW': 'zh-Hant-TW',
        'zh-tw': 'zh-Hant-TW',
        'zh_Hant': 'zh-Hant-TW',
        'zh-Hant-TW': 'zh-Hant-TW',
        'zh-HK': 'zh-Hant-HK',
        'zh-MO': 'zh-Hant-HK',
        'yue': 'zh-Hant-HK',
        'ko': 'ko-KR',
        'ko-KR': 'ko-KR',
      };
      for (final MapEntry(key: language, value: tag) in cases.entries) {
        expect(HanLocale.of(language)?.toLanguageTag(), tag, reason: language);
      }
    });

    test('is none for a language not written with Han characters', () {
      for (final language in [null, '', 'en', 'es', 'vi', 'th', 'de-AT']) {
        expect(HanLocale.of(language), isNull, reason: language);
      }
    });

    test('names each its Noto font', () {
      expect(HanLocale.notoFontOf(HanLocale.of('ja')), 'Noto Sans JP');
      expect(HanLocale.notoFontOf(HanLocale.of('zh-CN')), 'Noto Sans SC');
      expect(HanLocale.notoFontOf(HanLocale.of('zh-TW')), 'Noto Sans TC');
      expect(HanLocale.notoFontOf(HanLocale.of('yue')), 'Noto Sans HK');
      expect(HanLocale.notoFontOf(HanLocale.of('ko')), 'Noto Sans KR');
      expect(HanLocale.notoFontOf(null), isNull);
    });

    test('is wanted for Han and kana, not for Hangul or Latin', () {
      for (final character in ['直', '骨', 'た', 'カ', '、', '。', '！', '𠀀']) {
        expect(
          HanLocale.isLanguageSpecific(character.runes.single),
          isTrue,
          reason: character,
        );
      }
      for (final character in ['a', 'é', 'Ж', '→', '✓', '한', 'ㄱ']) {
        expect(
          HanLocale.isLanguageSpecific(character.runes.single),
          isFalse,
          reason: character,
        );
      }
    });
  });

  group('a Google Fonts stylesheet', () {
    test('lists its slices, their files and characters', () {
      final slices = FontSlices.parse(_css('Noto Sans JP', 'notosansjp'));
      expect(slices.slices, hasLength(4));
      expect(
        slices.slices.first.url.toString(),
        'https://fonts.gstatic.com/s/notosansjp.0.woff2',
      );
      expect(slices.slices.first.ranges, [
        (0x98df, 0x98df),
        (0x76f4, 0x76f4),
        (0x20000, 0x2000f),
      ]);
      expect(slices.slices[2].ranges.last, (0xac00, 0xac0f));
    });

    test('finds the slices that have some characters, in order', () {
      final slices = FontSlices.parse(_css('Noto Sans JP', 'notosansjp'));
      List<int> covering(String text) => [
        for (final slice in slices.covering(text.runes)) slice.index,
      ];
      expect(covering('直'), [0]);
      expect(covering('骨たべる食'), [0, 1, 2]);
      expect(covering('가'), [2]);
      expect(covering('龍'), isEmpty);
    });
  });

  group('loading on the web', () {
    late List<Uri> stylesheets;
    late List<Uri> files;
    late Map<String, int> registered;
    var failing = <String>{};

    setUp(() {
      stylesheets = [];
      files = [];
      registered = {};
      failing = {};
      HanFonts.debugReset();
      HanFonts.debugOverride(
        enabled: true,
        fetchText: (url) async {
          stylesheets.add(url);
          final font = url.queryParameters['family']!;
          return _css(font, font.replaceAll(' ', '').toLowerCase());
        },
        fetchBytes: (url) async {
          files.add(url);
          if (failing.contains(url.pathSegments.last)) throw 'offline';
          return Uint8List(4);
        },
        register: (family, bytes) async {
          registered[family] = bytes.length;
        },
      );
    });
    tearDown(HanFonts.debugReset);

    test('loads each language\'s own font, the slices it needs only', () async {
      await HanFonts.load({
        'ja': ['{"target":"直す","reading":"なおす"}'],
        'zh-cn': ['直', '骨'],
        'zh-tw': ['直'],
        'ko': ['한국 韓國'],
        'es': ['直'],
      });
      expect(
        stylesheets.map((url) => url.queryParameters['family']),
        unorderedEquals([
          'Noto Sans JP',
          'Noto Sans SC',
          'Noto Sans TC',
          // For its Hanja, which are in no slice of the fake stylesheet.
          'Noto Sans KR',
        ]),
      );
      expect(registered.keys, {
        'Lingua Noto Sans JP 0',
        'Lingua Noto Sans JP 1',
        'Lingua Noto Sans SC 0',
        'Lingua Noto Sans SC 2',
        'Lingua Noto Sans TC 0',
      });
      // Latin is Roboto's.
      expect(files.map((url) => url.pathSegments.last), isNot(contains('.3')));
      expect(HanFonts.fallbackFor(HanLocale.of('ja')), [
        'Lingua Noto Sans JP 0',
        'Lingua Noto Sans JP 1',
      ]);
      expect(HanFonts.fallbackFor(HanLocale.of('zh-CN')), [
        'Lingua Noto Sans SC 0',
        'Lingua Noto Sans SC 2',
      ]);
      expect(HanFonts.fallbackFor(HanLocale.of('ko')), isEmpty);
      expect(HanFonts.fallbackFor(null), isEmpty);
    });

    test('loads only new slices later, in the stylesheet\'s order', () async {
      await HanFonts.load({
        'ja': ['骨'],
      });
      await HanFonts.load({
        'ja': ['骨', '直'],
      });
      expect(stylesheets, hasLength(1));
      expect(files, hasLength(2));
      expect(HanFonts.fallbackFor(HanLocale.of('ja')), [
        'Lingua Noto Sans JP 0',
        'Lingua Noto Sans JP 2',
      ]);
    });

    // A first visit's samples start a load as they are imported, and the
    // demo then waits for the fonts before it shows them.
    test('waits for slices an earlier call is still loading', () async {
      final arrived = Completer<Uint8List>();
      HanFonts.debugOverride(
        enabled: true,
        fetchText: (_) async => _css('Noto Sans JP', 'notosansjp'),
        fetchBytes: (url) {
          files.add(url);
          return arrived.future;
        },
        register: (family, bytes) async {},
      );
      const texts = {
        'ja': ['直'],
      };
      unawaited(HanFonts.load(texts));
      await pumpEventQueue();
      var done = false;
      final second = HanFonts.load(texts).then((_) => done = true);
      await pumpEventQueue();
      expect(files, hasLength(1), reason: 'downloaded once');
      expect(done, isFalse);
      arrived.complete(Uint8List(4));
      await second;
      expect(HanFonts.covers('直'.runes.single), isTrue);
    });

    test('tries a slice that failed again next time', () async {
      failing = {'notosansjp.0.woff2'};
      await HanFonts.load({
        'ja': ['直'],
      });
      expect(HanFonts.fallbackFor(HanLocale.of('ja')), isEmpty);
      expect(HanFonts.covers('直'.runes.single), isFalse);
      failing = {};
      await HanFonts.load({
        'ja': ['直'],
      });
      expect(HanFonts.fallbackFor(HanLocale.of('ja')), [
        'Lingua Noto Sans JP 0',
      ]);
      expect(HanFonts.covers('直'.runes.single), isTrue);
    });

    test('leaves the characters it has out of Flutter\'s fallback', () async {
      FallbackFonts.debugReset();
      addTearDown(FallbackFonts.debugReset);
      await HanFonts.load({
        'ja': ['直'],
      });
      final characters = FallbackFonts.charactersToLoad(['直骨ไทย']);
      expect(characters, isNot(contains('直')));
      expect(characters, contains('骨'));
      expect(characters, contains('ไ'));
    });

    test('does nothing off the web', () async {
      HanFonts.debugOverride(enabled: false);
      await HanFonts.load({
        'ja': ['直'],
      });
      expect(stylesheets, isEmpty);
    });
  });

  group('a language scope', () {
    tearDown(HanFonts.debugReset);

    Locale? localeOf(WidgetTester tester, String text) => tester
        .widget<RichText>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        )
        .text
        .style
        ?.locale;

    Future<void> pumpScope(WidgetTester tester, String? language) =>
        tester.pumpWidget(
          MaterialApp(
            builder: (context, child) =>
                HanLanguageScope(language: language, child: child!),
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    const Text('直 plain'),
                    Text(
                      '直 themed',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      '直 bold',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const ListTile(title: Text('直 tile')),
                    TextField(controller: TextEditingController(text: '直')),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const AlertDialog(
                          title: Text('直 dialog'),
                          content: Text('直 content'),
                        ),
                      ),
                      child: const Text('open'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    testWidgets('gives its text, fields and dialogs its locale', (
      tester,
    ) async {
      await pumpScope(tester, 'ja');
      for (final text in ['直 plain', '直 themed', '直 bold', '直 tile']) {
        expect(localeOf(tester, text), HanLocale.japanese, reason: text);
      }
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).style.locale,
        HanLocale.japanese,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(localeOf(tester, '直 dialog'), HanLocale.japanese);
      expect(localeOf(tester, '直 content'), HanLocale.japanese);
    });

    testWidgets('keeps Traditional and Simplified Chinese apart', (
      tester,
    ) async {
      await pumpScope(tester, 'zh-tw');
      expect(localeOf(tester, '直 themed'), HanLocale.traditionalChinese);
      await pumpScope(tester, 'zh-CN');
      expect(localeOf(tester, '直 themed'), HanLocale.simplifiedChinese);
      await pumpScope(tester, 'ko');
      expect(localeOf(tester, '直 themed'), HanLocale.korean);
    });

    testWidgets('changes nothing for another language', (tester) async {
      await pumpScope(tester, 'es');
      expect(localeOf(tester, '直 themed'), isNull);
      await pumpScope(tester, null);
      expect(localeOf(tester, '直 plain'), isNull);
    });

    testWidgets('names the language\'s fonts on the web as they load', (
      tester,
    ) async {
      HanFonts.debugOverride(
        enabled: true,
        fetchText: (url) async => _css('Noto Sans JP', 'notosansjp'),
        fetchBytes: (url) async => Uint8List(4),
        register: (family, bytes) async {},
      );
      await pumpScope(tester, 'ja');
      List<String>? fallback(String text) => tester
          .widget<RichText>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.fontFamilyFallback;
      expect(fallback('直 themed'), isNull);

      await tester.runAsync(
        () => HanFonts.load({
          'ja': ['直'],
        }),
      );
      // Material's default text style changes over an animation.
      await tester.pumpAndSettle();
      expect(fallback('直 themed'), ['Lingua Noto Sans JP 0']);
      expect(fallback('直 plain'), ['Lingua Noto Sans JP 0']);
    });
  });

  group('the app', () {
    setUpAppHarness();

    testWidgets('draws the language shown with its shapes', (tester) async {
      final provider = await pumpApp(tester);
      await tester.runAsync(
        () => provider.importYaml('''
---
target: ja
meaning: en
vocabulary:
  nouns:
    - target: 写真
      meaning: photo
---
# 写真
'''),
      );
      await tester.runAsync(
        () => provider.importYaml('''
---
target: zh-TW
meaning: en
vocabulary:
  nouns:
    - target: 寫
      meaning: write
---
# 寫字
'''),
      );
      await tester.runAsync(() => provider.setActiveLanguage('ja'));
      await tester.pumpAndSettle();
      Locale? locale(String text) => tester
          .widget<RichText>(
            find
                .descendant(
                  of: find.text(text),
                  matching: find.byType(RichText),
                )
                .first,
          )
          .text
          .style
          ?.locale;
      expect(locale('写真'), HanLocale.japanese);

      await tester.runAsync(() => provider.setActiveLanguage('zh-tw'));
      await tester.pumpAndSettle();
      expect(locale('寫字'), HanLocale.traditionalChinese);
    });
  });

  group('the lesson reader', () {
    test('tells the page its language', () {
      expect(LessonHtml.langOf('ja'), 'ja-JP');
      expect(LessonHtml.langOf('zh-TW'), 'zh-Hant-TW');
      expect(LessonHtml.langOf('zh'), 'zh-Hans-CN');
      expect(LessonHtml.langOf('ko'), 'ko-KR');
      expect(LessonHtml.langOf('es'), 'es');
      expect(LessonHtml.langOf('pt_BR'), 'pt-BR');
      expect(LessonHtml.langOf(null), isNull);
      expect(LessonHtml.langOf('"><script>'), isNull);
      expect(
        LessonHtml.page('', '<p>直</p>', language: 'ja'),
        startsWith('<!DOCTYPE html><html lang="ja-JP"><head>'),
      );
      expect(
        LessonHtml.page('', '<p>x</p>'),
        startsWith('<!DOCTYPE html><html><head>'),
      );
      expect(
        LessonHtml.injection('', '', language: 'zh-TW'),
        contains('document.documentElement.lang = "zh-Hant-TW";'),
      );
    });
  });
}
