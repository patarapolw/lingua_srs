import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/cantonese/wiktionary/cantonese_wiktionary_json.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_language.dart';
import 'package:lingua_srs/services/dictionary/wiktionary/wiktionary_store.dart';
import 'package:lingua_srs/views/yaml_import_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/app_harness.dart';
import '../../../support/wiktionary_sample.dart';
import '../../../support/wiktionary_words_sample.dart';

/// Wiktionary's page for the languages after Mandarin, which
/// `wiktionary_view_test.dart` is about.
void main() {
  setUpAppHarness();
  tearDown(() => WiktionaryStore.of = WiktionaryStore.new);

  Future<void> work(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'never finished');
    await tester.pumpAndSettle();
  }

  bool shows(Finder finder) => finder.evaluate().isNotEmpty;
  final version = find.byKey(const ValueKey('wiktionary-version'));
  final create = find.byKey(const ValueKey('wiktionary-create'));

  Future<void> pick(WidgetTester tester, String code) async {
    final tag = find.byKey(ValueKey('wiktionary-tag-$code'));
    await tester.scrollUntilVisible(
      tag,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(tag);
    await tester.pumpAndSettle();
    await tester.tap(tag);
    await tester.pumpAndSettle();
  }

  for (final source in WiktionaryLanguage.all.skip(1)) {
    testWidgets('${source.name}: downloads its own words, and makes lessons', (
      tester,
    ) async {
      final language = source.code;
      final cantonese = language == 'yue';
      WiktionaryStore.of = (asked) => MemoryWiktionaryStore(
        source: asked,
        sample: cantonese
            ? readWiktionary([
                {
                  'word': '嘢',
                  'lang_code': 'zh',
                  'pos': 'noun',
                  'sounds': [
                    {
                      'zh_pron': 'je⁵',
                      'tags': ['Cantonese', 'Jyutping'],
                    },
                  ],
                  'senses': [
                    {
                      'glosses': ['thing'],
                      'tags': ['Cantonese'],
                    },
                  ],
                },
              ], CantoneseWiktionaryJson())
            : wordsSample(asked.code),
      );
      final provider = await loadedProvider(tester);
      await seed(
        tester,
        provider,
        'Mine',
        'nouns',
        cantonese ? '水' : 'aaa',
        'w',
        language: language,
      );
      await pumpWith(tester, provider, const YamlImportView());
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import from'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wiktionary'));
      await tester.pump();
      await work(tester, () => shows(find.textContaining('MB)')));
      expect(
        find.textContaining('The ${source.name} words of English Wiktionary'),
        findsOneWidget,
      );
      expect(find.text('CC BY-SA 4.0'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('wiktionary-download')));
      await work(tester, () => shows(version));
      // Mandarin's alone.
      expect(find.text('Level (old HSK)'), findsNothing);
      await pick(tester, cantonese ? 'region:Cantonese' : 'example:any');
      expect(find.text('1 word, 1 lesson'), findsOneWidget);
      await tester.tap(create);
      await work(tester, () => shows(find.text('Import 1 Lessons')));
      await tester.tap(find.text('Import 1 Lessons'));
      await work(tester, () => provider.lessonsIn(language).length == 2);
      final made = provider.lessonsIn(language).last;
      expect(made.folderPath.first, 'Wiktionary ${source.name}');
      expect(made.vocabularies, hasLength(1));
      if (cantonese) expect(made.vocabularies.single.reading, 'je5');
    });
  }

  // Lessons of any tags are named alike (`1–20`), and those at one path are
  // merged: they must not end up as one.
  testWidgets('lessons of other tags and languages stay apart', (tester) async {
    WiktionaryStore.of = (asked) => MemoryWiktionaryStore(
      source: asked,
      kept: wiktionarySampleFile(wordsSample(asked.code)),
    );
    final provider = await loadedProvider(tester);
    late BuildContext home;
    await pumpWith(
      tester,
      provider,
      Builder(
        builder: (context) {
          home = context;
          return const SizedBox();
        },
      ),
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (made, (language, tag)) in const [
      ('es', 'subject:Foods'),
      ('es', 'partOfSpeech:verb'),
      ('fr', 'subject:Foods'),
      ('pt-BR', 'subject:Foods'),
    ].indexed) {
      Navigator.of(home)
          .push(MaterialPageRoute<void>(builder: (_) => const YamlImportView()))
          .ignore();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('import-language')));
      await tester.pumpAndSettle();
      if (language == 'pt-BR') {
        await tester.tap(find.text('Other languages…'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('lesson-language-other')),
          language,
        );
        await tester.tap(find.text('Use code'));
      } else {
        await tester.tap(find.byKey(ValueKey('import-language-$language')));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import from'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wiktionary'));
      await tester.pump();
      await work(tester, () => shows(version));
      await pick(tester, tag);
      await tester.tap(create);
      await work(tester, () => shows(find.text('Import 1 Lessons')));
      await tester.tap(find.text('Import 1 Lessons'));
      // Saved too, when the screen has closed.
      await work(
        tester,
        () =>
            provider.lessons.length == made + 1 &&
            !shows(find.byType(YamlImportView)),
      );
    }
    expect(
      [
        for (final lesson in provider.lessons)
          (
            lesson.targetLanguage,
            lesson.folderPath.join(' > '),
            lesson.vocabularies.length,
          ),
      ],
      [
        ('es', 'Wiktionary Spanish > Foods', 20),
        ('es', 'Wiktionary Spanish > verb', 1),
        ('fr', 'Wiktionary French > Foods', 20),
        ('pt-BR', 'Wiktionary Portuguese (Brazil) > Foods', 20),
      ],
    );
    expect({
      for (final lesson in provider.lessons) lesson.virtualPath.join('/'),
    }, hasLength(4));
  });

  testWidgets('fits every size, and large text', (tester) async {
    for (final (size, scale) in const [
      (Size(360, 640), 1.0),
      (Size(360, 640), 1.3),
      (Size(750, 832), 1.0),
      (Size(832, 750), 1.0),
      (Size(1440, 900), 1.0),
    ]) {
      WiktionaryStore.of = (source) => MemoryWiktionaryStore(
        source: source,
        kept: wiktionarySampleFile(wordsSample('pt')),
      );
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final provider = await loadedProvider(tester);
      late BuildContext page;
      await pumpWith(
        tester,
        provider,
        Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      );
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      final format = LanguageSupport.of('pt-BR').importFormats('pt-BR').single;
      format.generate!(page).ignore();
      await tester.pump();
      await work(tester, () => shows(version));
      await pick(tester, 'subject:Foods');
      final reason = '$size at $scale';
      expect(tester.takeException(), isNull, reason: reason);
      for (final label in tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(FilterChip),
          matching: find.byType(RichText),
        ),
      )) {
        expect(label.didExceedMaxLines, isFalse, reason: reason);
        expect(label.size.width, lessThanOrEqualTo(size.width), reason: reason);
      }
      final button = tester.getRect(create);
      expect(button.right, lessThanOrEqualTo(size.width), reason: reason);
      expect(button.bottom, lessThanOrEqualTo(size.height), reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('the deploy makes a file for every language the app offers', () {
    final script = File('tool/wiktionary/fetch.sh').readAsStringSync();
    final bySection = <String, List<String>>{};
    for (final source in WiktionaryLanguage.all) {
      (bySection[source.section] ??= []).add(
        '${source.code}:${source.file.replaceFirst('wiktionary-', '')}',
      );
    }
    for (final MapEntry(key: section, value: languages) in bySection.entries) {
      expect(script, contains('"$section ${languages.join(' ')}"'));
    }
  });
}
