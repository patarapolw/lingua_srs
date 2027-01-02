import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/lesson.dart';
import 'package:lingua_srs/models/srs_card.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/fallback_fonts.dart';
import 'package:lingua_srs/services/han_fonts.dart';
import 'package:lingua_srs/services/lesson/lesson_markdown_store.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/sync/sync_pairing.dart';
import 'package:lingua_srs/services/web_demo.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/ai/ai_settings_dialog.dart';
import 'package:lingua_srs/views/settings_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/library_files.dart';
import '../support/secret_storage_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  // rootBundle keeps the future of each asset it has read. One first read in a
  // testWidgets calls back in that test's fake-async zone, which nothing runs
  // once the test ends, so a later test awaiting it would hang.
  setUp(rootBundle.clear);
  keepLibraryInPreferences();
  tearDown(() {
    WebDemo.debugEnabled = null;
    WebDemo.debugAddress = null;
  });

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;

  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_web_demo_test_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return storageDirectory.path;
          }
          throw MissingPluginException('Unexpected method: ${call.method}');
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (storageDirectory.existsSync()) {
      await storageDirectory.delete(recursive: true);
    }
  });

  Future<AppProvider> loadedProvider(
    WidgetTester tester, [
    Map<String, Object> prefs = const {},
  ]) async {
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      ...prefs,
    });
    final provider = AppProvider();
    addTearDown(provider.dispose);
    for (var i = 0; i < 200 && provider.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(provider.isLoading, isFalse, reason: 'provider never loaded');
    return provider;
  }

  test('the demo is the web build', () {
    // Tests do not run on the web.
    expect(WebDemo.enabled, isFalse);
    WebDemo.debugEnabled = true;
    expect(WebDemo.enabled, isTrue);
  });

  test('every sample lesson reads, with words and examples', () async {
    final samples = await WebDemo.loadSamples();
    expect(samples, hasLength(WebDemo.sampleLessons.length));
    for (final sample in samples) {
      expect(sample.lesson.vocabularies, isNotEmpty);
      expect(sample.lesson.markdownContent, isNotEmpty);
      for (final vocab in sample.lesson.vocabularies) {
        expect(
          vocab.sentenceIds,
          isNotEmpty,
          reason: '${vocab.targetWord} has no example',
        );
      }
    }
    expect(
      [for (final sample in samples) sample.lesson.folderPath],
      [
        ['Korean basics'],
        ['Korean basics'],
        ['Chinese basics'],
        ['Chinese basics'],
        ['Japanese basics'],
        ['Japanese basics'],
        ['Japanese basics'],
        ['Japanese basics'],
        ['Chinese basics'],
        ['Korean basics'],
      ],
    );
  });

  test('the sample lessons are read side by side, and kept in order', () async {
    final bundle = _SlowBundle();
    final loading = WebDemo.loadSamples(bundle);
    await pumpEventQueue();
    expect(bundle.asked.keys, [
      for (final sample in WebDemo.sampleLessons) sample.asset,
    ]);
    for (final MapEntry(key: asset, value: text)
        in bundle.asked.entries.toList().reversed) {
      text.complete(File(asset).readAsStringSync());
    }
    expect(
      [for (final sample in await loading) sample.lesson.displayTitle],
      [
        for (final sample in WebDemo.sampleLessons)
          RegExp(
            r'^# (.*)$',
            multiLine: true,
          ).firstMatch(File(sample.asset).readAsStringSync())!.group(1),
      ],
    );
  });

  test('every sample lesson says under its title that AI wrote it', () {
    for (final (:asset, folder: _) in WebDemo.sampleLessons) {
      final text = File(asset).readAsStringSync();
      expect(
        text,
        matches(
          RegExp(
            '^# .+\\n\\n${RegExp.escape(WebDemo.aiNote)}\$',
            multiLine: true,
          ),
        ),
        reason: asset,
      );
    }
  });

  testWidgets('samples from before the AI note get it on the next visit, with '
      'the visitor\'s edits kept', (tester) async {
    WebDemo.debugEnabled = true;
    Future<AppProvider> visit() async {
      final provider = AppProvider();
      for (var i = 0; i < 200 && provider.isLoading; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      return provider;
    }

    final old = await loadedProvider(tester, WebDemo.allSamplesAdded);
    final samples = (await tester.runAsync(WebDemo.loadSamples))!;
    for (final sample in samples) {
      final lesson = sample.lesson;
      lesson.markdownContent = lesson.markdownContent.replaceFirst(
        '${WebDemo.aiNote}\n\n',
        '',
      );
    }
    await tester.runAsync(() => old.importParsedLessons(samples));
    Lesson titled(AppProvider provider, String title) =>
        provider.lessons.singleWhere((lesson) => lesson.displayTitle == title);
    final greetings = titled(old, 'Greetings');
    final edited = '${greetings.markdownContent}\n\nMy own line.';
    await tester.runAsync(() => old.updateLessonMarkdown(greetings.id, edited));
    final own = (await tester.runAsync(
      () => old.importParsedLessons([
        YamlParserService.parseLessonYaml(
          '# Mine\n\nMy text.\n\n## Vocabulary\n\n- 집 - house\n',
          language: 'ko',
        ),
      ]),
    ))!.single;
    final ownText = own.markdownContent;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('web_demo_samples_ai_noted');

    final back = await visit();
    addTearDown(back.dispose);
    for (final lesson in back.lessons) {
      if (lesson.displayTitle == 'Mine') continue;
      expect(
        WebDemo.aiNote.allMatches(lesson.markdownContent),
        hasLength(1),
        reason: lesson.displayTitle,
      );
    }
    expect(
      titled(back, 'Greetings').markdownContent,
      edited.replaceFirst('# Greetings', '# Greetings\n\n${WebDemo.aiNote}'),
    );
    expect(titled(back, 'Mine').markdownContent, ownText);

    // Once: a visitor who takes the line out doesn't get it back.
    await tester.runAsync(
      () => back.updateLessonMarkdown(titled(back, 'Greetings').id, edited),
    );
    final again = await visit();
    addTearDown(again.dispose);
    expect(titled(again, 'Greetings').markdownContent, edited);
  });

  test('the samples are written as the docs show (#352)', () {
    for (final sample in WebDemo.sampleLessons) {
      final text = File(sample.asset).readAsStringSync();
      final frontmatter = text.substring(0, text.indexOf('\n---', 4));
      // The languages named at the top, and target/meaning in entries,
      // not the older language-code keys (`ko:`, `en:`).
      expect(
        frontmatter,
        matches(RegExp(r'^target: \S+\nmeaning: \S+$', multiLine: true)),
        reason: sample.asset,
      );
      // The codes docs/lesson-format/vocabulary.md lists as older word and
      // meaning keys.
      final codeKey = RegExp(
        r'^\s*(?:- )?(ko|ja|zh|cmn|yue|es|fr|de|ru|it|pt|ar|en):',
        multiLine: true,
      );
      expect(
        codeKey.allMatches(frontmatter).map((m) => m[0]!.trim()),
        isEmpty,
        reason: sample.asset,
      );
    }
  });

  test(
    'the Chinese samples are simplified, with pinyin for every word',
    () async {
      final samples = await WebDemo.loadSamples();
      final chinese = [
        for (final sample in samples)
          if (sample.lesson.languageKey == 'zh-cn') sample.lesson,
      ];
      expect(chinese, hasLength(3));
      for (final lesson in chinese) {
        for (final vocab in lesson.vocabularies) {
          expect(vocab.reading, isNotEmpty, reason: vocab.targetWord);
        }
      }
      // A word whose forms differ shows its traditional form on the card.
      final thanks = chinese.first.vocabularies.firstWhere(
        (vocab) => vocab.targetWord == '谢谢',
      );
      expect(thanks.traditional, '謝謝');
    },
  );

  testWidgets('a first visit to the demo starts with the sample lessons', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester);

    expect(
      [for (final lesson in provider.lessons) lesson.displayTitle],
      [
        'Greetings',
        'At the café',
        'Polite words',
        'At the restaurant',
        'Meeting people',
        'Eating out',
        'Kanji',
        'Reading kanji',
        'Reading pinyin',
        'Reading Hanja',
      ],
    );
    // It opens on the first sample's language, not the last one imported.
    expect(provider.activeLanguage, 'ko');
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('web_demo_seeded_samples'),
      WebDemo.allSamplesAdded.values.single,
    );
  });

  group('?lang= in the address', () {
    String? linked(String query, List<String> languages) {
      WebDemo.debugAddress = Uri.parse('https://demo.example/$query');
      return WebDemo.linkedLanguage(languages);
    }

    test('names a language there are lessons of', () {
      WebDemo.debugEnabled = true;
      const languages = ['ko', 'zh-cn', 'zh-tw', 'ja'];
      expect(linked('?lang=ja', languages), 'ja');
      expect(linked('?lang=JA-jp#/', languages), 'ja');
      expect(linked('?a=b&lang=zh', languages), 'zh-cn');
      expect(linked('?lang=zh-TW', languages), 'zh-tw');
      expect(linked('?lang=zh_TW', languages), 'zh-tw');
      // A region without lessons opens another of the language.
      expect(linked('?lang=zh-TW', ['ko', 'zh-cn']), 'zh-cn');
      expect(linked('?lang=zh', ['ko', 'zh-tw']), 'zh-tw');
    });

    test('is ignored when it names none, and in the apps', () {
      WebDemo.debugEnabled = true;
      const languages = ['ko', 'zh-cn', 'ja'];
      for (final query in [
        '',
        '?lang',
        '?lang=',
        '?lang=fr',
        '?lang=yue',
        '?lang=%FF',
        '?lang=not%20a%20language',
      ]) {
        expect(linked(query, languages), isNull, reason: query);
      }
      expect(linked('?lang=ja', const []), isNull);
      WebDemo.debugEnabled = false;
      expect(linked('?lang=ja', languages), isNull);
    });

    test('is taken out of the address, and the rest kept', () {
      for (final (address, left) in [
        ('?lang=ja', ''),
        ('?lang=ja#/', '#/'),
        ('?a=b%20c&lang=ja&d#/x?lang=ko', '?a=b%20c&d#/x?lang=ko'),
        ('?language=ja', '?language=ja'),
        ('#/?lang=ja', '#/?lang=ja'),
        ('', ''),
      ]) {
        expect(
          WebDemo.withoutLinkedLanguage(
            Uri.parse('https://demo.example/$address'),
          ).toString(),
          'https://demo.example/$left',
          reason: address,
        );
      }
    });

    testWidgets('a first visit opens on it', (tester) async {
      WebDemo.debugEnabled = true;
      WebDemo.debugAddress = Uri.parse('https://demo.example/?lang=ja');
      final provider = await loadedProvider(tester);
      expect(provider.lessons, hasLength(WebDemo.sampleLessons.length));
      expect(provider.activeLanguage, 'ja');
      expect(await StorageService.loadActiveLanguage(), 'ja');
    });

    testWidgets('a later visit opens on it, and one without it stays', (
      tester,
    ) async {
      WebDemo.debugEnabled = true;
      Future<AppProvider> visit(String address) async {
        WebDemo.debugAddress = Uri.parse(address);
        final provider = AppProvider();
        addTearDown(provider.dispose);
        for (var i = 0; i < 200 && provider.isLoading; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        return provider;
      }

      final first = await loadedProvider(tester);
      expect(first.activeLanguage, 'ko');
      expect(
        (await visit('https://demo.example/?lang=ja')).activeLanguage,
        'ja',
      );
      expect((await visit('https://demo.example/')).activeLanguage, 'ja');
      expect(
        (await visit('https://demo.example/?lang=fr')).activeLanguage,
        'ja',
      );
    });
  });

  testWidgets('the last sample of each language has reading cards on, and '
      'the others none', (tester) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester);
    // The reading cards turned on for each word, by lesson.
    final on = {
      for (final lesson in provider.lessons)
        lesson.displayTitle: {
          for (final vocab in lesson.vocabularies)
            vocab.targetWord: {
              for (final direction in CardDirection.values)
                if (direction != CardDirection.targetToNative &&
                    direction != CardDirection.nativeToTarget &&
                    (vocab.cardOf(direction)?.isEnabled ?? false))
                  direction,
            },
        },
    };
    const word = {CardDirection.wordToReading};
    const both = {CardDirection.wordToReading, CardDirection.meaningToReading};
    expect(on.remove('Reading kanji'), {
      '日本': word,
      '今日': word,
      '電車': word,
      '駅': word,
      '読む': both,
      '直す': word,
      '日': {CardDirection.wordToOnyomi, CardDirection.wordToKunyomi},
    });
    expect(on.remove('Reading pinyin'), {
      '你好': word,
      '爸爸': word,
      '北京': word,
      '女儿': word,
      '骨头': word,
      '喜欢': both,
    });
    expect(on.remove('Reading Hanja'), {
      '한국': word,
      '학교': word,
      '음식': word,
      '전화': word,
      '시간': word,
      '정직': word,
    });
    for (final MapEntry(key: title, value: words) in on.entries) {
      expect(words.values.expand((cards) => cards), isEmpty, reason: title);
    }
  });

  testWidgets('the demo opens once the fonts of the language shown are there, '
      'and loads the others after', (tester) async {
    WebDemo.debugEnabled = true;
    final asked = <String>[];
    final laidOut = <String>[];
    final fontsChanged = ChangeNotifier();
    HanFonts.debugReset();
    FallbackFonts.debugReset();
    addTearDown(() {
      HanFonts.debugReset();
      FallbackFonts.debugReset();
    });
    final others = Completer<void>();
    HanFonts.debugOverride(
      enabled: true,
      fetchText: (url) async {
        final font = url.queryParameters['family']!;
        asked.add(font);
        if (font != 'Noto Sans KR') await others.future;
        return '';
      },
    );
    FallbackFonts.debugEnabled = true;
    FallbackFonts.debugFontsChanged = fontsChanged;
    FallbackFonts.debugLayout = (text) {
      laidOut.add(text);
      scheduleMicrotask(fontsChanged.notifyListeners);
    };

    final started = tester.binding.clock.now();
    final provider = await loadedProvider(tester);
    expect(provider.activeLanguage, 'ko');
    expect(
      tester.binding.clock.now().difference(started),
      lessThan(HanFonts.timeout),
      reason: "it waited for another language's font",
    );
    expect(asked.first, 'Noto Sans KR');
    expect(laidOut.single, contains('안'));
    expect(laidOut.single, isNot(contains('谢')));

    await tester.pump();
    expect(
      asked,
      unorderedEquals(['Noto Sans KR', 'Noto Sans SC', 'Noto Sans JP']),
    );
    others.complete();
    await tester.pump();
    await tester.pump(FallbackFonts.settle);
    expect(laidOut, hasLength(2));
    expect(laidOut.last, contains('谢'));
  });

  testWidgets('deleted sample lessons do not come back', (tester) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    expect(provider.lessons, isEmpty);
  });

  testWidgets('a visitor from before the Japanese samples gets them added, and '
      'stays on their language', (tester) async {
    WebDemo.debugEnabled = true;
    // An earlier visit: the Korean and Chinese samples, one of them
    // deleted since, and Mandarin picked in the language switch.
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'web_demo_seeded': true,
    });
    final first = (await tester.runAsync(
      () => WebDemo.loadSamples(null, WebDemo.sampleLessons.skip(2).take(1)),
    ))!;
    final earlier = AppProvider();
    for (var i = 0; i < 200 && earlier.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.runAsync(() => earlier.importParsedLessons(first));
    await tester.runAsync(() => earlier.setActiveLanguage('zh-cn'));
    earlier.dispose();

    final provider = AppProvider();
    addTearDown(provider.dispose);
    for (var i = 0; i < 200 && provider.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(
      [for (final lesson in provider.lessons) lesson.displayTitle],
      unorderedEquals([
        'Polite words',
        'Meeting people',
        'Eating out',
        'Kanji',
        'Reading kanji',
        'Reading pinyin',
        'Reading Hanja',
      ]),
    );
    expect(provider.activeLanguage, 'zh-cn');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('web_demo_seeded'), isNull);
    expect(
      prefs.getStringList('web_demo_seeded_samples'),
      WebDemo.allSamplesAdded.values.single,
    );
  });

  test('the Japanese samples have readings or kanji, and conjugated '
      'examples', () async {
    WebDemo.debugEnabled = true;
    final samples = await WebDemo.loadSamples(
      null,
      WebDemo.sampleLessons.where((s) => s.folder == 'Japanese basics'),
    );
    final words = {
      for (final sample in samples)
        for (final vocab in sample.lesson.vocabularies) vocab.targetWord: vocab,
    };
    expect(samples.first.lesson.languageKey, 'ja');
    expect(words['学生']!.reading, 'がくせい');
    expect(words['すし']!.kanji, '寿司 / 鮨');
    expect(words['食べる']!.reading, 'たべる');
    expect(words['おいしい']!.kanji, '美味しい');
    expect(words['食']!.isKanjiEntryIn(LanguageSupport.of('ja')), isTrue);
    expect(words['食']!.kunyomi, 'た.べる / く.う');
  });

  testWidgets('the apps do not get the sample lessons', (tester) async {
    final provider = await loadedProvider(tester);
    expect(provider.lessons, isEmpty);
  });

  testWidgets('the demo has AI features with a key of its own (#443)', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    expect(provider.showAi, isTrue);
    expect(provider.canUseAi, isFalse);

    await tester.runAsync(() => provider.setDeepSeekApiKey('sk-test'));
    expect(provider.canUseAi, isTrue);

    await tester.runAsync(() => provider.setShowAi(false));
    expect(provider.showAi, isFalse);
    expect(provider.canUseAi, isFalse);
  });

  test('the demo reads the AI key but no sync sign-in', () async {
    SharedPreferences.setMockInitialValues({});
    final pairing = SyncPairing(
      endpoint: Uri.parse('https://sync.example.com'),
      email: 'reader@example.com',
      password: 'TEST-ONLY-SYNC-PASSWORD',
    );
    await StorageService.saveDeepSeekApiKey('sk-test');
    await StorageService.saveSyncPairing(pairing);

    WebDemo.debugEnabled = true;
    expect(await StorageService.loadDeepSeekApiKey(), 'sk-test');
    expect(await StorageService.loadSyncPairing(), isNull);

    WebDemo.debugEnabled = false;
    expect(await StorageService.loadDeepSeekApiKey(), 'sk-test');
    expect(await StorageService.loadSyncPairing(), isNotNull);
  });

  testWidgets('Settings in the demo has an AI section but no sync', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: SettingsView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Web version'), findsOneWidget);
    expect(find.text(WebDemo.settingsNote), findsOneWidget);
    // Cloudflare Web Analytics is on for the demo (#625).
    expect(find.text(WebDemo.visitsNote), findsOneWidget);
    expect(find.text(WebDemo.appLinkLabel), findsOneWidget);
    expect(find.text('Sync'), findsNothing);
    expect(find.text('AI features'), findsOneWidget);
    expect(find.textContaining(WebDemo.apiKeyNote), findsOneWidget);
    expect(find.textContaining('secure storage. DeepSeek'), findsNothing);
    // The note about the demo no longer says AI is only in the app.
    expect(WebDemo.settingsNote, isNot(contains('DeepSeek')));
    expect(WebDemo.settingsNote, isNot(contains('AI')));
    // Backup says the key stays out of it, as in the apps.
    expect(find.textContaining('key is not included'), findsOneWidget);
    expect(find.text('Back up'), findsOneWidget);

    // Save uses the key typed in, but keeps it in this tab only (#632).
    await tester.enterText(
      find.widgetWithText(TextField, 'DeepSeek API key'),
      ' sk-demo ',
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(provider.deepSeekApiKey, 'sk-demo');
    expect(provider.canUseAi, isTrue);
    expect(provider.apiKeyRemembered, isFalse);
    expect(await tester.runAsync(StorageService.loadDeepSeekApiKey), isEmpty);
  });

  testWidgets('Settings in the demo saves the key once asked to remember it, '
      'and deletes it from the browser once not', (tester) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final box = find.byKey(const ValueKey('remember-api-key'));

    Future<void> openSettings() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(key: UniqueKey(), home: const SettingsView()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> save() async {
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
    }

    await openSettings();
    expect(tester.widget<CheckboxListTile>(box).value, isFalse);
    await tester.enterText(
      find.widgetWithText(TextField, 'DeepSeek API key'),
      'sk-demo',
    );
    await tester.tap(box);
    await tester.pumpAndSettle();
    await save();
    expect(provider.apiKeyRemembered, isTrue);
    expect(await tester.runAsync(StorageService.loadDeepSeekApiKey), 'sk-demo');

    await openSettings();
    expect(tester.widget<CheckboxListTile>(box).value, isTrue);
    await tester.tap(box);
    await tester.pumpAndSettle();
    await save();
    expect(provider.deepSeekApiKey, 'sk-demo');
    expect(await tester.runAsync(StorageService.loadDeepSeekApiKey), isEmpty);
  });

  testWidgets('a key the demo saved before stays, and shows as remembered', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    await tester.runAsync(() => StorageService.saveDeepSeekApiKey('sk-before'));
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);

    expect(provider.deepSeekApiKey, 'sk-before');
    expect(provider.apiKeyRemembered, isTrue);
  });

  testWidgets('a key kept only in the tab survives a restore, not a new load', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    await tester.runAsync(() => provider.setDeepSeekApiKey('sk-tab'));

    // Settings loads everything again after a restore.
    await tester.runAsync(provider.init);
    expect(provider.deepSeekApiKey, 'sk-tab');
    expect(provider.apiKeyRemembered, isFalse);

    final reloaded = await loadedProvider(tester, WebDemo.allSamplesAdded);
    expect(reloaded.deepSeekApiKey, isEmpty);
  });

  testWidgets('the apps always save the key, with no checkbox', (tester) async {
    final provider = await loadedProvider(tester);
    await tester.runAsync(() => provider.setDeepSeekApiKey('sk-app'));
    expect(provider.apiKeyRemembered, isTrue);
    expect(await tester.runAsync(StorageService.loadDeepSeekApiKey), 'sk-app');

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: SettingsView()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('remember-api-key')), findsNothing);
    expect(find.byKey(const ValueKey('web-api-key-note')), findsNothing);
  });

  testWidgets('the AI settings of a chat in the demo remember the key only '
      'when asked, and link to DeepSeek\'s terms', (tester) async {
    WebDemo.debugEnabled = true;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final remember in [false, true]) {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            key: UniqueKey(),
            home: const Scaffold(body: AiSettingsDialog(language: 'ja')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.enterText(
        find.widgetWithText(TextField, 'DeepSeek API key'),
        'sk-chat',
      );
      if (remember) {
        await tester.tap(find.byKey(const ValueKey('remember-api-key')));
        await tester.pumpAndSettle();
      } else {
        await tester.tapOnText(
          find.textRange.ofSubstring(WebDemo.apiKeyTermsLabel),
        );
        await tester.pumpAndSettle();
      }
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(provider.deepSeekApiKey, 'sk-chat');
      expect(provider.apiKeyRemembered, remember);
      expect(
        await tester.runAsync(StorageService.loadDeepSeekApiKey),
        remember ? 'sk-chat' : isEmpty,
      );
    }
    final launch = calls.singleWhere((call) => call.method == 'launch');
    expect((launch.arguments as Map)['url'], WebDemo.apiKeyTermsUrl.toString());
  });

  testWidgets('the demo\'s note about the key fits a phone with large text', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: SettingsView()),
      ),
    );
    await tester.pumpAndSettle();

    final note = find.byKey(const ValueKey('web-api-key-note'));
    await tester.ensureVisible(note);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(note).right, lessThanOrEqualTo(360));
    expect(
      tester
          .renderObject<RenderParagraph>(
            find.descendant(of: note, matching: find.byType(RichText)),
          )
          .didExceedMaxLines,
      isFalse,
    );
  });

  testWidgets('Settings in the demo links to the app in a new tab', (
    tester,
  ) async {
    WebDemo.debugEnabled = true;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final provider = await loadedProvider(tester, WebDemo.allSamplesAdded);
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: SettingsView()),
      ),
    );
    await tester.pumpAndSettle();

    // The note names only what is released: the app for Android and, from
    // v1.1.0, Windows (#483), without sync.
    expect(WebDemo.settingsNote, contains('Android'));
    expect(WebDemo.settingsNote, contains('Windows'));
    expect(WebDemo.settingsNote, isNot(contains('sync')));
    expect(WebDemo.settingsNote, isNot(contains('desktop')));
    expect(find.text('Get the app for Android or Windows'), findsOneWidget);

    await tester.tap(find.text(WebDemo.appLinkLabel));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(
      (calls.single.arguments as Map<Object?, Object?>)['url'],
      WebDemo.appUrl.toString(),
    );

    await tester.tap(find.text(WebDemo.repoLinkLabel));
    await tester.pumpAndSettle();
    expect(calls, hasLength(2));
    expect(
      (calls.last.arguments as Map<Object?, Object?>)['url'],
      'https://github.com/patarapolw/lingua_srs',
    );
  });

  testWidgets('the apps have no link to the app in Settings', (tester) async {
    final provider = await loadedProvider(tester);
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: SettingsView()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(WebDemo.appLinkLabel), findsNothing);
    expect(find.text(WebDemo.repoLinkLabel), findsNothing);
  });

  test('on the web, lessons\' Markdown is kept in preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = LessonMarkdownStore.inPreferences(prefs);

    expect(await store.read('lesson-1'), isNull);
    await store.write('lesson-1', '# Greetings');
    expect(await store.read('lesson-1'), '# Greetings');
    // Not a `lingua_srs_` setting, which a backup would copy as one.
    expect(
      prefs.getKeys().where((key) => key.startsWith('lingua_srs_')),
      isEmpty,
    );

    await store.delete('lesson-1');
    expect(await store.read('lesson-1'), isNull);
    expect(prefs.getKeys(), isEmpty);
  });
}

/// Answers each asset only when its completer in [asked] does.
class _SlowBundle extends CachingAssetBundle {
  final asked = <String, Completer<String>>{};

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      (asked[key] = Completer<String>()).future;

  @override
  Future<ByteData> load(String key) => throw UnimplementedError();
}
