import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/audio/audio_service.dart';
import 'package:lingua_srs/services/lesson/lesson_export_service.dart';
import 'package:lingua_srs/services/lesson/lesson_file_update.dart';
import 'package:lingua_srs/services/lesson/markdown_archive_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/study_view.dart';
import 'package:lingua_srs/widgets/vocab_forms.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/app_harness.dart' show FakeAudioService;
import '../../support/library_files.dart';
import '../../support/secret_storage_mock.dart';

/// A Japanese lesson with a `kanji` section beside its words (#357).
const _lesson = '''
---
target: ja
meaning: en
vocabulary:
  kanji:
    - target: 食
      onyomi: ショク
      kunyomi: [た.べる, く.う]
      meaning: eat, food
    - target: 飲
      on: イン
      kun: の.む
      meaning: drink
  verbs:
    - target: 食べる
      reading: たべる
      meaning: to eat
    - target: 飲む
      reading: のむ
      meaning: to drink
  nouns:
    - target: 食堂
      reading: しょくどう
      meaning: dining hall
    - target: たべもの
      kanji: 食べ物
      meaning: food
---
# Kanji
''';

/// A Mandarin lesson using the same character, which a Japanese kanji's
/// card must not list: the language switch keeps them apart.
const _mandarin = '''
---
target: zh-CN
meaning: en
vocabulary:
  verbs:
    - target: 食
      meaning: to eat
---
# Mandarin
''';

