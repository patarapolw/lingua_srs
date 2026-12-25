import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/dictionary/word_fill.dart';
import 'package:lingua_srs/services/storage/storage_service.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/app_harness.dart';
import '../../support/jmdict_sample.dart';

/// Words without a meaning in the import screen: the dictionary's download,
/// the words it fills in, picking another meaning, and the words skipped.
void main() {
  setUpAppHarness();

  late JmdictStore before;
  setUp(() => before = JmdictStore.instance);
  tearDown(() => JmdictStore.instance = before);

  const lesson =
      '# Eating\n\n## Vocabulary\n\n- 食べる\n- すし\n- なし\n- 水 - water\n';
  final banner = find.byKey(const ValueKey('dictionary-fill-banner'));
  final download = find.byKey(const ValueKey('dictionary-fill-download'));
  final skipped = find.byKey(const ValueKey('dictionary-fill-skipped'));
  final changeMeaning = find.byKey(const ValueKey('change-meaning-食べる'));

  Future<AppProvider> open(
    WidgetTester tester, {
    Size size = const Size(360, 640),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({
      'lingua_srs_windows_legacy_migration_complete': true,
      'lingua_srs_lessons': '[]',
      'lingua_srs_sentences': '[]',
    });
    final provider = AppProvider();
    addTearDown(provider.dispose);
    for (var i = 0; i < 100 && provider.isLoading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: YamlImportView()),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  // Lessons are parsed, and words looked up, in isolates.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
    await tester.pumpAndSettle();
  }

  bool shows(Finder finder) => finder.evaluate().isNotEmpty;

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.pump(const Duration(milliseconds: 350));
    if (shows(find.text('Words'))) {
      await tester.tap(find.text('Words'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  for (final (name, size, textScale) in [
    ('a phone', const Size(360, 640), 1.3),
    ('the foldable unfolded', const Size(750, 832), 1.0),
    ('the foldable on its side', const Size(832, 750), 1.0),
    ('a desktop window', const Size(1440, 900), 1.0),
  ]) {
    testWidgets('downloads, fills in and changes a meaning on $name', (
      tester,
    ) async {
      JmdictStore.instance = MemoryJmdictStore();
      await open(tester, size: size, textScale: textScale);
      await type(tester, lesson);
      await until(tester, () => shows(download));
      expect(
        find.textContaining('3 words have no meaning. JMdict can fill them in'),
        findsOneWidget,
      );
      expect(tester.widget<Text>(skipped).data, '食べる, すし, なし');
      expect(find.textContaining('Download JMdict (0.0 MB)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(download);
      await tester.pumpAndSettle();
      await tester.tap(download);
      await until(tester, () => shows(find.textContaining('not in JMdict')));
      expect(download, findsNothing);
      expect(tester.widget<Text>(skipped).data, 'なし');

      await tester.scrollUntilVisible(
        changeMeaning,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('import-preview-list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('to eat'), findsOneWidget);
      expect(find.text('Change meaning (1 of 2)'), findsOneWidget);
      await tester.ensureVisible(changeMeaning);
      await tester.pumpAndSettle();
      await tester.tap(changeMeaning);
      await tester.pumpAndSettle();
      expect(find.text('Meaning of 食べる'), findsOneWidget);
      expect(
        find.byType(AlertDialog),
        size.width < 700 ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.text('to live on (e.g. a salary)'));
      await until(tester, () => shows(find.text('Change meaning (2 of 2)')));
      expect(find.text('to live on (e.g. a salary)'), findsOneWidget);
      // すし has one meaning: nothing to change.
      expect(find.byKey(const ValueKey('change-meaning-すし')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failed download says so and can be tried again', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(offline: true);
    await open(tester);
    await type(tester, lesson);
    await until(tester, () => shows(download));
    expect(find.text('Download JMdict'), findsOneWidget);
    await tester.tap(download);
    await until(
      tester,
      () => shows(find.textContaining('Couldn\'t download JMdict')),
    );
    expect(download, findsOneWidget);
  });

  testWidgets('names the words of a language with no dictionary', (
    tester,
  ) async {
    await open(tester);
    await type(
      tester,
      '---\ntarget: nl\nvocabulary:\n  nouns:\n    - kat\n'
      '    - target: hond\n      meaning: dog\n---\n# Dieren\n',
    );
    await until(tester, () => shows(banner));
    expect(
      find.textContaining('the app has no dictionary of Dutch'),
      findsOneWidget,
    );
    expect(tester.widget<Text>(skipped).data, 'kat');
    expect(download, findsNothing);
  });

  testWidgets('nor does JMdict fill in meanings in another language', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await open(tester);
    await type(
      tester,
      '---\ntarget: ja\nmeaning: fr\nvocabulary:\n  verbs:\n    - 食べる\n'
      '---\n# Verbes\n',
    );
    await until(tester, () => shows(banner));
    expect(find.textContaining('with meanings in French'), findsOneWidget);
  });

  testWidgets('kanji are named, not looked up as words', (tester) async {
    JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
    await open(tester);
    // 粥 is a word of the sample.
    await type(
      tester,
      '# Kanji\n\n## Vocabulary\n\n### Kanji\n\n- 粥\n- 水 - water\n### Verbs\n- たべる\n',
    );
    await until(tester, () => shows(banner));
    expect(
      find.textContaining('1 kanji has no meaning, and the app has no kanji'),
      findsOneWidget,
    );
    expect(tester.widget<Text>(skipped).data, '粥');
    expect(find.textContaining('1 word was filled in'), findsOneWidget);
    expect(download, findsNothing);
  });

  for (final (name, meaning) in [
    ('filled in', ''),
    ('with a meaning', '      meaning: to eat\n'),
  ]) {
    final text =
        '---\ntarget: ja\nvocabulary:\n  verbs:\n    - target: 食べる\n'
        '      onyomi: ショク\n$meaning---\n# Verbs\n';
    final warning = find.textContaining(
      'On\'yomi or kun\'yomi outside a kanji section: 食べる.',
    );

    testWidgets('warns of an on\'yomi outside a kanji section, $name', (
      tester,
    ) async {
      JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
      await open(tester);
      await type(tester, text);
      await until(tester, () => shows(warning));
      expect(tester.takeException(), isNull);
    });

    testWidgets('warns of it in picked files too, $name', (tester) async {
      JmdictStore.instance = MemoryJmdictStore(kept: jmdictSampleFile());
      FilePickerPlatform.instance = _Picker({'verbs.md': text});
      await open(tester, textScale: 0.5);
      await tester.tap(find.byIcon(Icons.file_open_outlined));
      await until(tester, () => shows(warning));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no banner when every word has a meaning', (tester) async {
    await open(tester);
    await type(tester, '# Water\n\n## Vocabulary\n\n- 水 - water\n');
    await until(
      tester,
      () => shows(find.byKey(const ValueKey('import-preview-summary'))),
    );
    expect(banner, findsNothing);
  });

  testWidgets('the editor says a word alone is enough, with a dictionary', (
    tester,
  ) async {
    await open(tester);
    String hint() => tester
        .widget<TextField>(find.byType(TextField).last)
        .decoration!
        .hintText!;
    expect(find.textContaining('A word alone is enough'), findsNothing);
    expect(hint(), contains('- word (reading) - student\n'));

    await tester.tap(find.byKey(const ValueKey('import-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-language-ja')));
    await tester.pumpAndSettle();
    expect(
      hint(),
      contains('A word alone is enough: JMdict can fill in the rest.'),
    );
    expect(hint(), contains('- 学生\n'));
    expect(hint(), contains('- 学校'));
  });

  testWidgets('picked files: filled in, or offered again once it is here', (
    tester,
  ) async {
    final store = MemoryJmdictStore();
    JmdictStore.instance = store;
    FilePickerPlatform.instance = _Picker({'eating.md': lesson});
    await open(tester, textScale: 0.5);
    Future<void> pick() async {
      await tester.tap(find.byIcon(Icons.file_open_outlined));
      await until(tester, () => shows(banner));
    }

    await pick();
    final files = find
        .descendant(
          of: find.byKey(const ValueKey('import-files-page')),
          matching: find.byType(Scrollable),
        )
        .first;
    Future<void> showFile(String count) => tester.scrollUntilVisible(
      find.textContaining(count),
      200,
      scrollable: files,
    );
    await showFile('· 3 skipped');
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(download, -200, scrollable: files);
    await tester.ensureVisible(download);
    await tester.pumpAndSettle();
    await tester.tap(download);
    await until(tester, () => shows(find.textContaining('not in JMdict')));
    expect(
      find.textContaining(
        'likeliest meaning was taken for words with several: '
        '食べる.',
      ),
      findsOneWidget,
    );
    // Still checked.
    await showFile('· 1 skipped');
    expect(tester.widget<Checkbox>(find.byType(Checkbox).last).value, isTrue);
  });

  testWidgets('a file imported without its dictionary is not marked as read', (
    tester,
  ) async {
    JmdictStore.instance = MemoryJmdictStore();
    FilePickerPlatform.instance = _Picker({
      'eating.md': lesson,
      'water.md': '# Water\n\n## Vocabulary\n\n- お湯 - hot water\n',
    });
    final provider = await open(tester, textScale: 0.5);
    await tester.tap(find.byIcon(Icons.file_open_outlined));
    await until(tester, () => shows(banner));
    await tester.tap(find.text('Check all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 2'));
    var sources = const <String, String>{};
    for (var i = 0; i < 300 && sources.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      sources = (await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return StorageService.loadImportedMarkdownSources();
      }))!;
    }
    expect(provider.lessons, hasLength(2));
    expect(sources.keys, [endsWith('water.md')]);
  });

  group('importing a lesson again', () {
    const text = '# Eating\n\n## Vocabulary\n\n- 食べる\n';
    WordFill fill(int sense, String meaning) => WordFill(
      entry: {'id': 'jmdict-1-$sense', 'reading': 'たべる', 'meaning': meaning},
      section: 'verbs',
    );
    YamlParseResult parsed(WordFill fill) => YamlParserService.parseLessonYaml(
      text,
      fills: {const WordToFill('食べる').key: fill},
    );

    testWidgets('knows the meaning it has, and takes one written since', (
      tester,
    ) async {
      final provider = await open(tester);
      await tester.runAsync(() async {
        await provider.importParsedLessons([parsed(fill(2, 'to live on'))]);
        expect(provider.savedWordIdsFor(parsed(fill(1, 'to eat')).lesson), {
          'jmdict-1-2',
        });
        await provider.importParsedLessons([
          YamlParserService.parseLessonYaml(
            text.replaceFirst('食べる', '食べる - to dine'),
          ),
        ]);
      });
      final word = provider.lessons.single.vocabularies.single;
      expect(word.translation, 'to dine');
      expect(word.id, 'jmdict-1-2');
    });
  });
}

class _Picker extends FilePickerPlatform {
  _Picker([this.files = const {}]);

  final Map<String, String> files;
  List<String>? extensions;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    extensions = allowedExtensions;
    return [
      for (final MapEntry(key: name, value: text) in files.entries)
        _PickedFile(name, text),
    ];
  }
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, this.text);

  @override
  final String name;
  final String text;

  @override
  Uri get uri => Uri.parse('content://picked/$name');

  @override
  Future<Uint8List> readAsBytes() async => utf8.encode(text);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
