import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/providers/app_provider.dart';
import 'package:lingua_srs/services/yaml_parser_service.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/unit_test_storage.dart';

/// Rules every import follows, whatever its lessons were made from: typed, a
/// Markdown file or ZIP, a dictionary's lesson the app made, or an export.
void main() {
  /// A Japanese lesson: a noun, verbs with and without a sentence, one with
  /// a sentence but no meaning, and one in kana with neither.
  const text = '''
---
target: ja
meaning: en
vocabulary:
  nouns:
    - target: 水
      reading: みず
      meaning: water
  verbs:
    - target: 飲む
      reading: のむ
      meaning: to drink
      examples:
        - target: "水を**飲んだ**。"
          meaning: "I **drank** water."
    - target: 泳ぐ
      reading: およぐ
      meaning: to swim
    - target: 走る
      reading: はしる
      meaning: ""
      examples:
        - target: "犬が**走る**。"
          meaning: "The dog **runs**."
    - target: ふざける
      meaning: ""
---
# Water
''';

  /// `word: (word → meaning on, Cloze on)` of [text] once imported.
  const expected = {
    '水': (true, false), // a noun's
    '飲む': (false, true), // a verb's, with a sentence
    '泳ぐ': (true, false), // no sentence
    '走る': (true, false), // no meaning
    'ふざける': (true, false), // neither
  };

  PickedMarkdownSource markdown({bool fromDictionary = false}) =>
      PickedMarkdownSource(
        name: 'water.md',
        sourceKey: fromDictionary ? 'generated:water.md' : 'file:///water.md',
        bytes: utf8.encode(text),
        fromDictionary: fromDictionary,
      );

  PickedMarkdownSource zip({bool fromDictionary = false}) {
    final bytes = utf8.encode(text);
    return PickedMarkdownSource(
      name: 'lessons.zip',
      sourceKey: 'file:///lessons.zip',
      bytes: ZipEncoder().encode(
        Archive()..addFile(ArchiveFile('unit/water.md', bytes.length, bytes)),
      ),
      fromDictionary: fromDictionary,
    );
  }

  PickedMarkdownSource pleco() => PickedMarkdownSource(
    name: 'flash.txt',
    sourceKey: 'file:///flash.txt',
    bytes: utf8.encode(
      '// A\n'
      '采取[採取]\tcai3qu3\tverb adopt 采取措施 cǎiqǔ cuòshī take measures\n'
      '灵活[靈活]\tling2huo2\tadjective flexible\n'
      '畅谈[暢談]\tchang4tan2\t\n',
    ),
  );

  List<MarkdownImportFile> read(PickedMarkdownSource source) {
    final result = parsePickedMarkdownSources([source], const {});
    expect(result.errors, isEmpty);
    return result.imports;
  }

  group('cards of new words', () {
    setUpUnitTestStorage();

    late AppProvider provider;
    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'lingua_srs_windows_legacy_migration_complete': true,
        'lingua_srs_lessons': '[]',
        'lingua_srs_sentences': '[]',
      });
      provider = AppProvider();
      while (provider.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    tearDown(() => provider.dispose());

    Map<String, (bool, bool)> cards() => {
      for (final lesson in provider.lessons)
        for (final word in lesson.vocabularies)
          word.targetWord: (
            word.cardTargetToNative.isEnabled,
            word.cardNativeToTarget.isEnabled,
          ),
    };

    // As the import screen does with picked and generated files.
    Future<void> importFiles(PickedMarkdownSource source) {
      final files = read(source);
      return provider.importLessonFiles(
        [for (final file in files) file.preview],
        reviews: [for (final file in files) ...file.reviews],
        exported: exportedWordIds(files),
      );
    }

    test('a typed lesson', () async {
      await provider.importParsedLessons([
        YamlParserService.parseLessonYaml(text),
      ]);
      expect(cards(), expected);
    });

    test('a Markdown file', () async {
      await importFiles(markdown());
      expect(cards(), expected);
    });

    test('a ZIP archive', () async {
      await importFiles(zip());
      expect(cards(), expected);
    });

    test('a lesson generated from a dictionary', () async {
      await importFiles(markdown(fromDictionary: true));
      expect(cards(), expected);
    });

    test('a Pleco export', () async {
      await importFiles(pleco());
      expect(cards(), {
        '采取': (false, true), // a sentence in its definition
        '灵活': (true, false), // no sentence
        '畅谈': (true, false), // no meaning
      });
    });

    test('a generated lesson leaves the cards of words the app had', () async {
      await importFiles(markdown());
      final swim = provider.lessons.single.vocabularies.firstWhere(
        (word) => word.targetWord == '泳ぐ',
      );
      // Turned on by the person, though it has no sentence.
      swim.cardTargetToNative.isEnabled = true;
      swim.cardNativeToTarget.isEnabled = true;

      await importFiles(markdown(fromDictionary: true));

      expect(cards(), {...expected, '泳ぐ': (true, true)});
    });
  });

  group('words without a meaning', () {
    List<String> words(Iterable<VocabItem> words) => [
      for (final word in words) word.targetWord,
    ];

    test('are named for every dictionary, in the same words', () {
      final generated = read(markdown(fromDictionary: true));
      expect(generated.single.fromDictionary, isTrue);
      expect(words(generated.single.wordsWithoutMeaning), ['走る', 'ふざける']);
      expect(
        wordsWithoutMeaningNote(generated),
        // ふざける is in kana, with no reading to name.
        '2 words have no meaning in the dictionary: 走る はしる, ふざける. They '
        'are imported without one, for you to fill in later.',
      );

      final export = read(pleco());
      expect(export.single.fromDictionary, isTrue);
      expect(
        wordsWithoutMeaningNote(export),
        startsWith('1 word has no meaning in the dictionary: 畅谈 chàngtán.'),
      );
    });

    test('are named for a dictionary\'s lessons in a ZIP', () {
      expect(
        words(read(zip(fromDictionary: true)).single.wordsWithoutMeaning),
        ['走る', 'ふざける'],
      );
    });

    test('are not named for the person\'s own files', () {
      for (final source in [markdown(), zip()]) {
        final files = read(source);
        expect(files.single.fromDictionary, isFalse);
        expect(wordsWithoutMeaningNote(files), isNull);
      }
    });
  });

  test('a generated lesson is not an export, whose words are matched with '
      'the app\'s by how they are written', () {
    final generated = read(markdown(fromDictionary: true));
    expect(generated.single.fromExport, isFalse);
    expect(exportedWordIds(generated), isEmpty);
    // Kept when the reviews are replaced.
    expect(generated.single.withReviews(const []).fromDictionary, isTrue);
  });
}