Map<String, VocabItem> _byWord(YamlParseResult parsed) => {
  for (final vocab in parsed.lesson.vocabularies) vocab.targetWord: vocab,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setUpSecretStorage);
  keepLibraryInPreferences();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory storageDirectory;
  setUp(() {
    storageDirectory = Directory.systemTemp.createTempSync(
      'lingua_srs_kanji_cards_test_',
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

  group('a kanji section', () {
    late YamlParseResult parsed;
    setUp(() => parsed = YamlParserService.parseLessonYaml(_lesson));

    test('reads on\'yomi and kun\'yomi, under either key', () {
      final words = _byWord(parsed);
      expect(words['食']!.onyomi, 'ショク');
      expect(words['食']!.kunyomi, 'た.べる / く.う');
      // `on:` and `kun:` are words, not YAML booleans.
      expect(words['飲']!.onyomi, 'イン');
      expect(words['飲']!.kunyomi, 'の.む');
      expect(
        [
          for (final (:label, :readings) in words['食']!.kanjiReadings)
            '$label: ${readings.join(', ')}',
        ],
        ['On: ショク', 'Kun: た.べる, く.う'],
      );
    });

    test('is a kanji entry, studied from the kanji to its meaning', () {
      final words = _byWord(parsed);
      for (final kanji in [words['食']!, words['飲']!]) {
        expect(kanji.isKanjiEntry, isTrue);
        expect(kanji.cardTargetToNative.isEnabled, isTrue);
        expect(kanji.cardNativeToTarget.isEnabled, isFalse);
      }
      expect(words['食べる']!.isKanjiEntry, isFalse);
      expect(words['食堂']!.isKanjiEntry, isFalse);
    });

    test('keeps its readings when saved and loaded', () {
      final kanji = _byWord(parsed)['食']!;
      final again = VocabItem.fromJson(jsonDecode(jsonEncode(kanji.toJson())));
      expect(again.onyomi, 'ショク');
      expect(again.kunyomi, 'た.べる / く.う');
      expect(again.isKanjiEntry, isTrue);
    });

    test('exports and imports again unchanged', () {
      final markdown = MarkdownArchiveService.readMarkdownFiles(
        LessonExportService.createZip([parsed.lesson], parsed.sentences),
      ).single.contents;
      expect(markdown, contains('"onyomi":"ショク"'));
      expect(markdown, contains('"kunyomi":["た.べる","く.う"]'));
      final again = _byWord(YamlParserService.parseLessonYaml(markdown));
      expect(again['食']!.onyomi, 'ショク');
      expect(again['食']!.kunyomi, 'た.べる / く.う');
      expect(again['食']!.isKanjiEntry, isTrue);
      expect(again['飲']!.kunyomi, 'の.む');
    });

    test('writes readings edited in the app back to the file', () {
      final words = _byWord(parsed);
      words['食']!.onyomi = 'ショク / ジキ';
      words['飲']!.kunyomi = 'の.む / の.み';
      final update = LessonFileUpdate.plan(_lesson, parsed.lesson, {
        for (final sentence in parsed.sentences) sentence.id: sentence,
      })!;
      expect(update.changed, 2);
      final again = _byWord(YamlParserService.parseLessonYaml(update.text));
      expect(again['食']!.onyomi, 'ショク / ジキ');
      expect(again['飲']!.kunyomi, 'の.む / の.み');
      // The file's own key is kept.
      expect(update.text, contains('kun:'));
    });

    test('needs no write-back for a file the app agrees with', () {
      expect(
        LessonFileUpdate.plan(_lesson, parsed.lesson, {
          for (final sentence in parsed.sentences) sentence.id: sentence,
        }),
        isNull,
      );
    });
  });

  group('the zoom of a Japanese word', () {
    VocabItem word(String target, {String kanji = ''}) => VocabItem(
      targetWord: target,
      translation: '',
      pos: 'nouns',
      kanji: kanji,
    );
    List<String> zoomed(VocabItem vocab) => [
      for (final f in CharacterZoom.zoomForms(vocab, language: 'ja')) f.form,
    ];

    test('draws only its kanji, each apart', () {
      expect(zoomed(word('食べる')), ['食']);
      expect(zoomed(word('落ち着く')), ['落 着']);
      expect(zoomed(word('お名前')), ['名 前']);
      expect(zoomed(word('すし', kanji: '寿司 / 鮨')), ['寿 司', '鮨']);
    });

    test('has none for a word in kana alone', () {
      expect(CharacterZoom.canZoom(word('ありがとう'), language: 'ja'), isFalse);
    });

    test('keeps the kana in other languages', () {
      // A Chinese word has no kana; one with the language unknown is drawn
      // as written.
      expect(CharacterZoom.zoomForms(word('食べる')).single.form, '食べる');
    });
  });

  group('the library', () {
    testWidgets('finds a kanji and its words in the same language only', (
      tester,
    ) async {
      final provider = await _loadedProvider(tester);
      final lesson = (await tester.runAsync(
        () => provider.importYaml(_lesson),
      ))!;
      await tester.runAsync(() => provider.importYaml(_mandarin));
      final eat = lesson.vocabularies.firstWhere((v) => v.targetWord == '食');

      expect(provider.kanjiEntryFor('食', 'ja'), same(eat));
      expect(provider.kanjiEntryFor('食', 'zh-CN'), isNull);
      expect(provider.kanjiEntryFor('学', 'ja'), isNull);
      expect(
        provider.wordsUsingKanji(eat, 'ja').map((v) => v.targetWord),
        unorderedEquals(['食べる', '食堂', 'たべもの']),
      );
    });
  });

  group('studying', () {
    Future<AppProvider> study(WidgetTester tester, {String? only}) async {
      final provider = await _loadedProvider(tester);
      final lesson = (await tester.runAsync(
        () => provider.importYaml(_lesson),
      ))!;
      await tester.runAsync(() => provider.importYaml(_mandarin));
      for (final vocab in lesson.vocabularies) {
        vocab.cardNativeToTarget.isEnabled = false;
        vocab.cardTargetToNative.isEnabled =
            only == null || vocab.targetWord == only;
      }
      tester.view.physicalSize = const Size(1200, 2400);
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
      await tester.pump();
      await tester.pump();
      await tester.tap(find.textContaining('Show Answer'));
      await tester.pumpAndSettle();
      return provider;
    }

    testWidgets('a kanji\'s card shows its readings and its words', (
      tester,
    ) async {
      await study(tester, only: '食');

      expect(find.text('eat, food'), findsOneWidget);
      expect(find.textContaining('On: ショク'), findsOneWidget);
      expect(find.textContaining('Kun: た.べる'), findsOneWidget);
      final words = find.byKey(const ValueKey('kanji-words'));
      expect(words, findsOneWidget);
      expect(
        find.descendant(of: words, matching: find.text('Words with 食')),
        findsOneWidget,
      );
      for (final word in ['食べる  to eat', '食堂  dining hall', 'たべもの  food']) {
        expect(
          find.descendant(of: words, matching: find.text(word)),
          findsOneWidget,
          reason: word,
        );
      }
      // The Mandarin 食 is another language's word.
      expect(
        find.descendant(of: words, matching: find.text('食  to eat')),
        findsNothing,
      );
    });

    testWidgets('a word\'s card lists no words', (tester) async {
      await study(tester, only: '食べる');
      expect(find.byKey(const ValueKey('kanji-words')), findsNothing);
    });

    testWidgets('zooming into a word shows each of its kanji', (tester) async {
      await study(tester, only: '食堂');

      await tester.tap(find.byKey(const ValueKey('vocab-zoom-word')));
      await tester.pumpAndSettle();

      final zoom = find.byKey(const ValueKey('character-zoom'));
      final eat = find.descendant(
        of: zoom,
        matching: find.byKey(const ValueKey('zoom-kanji-食')),
      );
      expect(eat, findsOneWidget);
      expect(
        find.descendant(
          of: eat,
          matching: find.textContaining('eat, food', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: eat,
          matching: find.textContaining(
            'On ショク  Kun た.べる / く.う',
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      // 堂 has no kanji entry in the library.
      expect(find.byKey(const ValueKey('zoom-kanji-堂')), findsNothing);
    });

    testWidgets('zooming into a kanji doesn\'t list it again', (tester) async {
      await study(tester, only: '食');

      await tester.tap(find.byKey(const ValueKey('vocab-zoom-word')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('character-zoom')), findsOneWidget);
      expect(find.byKey(const ValueKey('zoom-kanji-食')), findsNothing);
    });
  });

  testWidgets('the zoom opens with no library to look in', (tester) async {
    // As from a dialog shown outside the app's provider: no kanji rows, and
    // no error.
    final word = _byWord(YamlParserService.parseLessonYaml(_lesson))['食堂']!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CharacterZoom(vocab: word, language: 'ja'),
        ),
      ),
    );
    expect(find.text('食 堂'), findsOneWidget);
    expect(find.text('食堂 · しょくどう'), findsOneWidget);
    expect(find.byKey(const ValueKey('zoom-kanji-食')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<AppProvider> _loadedProvider(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({
    'lingua_srs_windows_legacy_migration_complete': true,
  });
  final provider = AppProvider();
  addTearDown(provider.dispose);
  for (var i = 0; i < 100 && provider.isLoading; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(provider.isLoading, isFalse, reason: 'provider never loaded');
  return provider;
}
